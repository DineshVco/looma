import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';

import '../../core/utils/alias.dart';
import '../auth/sign_in_cancel.dart';
import '../models/comment.dart';
import '../models/community.dart';
import '../models/post.dart';
import '../models/report.dart';
import '../models/user_profile.dart';
import '../../core/utils/greeting.dart';

/// All Firestore access lives here, so screens never talk to the database
/// directly and the privacy rules are enforced in one place.
///
/// Anonymity design:
///  * `posts/{id}` and `posts/{id}/comments/{id}` hold NO author id.
///  * `authors/{postId}` and `posts/{id}/commentAuthors/{commentId}` hold the
///    author id, and security rules let ONLY that author read them.
///  * Aliases come from a secret key only she can read (users/{uid}.aliasKey),
///    never from the uid alone.
///  * Reports store a one-way hash of the reporter's uid, not the uid.
///  * Poll votes are stored under a one-way vote key and hold only the time,
///    so nobody can see who voted, or what anyone chose.
class PostRepository {
  PostRepository({FirebaseFirestore? firestore, FirebaseAuth? auth})
    : _db = firestore ?? FirebaseFirestore.instance,
      _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  /// The feed loads this many posts first; "Load more" asks for this many
  /// more each time.
  static const int feedPage = 20;

  String _requireUid() {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('You need to be signed in.');
    }
    return user.uid;
  }

  DocumentReference<Map<String, dynamic>> _post(String id) =>
      _db.collection('posts').doc(id);

  // ───────────────────────── Account & profile ─────────────────────────

  /// sha256('looma-report:' + uid): who reported, without revealing the uid.
  /// firestore.rules (`reporterIdOf`) computes the same value. A different
  /// salt from chat profiles, so the two ids cannot be matched up.
  static String reporterIdFor(String uid) =>
      sha256.convert(utf8.encode('looma-report:$uid')).toString();

  /// sha256('looma-vote:' + postId + ':' + uid): her vote in one poll.
  /// firestore.rules (`voteKeyOf`) computes the same value. One id per
  /// person and poll, so she can vote only once.
  static String voteKeyFor(String uid, String postId) =>
      sha256.convert(utf8.encode('looma-vote:$postId:$uid')).toString();

  /// Her "Me too" key for a post: one-way, and different on every post, so
  /// it says nothing about who tapped. firestore.rules (reactionKeyOf)
  /// computes the same value.
  static String reactionKeyFor(String uid, String postId) =>
      sha256.convert(utf8.encode('looma-metoo:$postId:$uid')).toString();

  /// The alias only moderators may use (firestore.rules checks it).
  static const String teamAlias = 'Looma Team';

  /// Looma Buddy, the AI helper: only a moderator's Buddy desk may write
  /// under it, always with isAi: true (firestore.rules checks both).
  static const String buddyAlias = 'Looma Buddy';

  /// Buddy's one reply per post has this fixed id, so a second one can
  /// never be created (firestore.rules allows create only).
  static String buddyReplyId(String postId) => 'buddy_$postId';

  DocumentReference<Map<String, dynamic>> _me() =>
      _db.collection('users').doc(_requireUid());

  /// The signed-in person's private profile (women-only + age steps).
  Stream<UserProfile> watchProfile() {
    return _me().snapshots().map((s) => UserProfile.fromMap(s.data()));
  }

  /// Step 1: the person confirmed "I am a woman". Also records when she
  /// joined (server time, once), used for the 24 hour wait before
  /// "Open to chat".
  Future<void> confirmWoman() async {
    final existing = await _me().get();
    final hasCreatedAt = existing.data()?.containsKey('createdAt') ?? false;
    await _me().set({
      'isWoman': true,
      if (!hasCreatedAt) 'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  /// Accounts made before sign-up times were recorded get one now (the
  /// rules allow setting it once, to the current server time only).
  Future<void> ensureCreatedAt() async {
    final existing = await _me().get();
    if (!existing.exists || existing.data()!.containsKey('createdAt')) return;
    await _me().set({
      'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  /// "Founding member": set by an admin script for the first 50 accounts
  /// (badges/{uid}); the app can only read it.
  Stream<bool> watchFoundingMember() {
    return _db
        .collection('badges')
        .doc(_requireUid())
        .snapshots()
        .map((s) => s.data()?['foundingMember'] == true)
        .handleError((Object _) {});
  }

  /// How she signs in, for "confirm it is you" before deleting the account.
  SignInMethod get signInMethod {
    final providers =
        _auth.currentUser?.providerData.map((p) => p.providerId).toSet() ??
        const <String>{};
    if (providers.contains('password')) return SignInMethod.password;
    if (providers.contains('google.com')) return SignInMethod.google;
    return SignInMethod.other;
  }

  /// Firebase only deletes an account after a recent sign-in, so she
  /// confirms it is her first. Returns false if she cancelled the Google
  /// check (closed the window, pressed back, chose no account).
  Future<bool> reauthenticate({String? password}) async {
    final user = _auth.currentUser;
    if (user == null) throw StateError('You need to be signed in.');

    switch (signInMethod) {
      case SignInMethod.password:
        await user.reauthenticateWithCredential(
          EmailAuthProvider.credential(
            email: user.email ?? '',
            password: password ?? '',
          ),
        );
        return true;
      case SignInMethod.google:
        try {
          if (kIsWeb) {
            await user.reauthenticateWithPopup(GoogleAuthProvider());
            return true;
          }
          final googleUser = await GoogleSignIn().signIn();
          if (googleUser == null) return false;
          final googleAuth = await googleUser.authentication;
          await user.reauthenticateWithCredential(
            GoogleAuthProvider.credential(
              accessToken: googleAuth.accessToken,
              idToken: googleAuth.idToken,
            ),
          );
          return true;
        } catch (error) {
          if (isSignInCancel(error)) return false;
          rethrow;
        }
      case SignInMethod.other:
        return true;
    }
  }

  /// How long until the account can be deleted. The rules refuse deleting
  /// users/{uid} within 60 seconds of a post (so deleting it cannot be used
  /// to dodge the 1-post-per-minute limit). 5 seconds extra for clock drift.
  Future<Duration> waitBeforeAccountDeletion() async {
    final last = (await _me().get()).data()?['lastPostAt'];
    if (last is! Timestamp) return Duration.zero;
    final ready = last.toDate().add(const Duration(seconds: 65));
    final left = ready.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  /// Deletes everything she wrote or saved, then her private profile.
  /// Call [reauthenticate] first and [deleteLogin] after.
  ///
  /// Not deleted (they hold no name, email or text of hers): "Me too" taps,
  /// poll votes (only a one-way key and a time) and reports she made. Once the login is gone, nothing links them to her.
  Future<void> deleteMyContent() async {
    final uid = _requireUid();
    final refs = <DocumentReference<Map<String, dynamic>>>[];

    // Her discussions (and the private "who wrote this" records).
    final authored =
        await _db.collection('authors').where('authorId', isEqualTo: uid).get();
    final moderator = await isModerator();
    for (final doc in authored.docs) {
      // A moderator's Small wins pin goes first (only moderators may
      // delete threads, so others skip this).
      if (moderator) await _db.collection('threads').doc(doc.id).delete();
      // The post with its replies, votes and "Me too" taps.
      await deletePost(doc.id);
    }

    // Her replies, in any discussion.
    final replies =
        await _db
            .collectionGroup('commentAuthors')
            .where('authorId', isEqualTo: uid)
            .get();
    for (final doc in replies.docs) {
      final post = doc.reference.parent.parent!;
      refs
        ..add(post.collection('comments').doc(doc.id))
        ..add(doc.reference);
    }

    // Saved posts.
    final saved = await _me().collection('saved').get();
    refs.addAll(saved.docs.map((d) => d.reference));

    await _deleteAll(refs);

    // Last: the private profile (women-only answer, birth year). It may
    // already be gone if she is finishing a deletion she started before.
    final me = await _me().get();
    if (me.exists) await me.reference.delete();
  }

  /// Deletes the login itself, then signs out of Google too.
  Future<void> deleteLogin() async {
    await _auth.currentUser?.delete();
    await signOut();
  }

  /// Step 2: only the YEAR is stored, never the full date.
  Future<void> saveBirthYear(int year) {
    return _me().set({'birthYear': year}, SetOptions(merge: true));
  }

  Future<void> signOut() async {
    if (!kIsWeb) {
      // Forget the Google account choice so the next sign-in can pick again.
      try {
        await GoogleSignIn().signOut();
      } catch (_) {}
    }
    await _auth.signOut();
  }

  /// For someone who cannot join (not a woman, or under age) right after
  /// creating a login: delete that login so no account is left behind,
  /// then sign out. Nothing was saved in Firestore for them.
  Future<void> discardNewAccount() async {
    try {
      await _auth.currentUser?.delete();
    } on FirebaseAuthException {
      // e.g. "requires-recent-login": signing out is still the right result.
    }
    await signOut();
  }

  // ───────────────────────── Secret alias key ─────────────────────────

  String? _keyUid;
  String? _aliasKey;

  /// Her alias per discussion, once known (cleared when the user changes).
  final Map<String, String> _threadAliases = {};

  /// Her secret alias key, created the first time it is needed.
  Future<String> _myAliasKey() async {
    final uid = _requireUid();
    if (_keyUid != uid) {
      _keyUid = uid;
      _aliasKey = null;
      _threadAliases.clear();
    }
    if (_aliasKey != null) return _aliasKey!;

    var key = (await _me().get()).data()?['aliasKey'] as String?;
    if (key == null) {
      final fresh = AliasGenerator.newKey();
      try {
        // The rules allow setting it once only.
        await _me().set({'aliasKey': fresh}, SetOptions(merge: true));
        key = fresh;
      } on FirebaseException {
        // Another phone of hers set it first: use that one.
        key = (await _me().get()).data()?['aliasKey'] as String?;
        if (key == null) rethrow;
      }
    }
    return _aliasKey = key;
  }

  /// The alias she has (or will have) in this discussion.
  ///
  /// If she already wrote here (her post or an earlier reply), the alias
  /// stored there is reused, so threads from before the secret key keep one
  /// name per person. Otherwise it comes from her secret key.
  Future<String> myAliasFor(String postId) async {
    final key = await _myAliasKey();
    final known = _threadAliases[postId];
    if (known != null) return known;

    String? alias;
    if (await isMyPost(postId)) {
      alias = (await _post(postId).get()).data()?['alias'] as String?;
    }
    if (alias == null) {
      try {
        final mine =
            await _post(postId)
                .collection('commentAuthors')
                .where('authorId', isEqualTo: _requireUid())
                .limit(1)
                .get();
        if (mine.docs.isNotEmpty) {
          final comment =
              await _post(
                postId,
              ).collection('comments').doc(mine.docs.first.id).get();
          alias = comment.data()?['alias'] as String?;
        }
      } on FirebaseException {
        // Fall back to the key below.
      }
    }
    alias ??= AliasGenerator.forThread(key: key, postId: postId);
    return _threadAliases[postId] = alias;
  }

  // ───────────────────────── Feed & posts ─────────────────────────

  /// Newest visible posts first. The rules only allow asking for visible
  /// posts (hidden or removed ones are for moderators and the author).
  /// The newest [limit] visible posts, live ([feedPage] at first).
  Stream<List<Post>> watchFeed({int limit = feedPage}) {
    return _db
        .collection('posts')
        .where('status', isEqualTo: 'visible')
        .orderBy('timestamp', descending: true)
        .limit(limit)
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs
                  .map(Post.fromFirestore)
                  .where((post) => post.isVisible)
                  .toList(),
        );
  }

  /// The post, or null if it is gone or she may no longer see it (hidden or
  /// removed, and she is not its author or a moderator).
  Stream<Post?> watchPost(String postId) {
    return _post(postId)
        .snapshots()
        .map(
          (snapshot) => snapshot.exists ? Post.fromFirestore(snapshot) : null,
        )
        .transform(_notAllowedAsNull<Post?>());
  }

  /// A "permission denied" answer means "not for you": treat it as gone.
  static StreamTransformer<T, T> _notAllowedAsNull<T>() =>
      StreamTransformer.fromHandlers(
        handleError: (error, stack, sink) {
          if (error is FirebaseException && error.code == 'permission-denied') {
            sink.add(null as T);
          } else {
            sink.addError(error, stack);
          }
        },
      );

  /// The first word of her Google name (see greetingName), if any. Read
  /// from the login on this phone, never written anywhere.
  String? get myGreetingName => greetingName(_auth.currentUser?.displayName);

  /// The name the Discuss greeting uses: the one she chose ("What should we
  /// call you?") or else the first word of her Google name. Live, so a
  /// change in Me shows at once. Null: just "Good morning".
  Stream<String?> watchGreetingName() {
    try {
      final google = myGreetingName;
      return watchProfile()
          .map((p) => p.callName ?? google)
          .handleError((Object _) {});
    } catch (_) {
      // Signed out (or no login to read): no name, just "Good morning".
      return Stream.value(null);
    }
  }

  /// Saves (or, with null, removes) the name Looma greets her with. Only in
  /// her private users/{uid} document, which only she can read; never in
  /// posts, replies, aliases, reports or chat profiles.
  Future<void> setCallName(String? name) {
    final clean = cleanCallName(name);
    return _me().set({
      'callName': clean ?? FieldValue.delete(),
    }, SetOptions(merge: true));
  }

  /// The signed-in person's id, or null when signed out.
  String? get myUid => _auth.currentUser?.uid;

  /// Creates a post (or a poll, with 2 to 4 [pollOptions]) and returns the
  /// alias the author will use in that thread.
  Future<String> createPost({
    required String categoryId,
    required String title,
    required String content,
    List<String>? pollOptions,
  }) async {
    final uid = _requireUid();
    final postRef = _db.collection('posts').doc();
    final alias = AliasGenerator.forThread(
      key: await _myAliasKey(),
      postId: postRef.id,
    );

    final batch = _db.batch();
    batch.set(postRef, {
      'alias': alias,
      'categoryId': categoryId,
      'title': title,
      'content': content,
      'timestamp': FieldValue.serverTimestamp(),
      'flagCount': 0,
      'meTooCount': 0,
      'commentCount': 0,
      'status': 'visible',
      if (pollOptions != null) ...{
        'type': 'poll',
        'options': pollOptions,
        'voteCounts': List.filled(pollOptions.length, 0),
      },
    });
    batch.set(_db.collection('authors').doc(postRef.id), {
      'authorId': uid,
      'createdAt': FieldValue.serverTimestamp(),
    });
    // Used by the security rules to allow one post per minute.
    // merge: keeps isWoman / birthYear in the same document.
    batch.set(_db.collection('users').doc(uid), {
      'lastPostAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    await batch.commit();

    _threadAliases[postRef.id] = alias;
    return alias;
  }

  /// True only for the author (the rules hide `authors` from everyone else).
  Future<bool> isMyPost(String postId) async {
    try {
      final snapshot = await _db.collection('authors').doc(postId).get();
      return snapshot.exists;
    } on FirebaseException {
      return false;
    }
  }

  Future<int> myPostCount() async {
    final uid = _requireUid();
    final snapshot =
        await _db.collection('authors').where('authorId', isEqualTo: uid).get();
    return snapshot.docs.length;
  }

  /// Her own discussions, newest first (including ones a moderator hid).
  Future<List<Post>> myPosts() async {
    final uid = _requireUid();
    final authored =
        await _db.collection('authors').where('authorId', isEqualTo: uid).get();
    return _postsByIds(authored.docs.map((d) => d.id));
  }

  Future<List<Post>> _postsByIds(Iterable<String> ids) async {
    // A post she may not see any more (hidden or removed, not hers) is
    // simply left out.
    Future<DocumentSnapshot<Map<String, dynamic>>?> read(String id) async {
      try {
        return await _post(id).get();
      } on FirebaseException catch (e) {
        if (e.code == 'permission-denied') return null;
        rethrow;
      }
    }

    final snapshots = await Future.wait(ids.map(read));
    final posts =
        snapshots
            .whereType<DocumentSnapshot<Map<String, dynamic>>>()
            .where((s) => s.exists)
            .map(Post.fromFirestore)
            .toList();
    posts.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return posts;
  }

  // ───────────────────────── Saved posts ─────────────────────────

  CollectionReference<Map<String, dynamic>> _saved() =>
      _me().collection('saved');

  Stream<bool> watchSaved(String postId) {
    return _saved().doc(postId).snapshots().map((s) => s.exists);
  }

  Future<void> setSaved(String postId, {required bool saved}) {
    final ref = _saved().doc(postId);
    return saved
        ? ref.set({'createdAt': FieldValue.serverTimestamp()})
        : ref.delete();
  }

  /// Saved posts that still exist and are visible, newest first.
  Future<List<Post>> savedPosts() async {
    final saved = await _saved().get();
    final posts = await _postsByIds(saved.docs.map((d) => d.id));
    return posts.where((p) => p.isVisible).toList();
  }

  /// Deletes her post completely, in this order: the replies and their
  /// private author records, the poll votes and the "Me too" taps under it,
  /// then the post, then her private "who wrote this" record last (the
  /// rules check it to allow the steps before).
  /// Deletes her post and everything under it. First she marks it
  /// "deleting": only then do the rules let her delete other members'
  /// replies, taps and votes under it, and nothing new can be added.
  Future<void> deletePost(String postId) async {
    final post = _post(postId);
    await post.update({'deleting': true});
    final replies = await post.collection('comments').get();
    final votes = await post.collection('votes').get();
    final reactions = await post.collection('reactions').get();

    final refs = <DocumentReference<Map<String, dynamic>>>[
      for (final reply in replies.docs) ...[
        reply.reference,
        post.collection('commentAuthors').doc(reply.id),
      ],
      for (final vote in votes.docs) vote.reference,
      for (final reaction in reactions.docs) reaction.reference,
    ];
    await _deleteAll(refs);
    await post.delete();
    await _db.collection('authors').doc(postId).delete();
  }

  /// Firestore batches hold up to 500 writes.
  Future<void> _deleteAll(
    List<DocumentReference<Map<String, dynamic>>> refs,
  ) async {
    for (var i = 0; i < refs.length; i += 400) {
      final batch = _db.batch();
      for (final ref in refs.skip(i).take(400)) {
        batch.delete(ref);
      }
      await batch.commit();
    }
  }

  // ───────────────────────── Comments ─────────────────────────

  /// Visible replies, oldest first (the rules only allow asking for these).
  Stream<List<Comment>> watchComments(String postId) {
    return _post(postId)
        .collection('comments')
        .where('status', isEqualTo: 'visible')
        .orderBy('timestamp')
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs
                  .map((doc) => Comment.fromFirestore(postId, doc))
                  .toList(),
        );
  }

  /// [asTeam]: a moderator answering as "Looma Team" (the rules refuse it
  /// for everyone else).
  Future<void> addComment({
    required String postId,
    required String content,
    String? parentCommentId,
    bool asTeam = false,
  }) async {
    final uid = _requireUid();
    final alias = asTeam ? teamAlias : await myAliasFor(postId);
    final commentRef = _post(postId).collection('comments').doc();

    final batch = _db.batch();
    batch.set(commentRef, {
      'alias': alias,
      'content': content,
      'timestamp': FieldValue.serverTimestamp(),
      'parentCommentId': parentCommentId,
      'status': 'visible',
      'flagCount': 0,
    });
    batch.set(_post(postId).collection('commentAuthors').doc(commentRef.id), {
      'authorId': uid,
      'createdAt': FieldValue.serverTimestamp(),
    });
    // The rules accept +1 only together with this reply (lastCommentId).
    batch.update(_post(postId), {
      'commentCount': FieldValue.increment(1),
      'lastCommentId': commentRef.id,
    });
    await batch.commit();
  }

  // ───────────────────────── Looma Buddy (moderators) ─────────────────────────

  /// Whether Buddy already replied to this post.
  Future<bool> hasBuddyReply(String postId) async {
    final snapshot =
        await _post(
          postId,
        ).collection('comments').doc(buddyReplyId(postId)).get();
    return snapshot.exists;
  }

  /// Buddy's one reply to a post (written by the moderator running the
  /// Buddy desk; the private author record is the moderator's, like
  /// "Looma Team" answers).
  Future<void> addBuddyReply({
    required String postId,
    required String content,
    String? guideId,
  }) async {
    final uid = _requireUid();
    final id = buddyReplyId(postId);
    final batch = _db.batch();
    batch.set(_post(postId).collection('comments').doc(id), {
      'alias': buddyAlias,
      'content': content,
      'timestamp': FieldValue.serverTimestamp(),
      'parentCommentId': null,
      'status': 'visible',
      'flagCount': 0,
      'isAi': true,
      // A verified guide, shown as a chip under the reply (Buddy only).
      if (guideId != null) 'guideId': guideId,
    });
    batch.set(_post(postId).collection('commentAuthors').doc(id), {
      'authorId': uid,
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.update(_post(postId), {
      'commentCount': FieldValue.increment(1),
      'lastCommentId': id,
    });
    await batch.commit();
  }

  /// Buddy puts a post in the Report queue for a person to check. No flag
  /// is added, so nothing is hidden: a moderator decides.
  Future<void> addBuddyReport({
    required Post post,
    required String reason,
  }) async {
    final title =
        post.title.length <= 120 ? post.title : post.title.substring(0, 120);
    await _db.collection('reports').doc('${post.id}_buddy').set({
      'postId': post.id,
      'postTitle': title,
      'reason': reason,
      'reporterId': 'buddy',
      'createdAt': FieldValue.serverTimestamp(),
      'status': 'open',
    });
  }

  /// Moderators: the post once, whatever its status (for "Ask Buddy").
  Future<Post?> postFor(String postId) async {
    final snapshot = await _post(postId).get();
    return snapshot.exists ? Post.fromFirestore(snapshot) : null;
  }

  // ───────────────────────── "Me too" ─────────────────────────

  /// True if she tapped "Me too" (a hashed key, or an older uid key).
  Stream<bool> watchMeToo(String postId) {
    final uid = _requireUid();
    final reactions = _post(postId).collection('reactions');
    final hashed = reactions.doc(reactionKeyFor(uid, postId)).snapshots();
    final legacy = reactions.doc(uid).snapshots();

    bool? a;
    bool? b;
    final subs = <StreamSubscription<Object?>>[];
    late final StreamController<bool> out;
    void emit() {
      if (a != null && b != null) out.add(a! || b!);
    }

    out = StreamController<bool>(
      onListen: () {
        subs
          ..add(
            hashed.listen((s) {
              a = s.exists;
              emit();
            }, onError: out.addError),
          )
          ..add(
            legacy.listen((s) {
              b = s.exists;
              emit();
            }, onError: out.addError),
          );
      },
      onCancel: () async {
        for (final s in subs) {
          await s.cancel();
        }
      },
    );
    return out.stream;
  }

  Future<void> setMeToo(String postId, {required bool on}) async {
    final uid = _requireUid();
    final reactions = _post(postId).collection('reactions');
    final reactionRef = reactions.doc(reactionKeyFor(uid, postId));

    final batch = _db.batch();
    if (on) {
      batch.set(reactionRef, {'createdAt': FieldValue.serverTimestamp()});
    } else {
      // Take back whichever tap she has (older taps used her uid).
      final legacy = await reactions.doc(uid).get();
      batch.delete(legacy.exists ? legacy.reference : reactionRef);
    }
    batch.update(_post(postId), {
      'meTooCount': FieldValue.increment(on ? 1 : -1),
    });
    await batch.commit();
  }

  // ───────────────────────── Polls ─────────────────────────

  DocumentReference<Map<String, dynamic>> _myVote(String postId) =>
      _post(postId).collection('votes').doc(voteKeyFor(_requireUid(), postId));

  /// True once she has voted in this poll (results are shown only then).
  Stream<bool> watchVoted(String postId) {
    return _myVote(postId).snapshots().map((s) => s.exists);
  }

  /// One vote, never changed. A transaction, so two people voting at the
  /// same moment both count (the rules check +1 on the latest counts).
  Future<void> vote(String postId, int option) async {
    final postRef = _post(postId);
    final voteRef = _myVote(postId);
    await _db.runTransaction((tx) async {
      final post = await tx.get(postRef);
      final counts = Post.fromMap(postId, post.data() ?? {}).voteCounts;
      if (option < 0 || option >= counts.length) {
        throw StateError('No such option.');
      }
      final updated = [...counts]..[option] += 1;
      tx.set(voteRef, {'createdAt': FieldValue.serverTimestamp()});
      tx.update(postRef, {'voteCounts': updated});
    });
  }

  // ───────────────────────── Small wins & themed weeks ─────────────────────────

  /// The Small wins thread that is running now, or null.
  Stream<SmallWinsThread?> watchSmallWins() {
    return _db
        .collection('threads')
        .orderBy('startsAt', descending: true)
        .limit(5)
        .snapshots()
        .map((snapshot) {
          final now = DateTime.now();
          for (final doc in snapshot.docs) {
            final thread = SmallWinsThread.fromMap(doc.id, doc.data());
            if (thread != null && thread.isActive(now)) return thread;
          }
          return null;
        });
  }

  /// Moderators: starts this week's Small wins thread (a "Looma Team" post
  /// pinned at the top of Discuss for 7 days).
  Future<void> startSmallWins(String title) async {
    final uid = _requireUid();
    final postRef = _db.collection('posts').doc();
    final now = DateTime.now();
    final batch = _db.batch();
    batch.set(postRef, {
      'alias': teamAlias,
      'categoryId': 'health_wellness',
      'title': title,
      'content':
          'Share one small good thing from your week. No likes and no '
          'counts here: just kind words.',
      'timestamp': FieldValue.serverTimestamp(),
      'flagCount': 0,
      'meTooCount': 0,
      'commentCount': 0,
      'status': 'visible',
    });
    batch.set(_db.collection('authors').doc(postRef.id), {
      'authorId': uid,
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.set(_db.collection('users').doc(uid), {
      'lastPostAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
    batch.set(_db.collection('threads').doc(postRef.id), {
      'title': title,
      'kind': 'smallWins',
      'startsAt': Timestamp.fromDate(now),
      'endsAt': Timestamp.fromDate(now.add(const Duration(days: 7))),
      'pinned': true,
    });
    await batch.commit();
  }

  /// The themed week banner while it is running, or null.
  Stream<ThemedWeek?> watchThemedWeek() {
    return _db.collection('themes').doc('current').snapshots().map((s) {
      final week = ThemedWeek.fromMap(s.data());
      return week != null && week.isActive(DateTime.now()) ? week : null;
    });
  }

  // ───────────────────────── Reports ─────────────────────────

  Future<bool> hasReported(String postId) async {
    final reporter = reporterIdFor(_requireUid());
    try {
      final snapshot =
          await _db.collection('reports').doc('${postId}_$reporter').get();
      return snapshot.exists;
    } on FirebaseException {
      return false;
    }
  }

  /// One report per person per post (the document id enforces it).
  /// The third report from different people hides the post automatically.
  Future<void> reportPost({required Post post, required String reason}) async {
    final reporter = reporterIdFor(_requireUid());
    final newCount = post.flagCount + 1;
    final shouldHide = newCount >= 3 && post.status == 'visible';

    final batch = _db.batch();
    batch.set(_db.collection('reports').doc('${post.id}_$reporter'), {
      'postId': post.id,
      'postTitle': post.title,
      'reason': reason,
      'reporterId': reporter,
      'createdAt': FieldValue.serverTimestamp(),
      'status': 'open',
    });
    batch.update(_post(post.id), {
      'flagCount': FieldValue.increment(1),
      'status': shouldHide ? 'hidden' : post.status,
    });
    await batch.commit();
  }

  /// Whether she already reported this reply (one report each).
  Future<bool> hasReportedComment(String postId, String commentId) async {
    final reporter = reporterIdFor(_requireUid());
    try {
      final snapshot =
          await _db
              .collection('reports')
              .doc('${postId}_${commentId}_$reporter')
              .get();
      return snapshot.exists;
    } on FirebaseException {
      return false;
    }
  }

  /// One report per person per reply; the third report from different
  /// people hides the reply automatically (same as posts).
  Future<void> reportComment({
    required Post post,
    required Comment comment,
    required String reason,
  }) async {
    final reporter = reporterIdFor(_requireUid());
    final newCount = comment.flagCount + 1;
    final shouldHide = newCount >= 3 && comment.status == 'visible';

    final batch = _db.batch();
    batch.set(
      _db.collection('reports').doc('${post.id}_${comment.id}_$reporter'),
      {
        'postId': post.id,
        'commentId': comment.id,
        'postTitle': post.title,
        'reason': reason,
        'reporterId': reporter,
        'createdAt': FieldValue.serverTimestamp(),
        'status': 'open',
      },
    );
    batch.update(_post(post.id).collection('comments').doc(comment.id), {
      'flagCount': FieldValue.increment(1),
      'status': shouldHide ? 'hidden' : comment.status,
    });
    await batch.commit();
  }

  /// Moderators: one reply, whatever its status (for the report queue).
  Future<Comment?> commentFor(String postId, String commentId) async {
    final snapshot =
        await _post(postId).collection('comments').doc(commentId).get();
    return snapshot.exists ? Comment.fromFirestore(postId, snapshot) : null;
  }

  /// Moderators: closes every open report on a reply, then keeps it
  /// (visible again, flags cleared) or removes it.
  Future<void> resolveCommentReports({
    required String postId,
    required String commentId,
    required bool removeReply,
  }) async {
    final open =
        await _db
            .collection('reports')
            .where('postId', isEqualTo: postId)
            .where('commentId', isEqualTo: commentId)
            .where('status', isEqualTo: 'open')
            .get();

    final batch = _db.batch();
    for (final doc in open.docs) {
      batch.update(doc.reference, {
        'status': removeReply ? 'removed' : 'dismissed',
        'reviewedAt': FieldValue.serverTimestamp(),
      });
    }
    batch.update(
      _post(postId).collection('comments').doc(commentId),
      removeReply
          ? {'status': 'removed'}
          : {'status': 'visible', 'flagCount': 0},
    );
    await batch.commit();
  }

  /// Reports I made, so I can see what happened to them.
  Stream<List<Report>> watchMyReports() {
    final reporter = reporterIdFor(_requireUid());
    return _db
        .collection('reports')
        .where('reporterId', isEqualTo: reporter)
        .snapshots()
        .map((snapshot) {
          final reports = snapshot.docs.map(Report.fromFirestore).toList();
          reports.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return reports;
        });
  }

  // ───────────────────────── Moderation ─────────────────────────

  /// Moderators are added by hand in the Firebase console
  /// (document `moderators/{uid}`), never from the app.
  Future<bool> isModerator() async {
    final user = _auth.currentUser;
    if (user == null) return false;
    try {
      final snapshot = await _db.collection('moderators').doc(user.uid).get();
      return snapshot.exists;
    } on FirebaseException {
      return false;
    }
  }

  Stream<List<Report>> watchOpenReports() {
    return _db
        .collection('reports')
        .where('status', isEqualTo: 'open')
        .snapshots()
        .map((snapshot) {
          final reports = snapshot.docs.map(Report.fromFirestore).toList();
          reports.sort((a, b) => a.createdAt.compareTo(b.createdAt));
          return reports;
        });
  }

  /// Closes every open report on a post. Either keeps the post (and clears
  /// its flags) or removes it from the app.
  Future<void> resolvePostReports({
    required String postId,
    required bool removePost,
  }) async {
    final open =
        await _db
            .collection('reports')
            .where('postId', isEqualTo: postId)
            .where('status', isEqualTo: 'open')
            .get();

    final batch = _db.batch();
    // Reply reports on this post are decided on their own.
    for (final doc in open.docs.where((d) => d.data()['commentId'] == null)) {
      batch.update(doc.reference, {
        'status': removePost ? 'removed' : 'dismissed',
        'reviewedAt': FieldValue.serverTimestamp(),
      });
    }
    batch.update(
      _post(postId),
      removePost
          ? {'status': 'removed'}
          : {'status': 'visible', 'flagCount': 0},
    );
    await batch.commit();
  }
}

enum SignInMethod { password, google, other }
