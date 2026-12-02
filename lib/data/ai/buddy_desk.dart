import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../../core/constants/ai_text.dart';
import '../../core/constants/helplines.dart';
import '../../core/utils/alias.dart';
import '../../core/utils/content_filter.dart';
import '../content_library.dart';
import '../models/category.dart';
import '../models/post.dart';
import '../repositories/post_repository.dart';
import 'ai_input_check.dart';
import 'ai_service.dart';
import 'guide_knowledge.dart';

/// What the Buddy desk needs from the database. The real one is
/// [RepositoryBuddyStore]; tests use a fake.
abstract interface class BuddyStore {
  /// The newest visible posts, live.
  Stream<List<Post>> watchNewPosts();
  Future<bool> hasBuddyReply(String postId);

  /// [guideId]: a verified guide shown as a chip under the reply.
  Future<void> addBuddyReply({
    required String postId,
    required String content,
    String? guideId,
  });
  Future<void> addBuddyReport({required Post post, required String reason});
}

class RepositoryBuddyStore implements BuddyStore {
  RepositoryBuddyStore(this.repo);

  final PostRepository repo;

  @override
  Stream<List<Post>> watchNewPosts() => repo.watchFeed();

  @override
  Future<bool> hasBuddyReply(String postId) => repo.hasBuddyReply(postId);

  @override
  Future<void> addBuddyReply({
    required String postId,
    required String content,
    String? guideId,
  }) => repo.addBuddyReply(postId: postId, content: content, guideId: guideId);

  @override
  Future<void> addBuddyReport({required Post post, required String reason}) =>
      repo.addBuddyReport(post: post, reason: reason);
}

/// One line in the Buddy desk's live log (kept in memory only).
class BuddyLogEntry {
  const BuddyLogEntry(this.at, this.text);

  final DateTime at;
  final String text;
}

/// Checks Buddy's AI reply before it is posted (LOOMA_AI_SPEC 4.3, 4.5).
class BuddyReplyCheck {
  BuddyReplyCheck._();

  /// Things only a person could say. Buddy is not a person.
  static const List<String> bannedPhrases = [
    'me too',
    'me, too',
    'same here',
    'i also feel',
    'i feel the same',
    'as a woman',
    'as a mother',
    'i have been through',
    "i've been through",
    'i went through',
    'i know how you feel',
    'when i was',
  ];

  static final RegExp _link = RegExp(
    r'(https?://|www\.|\b[a-z0-9-]+\.(com|net|org|my|io|gov)\b)',
    caseSensitive: false,
  );

  /// Runs of 5 or more digits (with spaces or dashes): phone numbers.
  static final RegExp _number = RegExp(r'\d[\d \-]{3,}\d');

  static String _digits(String s) => s.replaceAll(RegExp(r'[^0-9]'), '');

  /// Every number Buddy may write: the directory's, and 999.
  static Set<String> allowedNumbers(ContentLibrary library) => {
    Helplines.emergency.number,
    for (final e in library.directory)
      for (final n in [e.number, e.sms, e.whatsapp])
        if (n != null) _digits(n),
  };

  /// Longest joke reply: one short line.
  static const int maxJokeWords = 25;

  /// "our guide", "the guide", "this guide"... (not "the guides don't
  /// cover it"): only allowed with a real guide chip under the reply.
  static final RegExp _namesAGuide = RegExp(
    r"\b(our|the|this|that|a|looma's)\s+guide\b(?!s)",
    caseSensitive: false,
  );

  /// The guide to show under the reply: only a verified guide's id, and
  /// never for a joke, casual or spam post. Unknown ids are dropped.
  static String? guideFor(BuddyAnswer answer, Set<String> verifiedIds) {
    final id = answer.guideId;
    if (id == null || !verifiedIds.contains(id)) return null;
    return switch (answer.kind) {
      BuddyPostKind.support ||
      BuddyPostKind.question ||
      BuddyPostKind.offtopic => id,
      BuddyPostKind.casual || BuddyPostKind.joke || BuddyPostKind.spam => null,
    };
  }

