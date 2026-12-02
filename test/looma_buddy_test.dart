import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:women_community_support/core/constants/ai_text.dart';
import 'package:women_community_support/core/theme/app_theme.dart';
import 'package:women_community_support/data/ai/ai_service.dart';
import 'package:women_community_support/data/ai/buddy_desk.dart';
import 'package:women_community_support/data/ai/fake_ai_service.dart';
import 'package:women_community_support/data/content_library.dart';
import 'package:women_community_support/data/models/comment.dart';
import 'package:women_community_support/data/models/post.dart';
import 'package:women_community_support/data/models/report.dart';
import 'package:women_community_support/data/repositories/post_repository.dart';
import 'package:women_community_support/presentation/screens/buddy_desk_screen.dart';
import 'package:women_community_support/presentation/screens/me/privacy_centre_screen.dart';
import 'package:women_community_support/presentation/screens/moderator_screen.dart';
import 'package:women_community_support/presentation/widgets/comment_tile.dart';
import 'package:women_community_support/presentation/widgets/ios.dart';
import 'package:women_community_support/presentation/widgets/team_badge.dart';

/// AI demo, Phase 4: Looma Buddy (LOOMA_AI_SPEC.md section 4).

final _library = ContentLibrary.parse(
  guidesJson: File('content/guides.json').readAsStringSync(),
  directoryJson: File('content/directory.json').readAsStringSync(),
);

final _t0 = DateTime(2026, 12, 1, 10);

Post _post(
  String id, {
  int afterSeconds = 1,
  String title = 'Group work',
  String content = 'Nobody in my group helps. What can I do?',
  String alias = 'Quiet Fern',
  String categoryId = 'education',
  String? type,
}) => Post(
  id: id,
  alias: alias,
  categoryId: categoryId,
  title: title,
  content: content,
  timestamp: _t0.add(Duration(seconds: afterSeconds)),
  type: type,
  options: type == 'poll' ? const ['Yes', 'No'] : const [],
  voteCounts: type == 'poll' ? const [0, 0] : const [],
);

/// The database, in memory.
class _Store implements BuddyStore {
  final posts = StreamController<List<Post>>.broadcast();
  final replies = <String, String>{};
  final reports = <String, String>{};

  /// Replies written at these (fake) times.
  final replyTimes = <DateTime>[];
  DateTime Function() now = () => _t0;

  @override
  Stream<List<Post>> watchNewPosts() => posts.stream;

  @override
  Future<bool> hasBuddyReply(String postId) async =>
      replies.containsKey(postId);

  @override
  Future<void> addBuddyReply({
    required String postId,
    required String content,
    String? guideId,
  }) async {
    // Like the rules: one Buddy reply per post (create only).
    if (replies.containsKey(postId)) throw StateError('exists');
    replies[postId] = content;
    replyTimes.add(now());
  }

  @override
  Future<void> addBuddyReport({
    required Post post,
    required String reason,
  }) async {
    if (reports.containsKey(post.id)) throw StateError('exists');
    reports[post.id] = reason;
  }
}

/// A clock that moves only when Buddy waits.
class _Clock {
  DateTime t = _t0;
  DateTime now() => t;
  Future<void> wait(Duration d) async => t = t.add(d);
}

({BuddyDesk desk, _Store store, FakeAiService ai, _Clock clock}) _desk({
  FakeAiService? ai,
}) {
  final clock = _Clock();
  final store = _Store()..now = clock.now;
  final fake =
      ai ??
      FakeAiService(
        buddyAnswer: const BuddyAnswer(
          reply:
              'Thank you for sharing. Try writing who does which part, with '
              'dates. The guide "When you do all the group work" may help.',
          // It names a guide, so it must carry the real guide's id.
          guideId: 'group-work',
        ),
      );
  final desk = BuddyDesk(
    ai: fake,
    store: store,
    library: _library,
    now: clock.now,
    wait: clock.wait,
  );
  return (desk: desk, store: store, ai: fake, clock: clock);
}