  /// The reply as it will be posted (with the AI line at the end), or null
  /// when it must not be posted: empty, too long, unkind, a banned phrase,
  /// a link, a number that is not in the directory, a guide named without
  /// a real guide ([hasGuide]), or a joke reply longer than one short line.
  static String? finish(
    String raw, {
    required Set<String> allowedNumbers,
    BuddyPostKind kind = BuddyPostKind.support,
    bool hasGuide = false,
  }) {
    var reply = raw.trim();
    // Never two AI lines.
    reply = reply.replaceAll(AiText.buddySignature, '').trim();
    if (reply.isEmpty) return null;
    final lower = reply.toLowerCase().replaceAll('’', "'");
    if (bannedPhrases.any(lower.contains)) return null;
    if (!hasGuide && _namesAGuide.hasMatch(reply)) return null;
    if (kind == BuddyPostKind.joke &&
        reply.split(RegExp(r'\s+')).length > maxJokeWords) {
      return null;
    }
    if (ContentFilter.isDisrespectful(reply)) return null;
    if (_link.hasMatch(reply)) return null;
    for (final m in _number.allMatches(reply)) {
      final digits = _digits(m[0]!);
      if (digits.length >= 5 && !allowedNumbers.contains(digits)) return null;
    }
    final text = '$reply\n\n${AiText.buddySignature}';
    return text.length <= 2000 ? text : null;
  }

  /// The fixed reply for a post that sounds like someone may be in danger.
  /// No AI. The numbers come from the directory, never typed by hand.
  static String helpLinesReply(ContentLibrary library) {
    String? line(String id, String name) {
      final entry = library.directory.where((e) => e.id == id).firstOrNull;
      final number = entry?.number;
      return number == null ? null : '$name $number';
    }

    final lines =
        [
          line('befrienders-kl', 'Befrienders KL'),
          line('talian-kasih', 'Talian Kasih'),
        ].whereType<String>().toList();
    final talk =
        lines.isEmpty
            ? ''
            : ' You can also talk to someone now: ${lines.join(' or ')}.';
    return "Thank you for sharing this. You don't have to carry it alone. "
        'If you are in danger, call ${Helplines.emergency.number}.$talk '
        "You'll find more help lines in Care → Get help."
        '\n\n${AiText.buddySignature}';
  }
}

/// Looma Buddy, running on a moderator's device (the app is on the free
/// plan: no server). While [on], it watches for NEW posts and, for each:
///
/// 1. Skips polls, Looma Team and Buddy posts, "Ask Looma Team" questions,
///    and posts Buddy already answered.
/// 2. Waits about 20 seconds.
/// 3. Distress: a fixed help-lines reply (NO AI) and the post goes to the
///    top of the Report queue ("Buddy: may need care").
/// 4. Otherwise ONE AI request checks the post and writes a reply. If the
///    post may break the rules: "Buddy: please review" in the queue, and
///    no reply. Buddy never hides or removes anything.
/// 5. Otherwise the reply is checked and posted as Looma Buddy (labelled
///    AI), ending with the AI line.
///
/// At most 1 reply every 20 seconds and 30 an hour. Only the post's title,
/// text and category (and the guides) go to the AI. The log is in memory
/// only.
class BuddyDesk extends ChangeNotifier {
  BuddyDesk({
    required this.ai,
    required this.store,
    required this.library,
    DateTime Function()? now,
    Future<void> Function(Duration)? wait,
  }) : _now = now ?? DateTime.now,
       _wait = wait ?? Future<void>.delayed;

  final AiService ai;
  final BuddyStore store;
  final ContentLibrary library;
  final DateTime Function() _now;
  final Future<void> Function(Duration) _wait;