/// Lets the desk's async work run.
Future<void> _settle() async {
  for (var i = 0; i < 50; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  test('the Buddy alias is the same in the app and the repository', () {
    expect(LoomaBuddy.alias, PostRepository.buddyAlias);
    expect(PostRepository.buddyReplyId('p1'), 'buddy_p1');
  });

  group('the reply check', () {
    final numbers = BuddyReplyCheck.allowedNumbers(_library);

    test('always ends with the AI line', () {
      final text = BuddyReplyCheck.finish(
        'Thank you for sharing.',
        allowedNumbers: numbers,
      );
      expect(text, endsWith(AiText.buddySignature));
      // Never twice.
      final again = BuddyReplyCheck.finish(
        'Thanks. ${AiText.buddySignature}',
        allowedNumbers: numbers,
      );
      expect(AiText.buddySignature.allMatches(again!).length, 1);
    });

    test('things only a person could say are rejected', () {
      for (final reply in [
        'Me too, I know this feeling.',
        'As a woman, I understand.',
        "I've been through this.",
        'I have been through the same.',
        'I also feel this way sometimes.',
      ]) {
        expect(
          BuddyReplyCheck.finish(reply, allowedNumbers: numbers),
          isNull,
          reason: reply,
        );
      }
    });

    test('unkind words, links and made-up numbers are rejected', () {
      expect(
        BuddyReplyCheck.finish('Ignore that bitch.', allowedNumbers: numbers),
        isNull,
      );
      expect(
        BuddyReplyCheck.finish(
          'See www.example.com for help.',
          allowedNumbers: numbers,
        ),
        isNull,
      );
      expect(
        BuddyReplyCheck.finish('Call 012-345 6789.', allowedNumbers: numbers),
        isNull,
      );
      // A real number from the directory is fine.
      expect(
        BuddyReplyCheck.finish(
          'You can call Talian Kasih at 15999.',
          allowedNumbers: numbers,
        ),
        isNotNull,
      );
      expect(BuddyReplyCheck.finish('  ', allowedNumbers: numbers), isNull);
    });

    test('the help-lines reply: numbers from directory.json, AI line', () {
      final text = BuddyReplyCheck.helpLinesReply(_library);
      final befrienders = _library.directory.firstWhere(
        (e) => e.id == 'befrienders-kl',
      );
      final kasih = _library.directory.firstWhere(
        (e) => e.id == 'talian-kasih',
      );
      expect(text, contains('call 999'));
      expect(text, contains('Befrienders KL ${befrienders.number}'));
      expect(text, contains('Talian Kasih ${kasih.number}'));
      expect(text, contains('Care → Get help'));
      expect(text, endsWith(AiText.buddySignature));
    });
  });

  group('Buddy desk', () {
    test('a new post: waits 20 s, one reply labelled AI, logged', () async {
      final d = _desk();
      d.desk.start();
      d.store.posts.add([_post('p1')]);
      await _settle();

      expect(d.store.replies.keys, ['p1']);
      expect(d.store.replies['p1'], endsWith(AiText.buddySignature));
      expect(
        d.store.replyTimes.single.difference(_t0),
        greaterThanOrEqualTo(const Duration(seconds: 21)),
      );
      expect(d.desk.log.first.text, AiText.logReplied('Group work', 'support'));
      // Only the post's title, text and category went to the AI.
      // ONE request per post, with only the title, text and category.
      expect(d.ai.calls, [
        'buddyReply: Education | Group work | Nobody in my group '
            'helps. What can I do?',
      ]);
    });

    test(
      'distress: the fixed help-lines reply, top of the queue, no AI',
      () async {
        final d = _desk();
        d.desk.start();
        d.store.posts.add([
          _post('p1', title: 'Tired', content: 'I want to die. Nothing helps.'),
        ]);
        await _settle();

        expect(d.ai.calls, isEmpty);
        expect(d.store.replies['p1'], BuddyReplyCheck.helpLinesReply(_library));
        expect(d.store.reports['p1'], AiText.reasonCare);
        expect(d.desk.log.first.text, AiText.logHelpLines('Tired'));
      },
    );

    test(
      'a post that may break the rules: queued for review, no reply',
      () async {
        final d = _desk(
          ai: FakeAiService(
            buddyAnswer: const BuddyAnswer(
              needsReview: true,
              reason: 'Selling.',
            ),
          ),
        );
        d.desk.start();
        d.store.posts.add([_post('p1', title: 'Cheap bags for sale')]);
        await _settle();

        expect(d.store.replies, isEmpty);
        expect(d.store.reports['p1'], AiText.reasonReview);
        expect(d.ai.calls, hasLength(1)); // the check was the same request
        expect(d.desk.log.first.text, AiText.logFlagged('Cheap bags for sale'));
      },
    );

    test('a reply with a banned phrase is not posted', () async {
      final d = _desk(
        ai: FakeAiService(
          buddyAnswer: const BuddyAnswer(reply: 'Me too! As a woman I get it.'),
        ),
      );
      d.desk.start();
      d.store.posts.add([_post('p1')]);
      await _settle();
      expect(d.store.replies, isEmpty);
      expect(d.desk.log.first.text, AiText.logRejected('Group work'));
    });

    test('skips polls, Looma Team, Looma Buddy, Ask Looma Team and old '
        'posts', () async {
      final d = _desk();
      d.desk.start();
      d.store.posts.add([
        _post('old', afterSeconds: -60),
        _post('poll', type: 'poll'),
        _post('team', alias: 'Looma Team'),
        _post('buddy', alias: 'Looma Buddy'),
        _post('ask', categoryId: 'ask_looma'),
      ]);
      await _settle();
      expect(d.store.replies, isEmpty);
      expect(d.ai.calls, isEmpty);
    });

    test('one reply per post, even if the post arrives again', () async {
      final d = _desk();
      d.desk.start();
      d.store.posts.add([_post('p1')]);
      await _settle();
      d.store.posts.add([_post('p1'), _post('p2', afterSeconds: 2)]);
      await _settle();
      expect(d.store.replies.keys, ['p1', 'p2']);
      expect(d.ai.calls.where((c) => c.startsWith('buddyReply')), hasLength(2));
    });

    test('a post Buddy already answered is skipped', () async {
      final d = _desk();
      d.store.replies['p1'] = 'earlier';
      d.desk.start();
      d.store.posts.add([_post('p1')]);
      await _settle();
      expect(d.store.replies['p1'], 'earlier');
      expect(d.ai.calls, isEmpty);
    });

    test('at most 1 reply every 20 s and 30 an hour', () async {
      final d = _desk();
      d.desk.start();
      d.store.posts.add([
        for (var i = 0; i < 31; i++) _post('p$i', afterSeconds: 1 + i),
      ]);
      await _settle();

      expect(d.store.replies, hasLength(30));
      final times = d.store.replyTimes;
      for (var i = 1; i < times.length; i++) {
        expect(
          times[i].difference(times[i - 1]),
          greaterThanOrEqualTo(BuddyDesk.gap),
        );
      }
      expect(d.desk.log.first.text, AiText.logLimit('Group work'));
    });

    test('AI quota reached: skipped and logged, nothing posted', () async {
      final d = _desk(
        ai: FakeAiService(error: const AiException(AiErrorKind.busy)),
      );
      d.desk.start();
      d.store.posts.add([_post('p1')]);
      await _settle();
      expect(d.store.replies, isEmpty);
      expect(d.desk.log.first.text, AiText.logBusy('Group work'));
    });

    test('switched off: nothing more is written', () async {
      final d = _desk();
      d.desk.start();
      await d.desk.stop();
      d.store.posts.add([_post('p1')]);
      await _settle();
      expect(d.store.replies, isEmpty);
      expect(d.desk.on, isFalse);
    });
  });

  group('the AI badge', () {
    Future<void> pump(WidgetTester tester, Widget child) async {
      await tester.pumpWidget(
        MaterialApp(theme: AppTheme.light, home: Scaffold(body: child)),
      );
    }

    Comment reply(String alias, {bool isAi = false}) => Comment(
      id: 'c1',
      postId: 'p1',
      alias: alias,
      content: 'Hello',
      timestamp: _t0,
      isAi: isAi,
    );

    testWidgets('shows on Buddy replies, not on members\' replies', (
      tester,
    ) async {
      await pump(
        tester,
        CommentTile(comment: reply('Looma Buddy', isAi: true), isAuthor: false),
      );
      expect(find.text('Looma Buddy'), findsOneWidget);
      expect(find.byType(AiBadge), findsOneWidget);

      await pump(
        tester,
        CommentTile(comment: reply('Quiet Fern'), isAuthor: false),
      );
      expect(find.byType(AiBadge), findsNothing);
    });

    testWidgets('shows next to the alias line too', (tester) async {
      await pump(
        tester,
        const AliasLine(
          alias: 'Looma Buddy',
          text: 'Looma Buddy',
          trailing: ' · 2m',
        ),
      );
      expect(find.byType(AiBadge), findsOneWidget);
    });

    test('isAi is read from the reply', () {
      final c = Comment.fromMap('buddy_p1', 'p1', {
        'alias': 'Looma Buddy',
        'content': 'Hi',
        'isAi': true,
      });
      expect(c.isAi, isTrue);
      expect(Comment.fromMap('c1', 'p1', const {}).isAi, isFalse);
    });
  });

  group('Buddy desk screen', () {
    testWidgets('the warning, the switch and the live log', (tester) async {
      tester.view.physicalSize = const Size(390, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final d = _desk();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: BuddyDeskScreen(desk: d.desk, keepAwake: false),
        ),
      );
      await tester.pump();
      expect(find.text(AiText.deskWarning), findsOneWidget);
      expect(find.text(AiText.deskSwitch), findsOneWidget);
      expect(find.text(AiText.deskEmptyLog), findsOneWidget);
      expect(find.text(AiText.privacyNote), findsOneWidget);

      await tester.tap(find.byType(LoomaSwitch));
      await tester.pump();
      expect(d.desk.on, isTrue);

      await tester.runAsync(() async {
        d.store.posts.add([_post('p1')]);
        await _settle();
      });
      await tester.pump();
      expect(
        find.text(AiText.logReplied('Group work', 'support')),
        findsOneWidget,
      );

      await tester.tap(find.byType(LoomaSwitch));
      await tester.pump();
      expect(d.desk.on, isFalse);
    });
  });

  group('Report queue', () {
    Report report(String postId, String reason, int minutesAgo) => Report(
      id: '${postId}_$reason',
      postId: postId,
      postTitle: postId,
      reason: reason,
      createdAt: _t0.subtract(Duration(minutes: minutesAgo)),
      status: 'open',
    );

    test('"Buddy: may need care" goes to the top', () {
      final items = ModeratorScreen.group([
        report('old', 'Spam or advertising', 60),
        report('care', AiText.reasonCare, 1),
        report('mid', AiText.reasonReview, 30),
      ]);
      expect(items.map((i) => i.postId), ['care', 'old', 'mid']);
    });

    testWidgets('"Ask Buddy" shows a suggestion and a reason; distress is '
        'never sent', (tester) async {
      final ai = FakeAiService(
        review: const BuddyReview(
          verdict: BuddyVerdict.remove,
          reason: 'It insults another member.',
        ),
      );
      final repo = _Repo({
        'p1': _post('p1', title: 'Rude', content: 'You are all stupid.'),
        'p2': _post('p2', title: 'Heavy', content: 'I want to die.'),
      });
      ReportedItem item(String id) =>
          ReportedItem(postId: id, title: id, firstReportedAt: _t0)
            ..reasons.add('Harassment or hate');

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Column(
              children: [
                AskBuddy(item: item('p1'), repo: repo, ai: ai),
                AskBuddy(item: item('p2'), repo: repo, ai: ai),
              ],
            ),
          ),
        ),
      );
      await tester.tap(find.text(AiText.askBuddy).first);
      await tester.pump();
      await tester.pump();
      expect(find.text('Buddy suggests: Remove'), findsOneWidget);
      expect(find.text('It insults another member.'), findsOneWidget);

      await tester.tap(find.text(AiText.askBuddy));
      await tester.pump();
      await tester.pump();
      expect(find.text(AiText.buddyNotSent), findsOneWidget);
      expect(ai.calls, ['reviewSuggestion: Rude | You are all stupid.']);
    });
  });

  test('Privacy centre and onboarding say Buddy is an AI', () {
    expect(
      PrivacyCentreScreen.sections.map((s) => s.$2),
      contains(AiText.buddyPrivacy),
    );
    expect(AiText.buddyPrivacy, contains('never your name or email'));
    expect(
      File(
        'lib/presentation/screens/onboarding_screen.dart',
      ).readAsStringSync(),
      contains('AiText.buddyOnboarding'),
    );
  });
}

class _NoDb implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError('$i');
}

class _NoAuth implements FirebaseAuth {
  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError('$i');
}

class _Repo extends PostRepository {
  _Repo(this.posts) : super(firestore: _NoDb(), auth: _NoAuth());

  final Map<String, Post> posts;

  @override
  Future<Post?> postFor(String postId) async => posts[postId];
}