  /// Time after a post before Buddy replies.
  static const Duration firstWait = Duration(seconds: 20);

  /// At most one reply in this time.
  static const Duration gap = Duration(seconds: 20);
  static const int maxPerHour = 30;

  /// Longest log kept.
  static const int maxLog = 50;

  bool _on = false;
  bool get on => _on;

  DateTime? _since;
  StreamSubscription<List<Post>>? _sub;
  final _queue = Queue<Post>();
  final _seen = <String>{};
  final _replies = <DateTime>[];
  bool _working = false;

  /// Bumped on every start and stop, so work from an earlier run stops.
  int _run = 0;

  final _log = <BuddyLogEntry>[];

  /// Newest first.
  List<BuddyLogEntry> get log => List.unmodifiable(_log);

  late final String _knowledge = GuideKnowledge.build(library);
  late final Set<String> _numbers = BuddyReplyCheck.allowedNumbers(library);
  late final Set<String> _guideIds = {
    for (final g in GuideKnowledge.guides(library)) g.id,
  };

  bool _disposed = false;

  void start() {
    if (_on || _disposed) return;
    _on = true;
    _run++;
    _since = _now();
    _sub = store.watchNewPosts().listen(_onPosts, onError: (_) {});
    _notify();
  }

  /// Never throws (the screen calls it without waiting while closing).
  Future<void> stop() async {
    if (!_on) return;
    _on = false;
    _run++;
    _queue.clear();
    final sub = _sub;
    _sub = null;
    try {
      await sub?.cancel();
    } catch (_) {}
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _on = false;
    _run++;
    _queue.clear();
    _sub?.cancel().catchError((_) {});
    _sub = null;
    super.dispose();
  }

  /// Safe after [dispose]: an AI answer (or error) can arrive after the
  /// desk is closed, and must not throw then.
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _write(String text) {
    if (_disposed) return;
    _log.insert(0, BuddyLogEntry(_now(), text));
    if (_log.length > maxLog) _log.removeLast();
    _notify();
  }

  /// Only posts created after Buddy was switched on, each once.
  void _onPosts(List<Post> posts) {
    final since = _since;
    if (!_on || since == null) return;
    final fresh =
        posts
            .where((p) => p.timestamp.isAfter(since) && _seen.add(p.id))
            .toList()
          ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
    _queue.addAll(fresh);
    unawaited(_work());
  }

  /// Runs in the background, so it never throws: an error with one post
  /// is logged and Buddy goes on with the next.
  Future<void> _work() async {
    if (_working) return;
    _working = true;
    final run = _run;
    try {
      while (_on && run == _run && _queue.isNotEmpty) {
        final post = _queue.removeFirst();
        try {
          await _handle(post, run);
        } catch (_) {
          _write(AiText.logFailed(post.title));
        }
      }
    } catch (_) {
      // Never let an error escape (it would be an "Uncaught Error").
    } finally {
      _working = false;
    }
    // Posts that arrived while stopping and starting again.
    if (_on && !_disposed && _queue.isNotEmpty) unawaited(_work());
  }

  /// Posts Buddy never answers.
  static bool skips(Post post) {
    return post.isPoll ||
        !post.isVisible ||
        AliasRules.isReserved(post.alias) ||
        post.categoryId == AppCategories.askLoomaId;
  }

  /// Under the hourly limit (older replies are forgotten).
  bool _underHourlyLimit() {
    final hourAgo = _now().subtract(const Duration(hours: 1));
    _replies.removeWhere((t) => t.isBefore(hourAgo));
    return _replies.length < maxPerHour;
  }

  /// Waits for [until] (if it is still to come). False if Buddy was
  /// switched off meanwhile.
  Future<bool> _waitUntil(DateTime until, int run) async {
    final left = until.difference(_now());
    if (left > Duration.zero) await _wait(left);
    return _on && run == _run;
  }

  /// At most one reply every 20 seconds: waits for the gap.
  Future<bool> _waitForGap(int run) async {
    if (_replies.isEmpty) return _on && run == _run;
    return _waitUntil(_replies.last.add(gap), run);
  }

  Future<void> _handle(Post post, int run) async {
    if (skips(post)) return;
    if (!await _waitUntil(post.timestamp.add(firstWait), run)) return;
    final title = post.title;
    try {
      if (await store.hasBuddyReply(post.id)) return;

      // Safety first: never sent to the AI.
      if (ContentFilter.suggestsDistress('${post.title} ${post.content}')) {
        try {
          await store.addBuddyReport(post: post, reason: AiText.reasonCare);
        } catch (_) {
          // Already in the queue (one Buddy report per post): the help
          // lines still matter more.
        }
        if (!_underHourlyLimit()) {
          _write(AiText.logLimit(title));
          return;
        }
        if (!await _waitForGap(run)) return;
        await store.addBuddyReply(
          postId: post.id,
          content: BuddyReplyCheck.helpLinesReply(library),
        );
        _replies.add(_now());
        _write(AiText.logHelpLines(title));
        return;
      }

      // Phone numbers, emails, IC numbers and links never go to the AI
      // (the AI service's gate refuses them too): skipped, and said so.
      if (AiInputCheck.hasPersonalDetails('${post.title}\n${post.content}')) {
        _write(AiText.logPersonal(title));
        return;
      }

      // Checked before asking the AI, so no quota is spent on a skip.
      if (!_underHourlyLimit()) {
        _write(AiText.logLimit(title));
        return;
      }

      // ONE request: the kind, the check and the reply together.
      final answer = await ai.buddyReply(
        title: post.title,
        content: post.content,
        category: AppCategories.fromId(post.categoryId)?.name ?? '',
        knowledge: _knowledge,
      );

      // A joke that hides real pain: a moderator looks first, then a
      // gentle reply (never playful). If the AI's reply fails the checks,
      // the fixed help-lines reply instead.
      if (answer.mayNeedCare) {
        try {
          await store.addBuddyReport(post: post, reason: AiText.reasonCare);
        } catch (_) {
          // Already in the queue: the reply still matters more.
        }
        final gentle =
            BuddyReplyCheck.finish(
              answer.reply,
              allowedNumbers: _numbers,
              kind: BuddyPostKind.support,
            ) ??
            BuddyReplyCheck.helpLinesReply(library);
        if (!await _waitForGap(run)) return;
        await store.addBuddyReply(postId: post.id, content: gentle);
        _replies.add(_now());
        _write(AiText.logCare(title));
        return;
      }

      // Spam or a possible rule break: no reply, a moderator decides.
      if (answer.needsReview) {
        await store.addBuddyReport(post: post, reason: AiText.reasonReview);
        _write(AiText.logFlagged(title));
        return;
      }

      final guideId = BuddyReplyCheck.guideFor(answer, _guideIds);
      final text = BuddyReplyCheck.finish(
        answer.reply,
        allowedNumbers: _numbers,
        kind: answer.kind,
        hasGuide: guideId != null,
      );
      if (text == null) {
        _write(AiText.logRejected(title));
        return;
      }
      if (!await _waitForGap(run)) return;
      await store.addBuddyReply(
        postId: post.id,
        content: text,
        guideId: guideId,
      );
      _replies.add(_now());
      _write(AiText.logReplied(title, answer.kind.name));
    } catch (e) {
      // Buddy was switched off or the desk closed meanwhile: say nothing.
      if (!_on || run != _run) return;
      _write(switch (AiException.from(e).kind) {
        AiErrorKind.busy => AiText.logBusy(title),
        AiErrorKind.refused => AiText.logPersonal(title),
        // Empty, or blocked by the AI's safety filters: nothing posted.
        AiErrorKind.blocked => AiText.logRejected(title),
        _ => AiText.logFailed(title),
      });
    }
  }
}
