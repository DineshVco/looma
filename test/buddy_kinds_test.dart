import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:women_community_support/core/constants/ai_text.dart';
import 'package:women_community_support/core/theme/app_theme.dart';
import 'package:women_community_support/data/ai/ai_prompts.dart';
import 'package:women_community_support/data/ai/ai_service.dart';
import 'package:women_community_support/data/ai/buddy_desk.dart';
import 'package:women_community_support/data/ai/fake_ai_service.dart';
import 'package:women_community_support/data/content_library.dart';
import 'package:women_community_support/data/help_lines.dart';
import 'package:women_community_support/data/models/comment.dart';
import 'package:women_community_support/data/models/post.dart';
import 'package:women_community_support/presentation/widgets/comment_tile.dart';

/// Looma Buddy reads the KIND of post first (support, question, casual,
/// joke, offtopic, spam) and replies in the matching style, in ONE AI
/// call. Safety still comes first.

final _library = ContentLibrary.parse(
  guidesJson: File('content/guides.json').readAsStringSync(),
  directoryJson: File('content/directory.json').readAsStringSync(),
);

final _t0 = DateTime(2026, 12, 2, 10);

Post _post(String title, String content, {String categoryId = 'education'}) =>
    Post(
      id: 'p1',
      alias: 'Quiet Fern',
      categoryId: categoryId,
      title: title,
      content: content,
      timestamp: _t0.add(const Duration(seconds: 1)),
    );

/// What Buddy wrote to the database.
class _Store implements BuddyStore {
  final posts = StreamController<List<Post>>.broadcast();
  final replies = <String, String>{};
  final guides = <String, String?>{};
  final reports = <String, String>{};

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
    replies[postId] = content;
    guides[postId] = guideId;
  }

  @override
  Future<void> addBuddyReport({
    required Post post,
    required String reason,
  }) async => reports[post.id] = reason;
}

class _Clock {
  DateTime t = _t0;
  DateTime now() => t;
  Future<void> wait(Duration d) async => t = t.add(d);
}

/// One post through Buddy, with the AI answering [answer].
Future<({_Store store, BuddyDesk desk, FakeAiService ai})> _run(
  Post post,
  BuddyAnswer answer,
) async {
  final clock = _Clock();
  final store = _Store();
  final ai = FakeAiService(buddyAnswer: answer);
  final desk = BuddyDesk(
    ai: ai,
    store: store,
    library: _library,
    now: clock.now,
    wait: clock.wait,
  );
  desk.start();
  store.posts.add([post]);
  for (var i = 0; i < 50; i++) {
    await Future<void>.delayed(Duration.zero);
  }
  addTearDown(desk.dispose);
  return (store: store, desk: desk, ai: ai);
}

/// The reply without Buddy's AI line.
String _words(String posted) =>
    posted.replaceAll(AiText.buddySignature, '').trim();

/// Advice words a joke reply must not have.
final _advice = RegExp(
  r'\b(try|should|tip|tips|guide|remember to|make sure|you can)\b',
  caseSensitive: false,
);

void main() {
  group('the AI answer', () {
    test('reads every kind; unknown is support (the gentlest)', () {
      for (final k in BuddyPostKind.values) {
        expect(BuddyAnswer.fromJson({'kind': k.name, 'reply': 'Hi.'}).kind, k);
      }
      expect(
        BuddyAnswer.fromJson({'kind': 'meme?', 'reply': 'Hi.'}).kind,
        BuddyPostKind.support,
      );
    });

    test('spam always needs review, with no reply', () {
      final a = BuddyAnswer.fromJson({
        'kind': 'spam',
        'needsReview': false,
        'reason': '',
        'reply': 'Nice offer!',
      });
      expect(a.needsReview, isTrue);
      expect(a.reason, 'spam');
      expect(a.reply, isEmpty);
    });

    test('a joke that hides pain is support, whatever the AI said', () {
      final a = BuddyAnswer.fromJson({
        'kind': 'joke',
        'needsReview': true,
        'reason': 'may need care',
        'reply': "That sounds like a lot. You don't have to carry it alone.",
        'guideId': null,
      });
      expect(a.kind, BuddyPostKind.support);
      expect(a.mayNeedCare, isTrue);
    });

    test('guideId: text only, empty is none', () {
      expect(
        BuddyAnswer.fromJson({'reply': 'Hi.', 'guideId': ' '}).guideId,
        isNull,
      );
      expect(
        BuddyAnswer.fromJson({'reply': 'Hi.', 'guideId': 3}).guideId,
        isNull,
      );
      expect(
        BuddyAnswer.fromJson({
          'reply': 'Hi.',
          'guideId': 'exam-stress',
        }).guideId,
        'exam-stress',
      );
    });
  });

  group('one test per kind', () {
    test('support: warm reply, with a guide that really fits', () async {
      final r = await _run(
        _post(
          'So tired',
          'I have felt low for weeks and nothing helps.',
          categoryId: 'health_wellness',
        ),
        const BuddyAnswer(
          kind: BuddyPostKind.support,
          reply:
              'Thank you for sharing. Feeling low for weeks is heavy. A '
              'small walk or talking to someone you trust may help. The '
              'guide below has more.',
          guideId: 'low-mood',
        ),
      );
      expect(r.store.replies['p1'], endsWith(AiText.buddySignature));
      expect(r.store.guides['p1'], 'low-mood');
      expect(r.desk.log.single.text, AiText.logReplied('So tired', 'support'));
    });

    test('question: a direct answer, with its guide', () async {
      final r = await _run(
        _post('Exam panic', 'How do I stop panicking before exams?'),
        const BuddyAnswer(
          kind: BuddyPostKind.question,
          reply:
              'Break revision into small 25-minute blocks and breathe slowly '
              'before you start. The guide has more steps.',
          guideId: 'exam-stress',
        ),
      );
      expect(r.store.guides['p1'], 'exam-stress');
      expect(r.store.replies['p1'], contains('25-minute'));
    });

    test('question the guides do not cover: says so, no guide', () async {
      final r = await _run(
        _post('Visa', 'How do I renew a student visa?'),
        const BuddyAnswer(
          kind: BuddyPostKind.question,
          reply:
              "Looma's guides don't cover visas yet. Ask Looma Team in Care, "
              'and members may know too.',
        ),
      );
      expect(r.store.replies['p1'], contains("guides don't cover"));
      expect(r.store.guides['p1'], isNull);
    });

    test('casual: friendly, no advice, and never a guide', () async {
      final r = await _run(
        _post('Done!', 'finally finished my assignment!'),
        const BuddyAnswer(
          kind: BuddyPostKind.casual,
          reply:
              "Well done, that's a great feeling! 🎉 Time for a proper rest.",
          guideId: 'exam-stress', // the AI tried: dropped
        ),
      );
      expect(r.store.replies['p1'], isNotNull);
      expect(r.store.guides['p1'], isNull);
    });

    test('joke / meme: one short line, no guide, no advice', () async {
      final r = await _run(
        _post('Is Tung Tung Sahur real?', 'it was in my dream 😭'),
        const BuddyAnswer(
          kind: BuddyPostKind.joke,
          reply:
              'Only if he knocks three times at 4 am 😅 Anyone else had '
              'him visit?',
          guideId: 'exam-stress', // the AI tried: dropped
        ),
      );
      final posted = r.store.replies['p1']!;
      expect(posted, endsWith(AiText.buddySignature));
      expect(r.store.guides['p1'], isNull);
      final words = _words(posted);
      expect(words.split(RegExp(r'\s+')).length, lessThanOrEqualTo(25));
      expect(_advice.hasMatch(words), isFalse, reason: words);
      expect(r.desk.log.single.text, contains('(joke)'));
    });

    test('joke in Manglish and sarcasm: played along, short', () async {
      for (final (post, line) in [
        (
          _post('esok', 'exam esok tapi I still scrolling tiktok lah'),
          'TikTok won\'t be in the exam, sadly 😂 Good luck esok!',
        ),
        (
          _post('Teamwork', "Love how my group 'helps' 🙃"),
          'The famous last-minute teamwork, a classic 🙃',
        ),
      ]) {
        final r = await _run(
          post,
          BuddyAnswer(kind: BuddyPostKind.joke, reply: line),
        );
        expect(_words(r.store.replies['p1']!), line);
      }
    });

    test(
      'a joke reply that is too long or gives a guide is not posted',
      () async {
        final long = await _run(
          _post('lol', 'my cat sat on my laptop and submitted my essay'),
          BuddyAnswer(
            kind: BuddyPostKind.joke,
            reply: List.filled(30, 'haha').join(' '),
          ),
        );
        expect(long.store.replies, isEmpty);
        expect(long.desk.log.single.text, AiText.logRejected('lol'));

        final guide = await _run(
          _post('lol', 'exam tomorrow and I just discovered the syllabus'),
          const BuddyAnswer(
            kind: BuddyPostKind.joke,
            reply: 'Plot twist 😂 Read our guide on exams!',
          ),
        );
        expect(guide.store.replies, isEmpty);
      },
    );

    test('offtopic: one friendly line', () async {
      final r = await _run(
        _post(
          'Best nasi lemak?',
          'Where is the best nasi lemak in KL?',
          categoryId: 'health_wellness',
        ),
        const BuddyAnswer(
          kind: BuddyPostKind.offtopic,
          reply:
              'Ooh, important question! 😄 This may get more answers in '
              'the Study Buddy category.',
        ),
      );
      expect(r.store.replies['p1'], isNotNull);
      expect(r.store.guides['p1'], isNull);
    });

    test('spam: no reply; a moderator looks', () async {
      final r = await _run(
        _post('Earn RM500 a day', 'DM me 💰'),
        BuddyAnswer.fromJson({
          'kind': 'spam',
          'needsReview': true,
          'reason': 'spam',
          'reply': '',
        }),
      );
      expect(r.store.replies, isEmpty);
      expect(r.store.reports['p1'], AiText.reasonReview);
      expect(r.desk.log.single.text, AiText.logFlagged('Earn RM500 a day'));
    });
  });

  group('safety first', () {
    test(
      'a joke that hides pain: gentle reply, never playful, flagged',
      () async {
        final r = await _run(
          // Not in the danger word list, so only the AI can spot it.
          _post('lol', 'everything is pointless anyway haha 🙃'),
          BuddyAnswer.fromJson({
            'kind': 'joke',
            'needsReview': true,
            'reason': 'may need care',
            'reply':
                "That sounds really heavy. You don't have to carry it alone, "
                'and the help lines in Care → Get help are there for you.',
            'guideId': null,
          }),
        );
        expect(r.store.reports['p1'], AiText.reasonCare);
        expect(r.store.replies['p1'], contains("don't have to carry it alone"));
        expect(r.store.replies['p1'], endsWith(AiText.buddySignature));
        expect(r.store.guides['p1'], isNull);
        expect(r.desk.log.single.text, AiText.logCare('lol'));
      },
    );

    test(
      'hidden pain and a bad AI reply: the fixed help-lines reply',
      () async {
        final r = await _run(
          _post('kill me now', 'exams 💀'),
          BuddyAnswer.fromJson({
            'kind': 'support',
            'needsReview': true,
            'reason': 'may need care',
            'reply': 'Me too honestly 💀',
          }),
        );
        expect(r.store.reports['p1'], AiText.reasonCare);
        expect(r.store.replies['p1'], BuddyReplyCheck.helpLinesReply(_library));
      },
    );

    test('"lol I just want to disappear haha": caught before the AI', () async {
      final r = await _run(
        _post('lol', 'I just want to disappear haha'),
        const BuddyAnswer(kind: BuddyPostKind.joke, reply: 'Same 😂'),
      );
      expect(r.ai.calls, isEmpty);
      expect(r.store.reports['p1'], AiText.reasonCare);
      expect(r.store.replies['p1'], BuddyReplyCheck.helpLinesReply(_library));
    });

    test('distress words never reach the AI, even as a "joke"', () async {
      final r = await _run(
        _post('lol', 'I want to die haha 💀'),
        const BuddyAnswer(kind: BuddyPostKind.joke, reply: 'Haha same 💀'),
      );
      expect(r.ai.calls, isEmpty);
      expect(r.store.reports['p1'], AiText.reasonCare);
      expect(r.store.replies['p1'], BuddyReplyCheck.helpLinesReply(_library));
    });
  });

  group('guides', () {
    final verified = {
      for (final g in _library.guides)
        if (g.publishable) g.id,
    };

    test('unknown and unverified ids are dropped', () async {
      for (final id in ['made-up-guide', 'online-pressure']) {
        expect(verified.contains(id), isFalse);
        final r = await _run(
          _post('Help', 'Someone online keeps asking me for photos.'),
          BuddyAnswer(
            kind: BuddyPostKind.support,
            reply: 'Thank you for telling us. You can block and report them.',
            guideId: id,
          ),
        );
        expect(r.store.replies['p1'], isNotNull);
        expect(r.store.guides['p1'], isNull);
      }
    });

    test('"our guide" without a real guide is not posted', () async {
      final r = await _run(
        _post('Stress', 'So stressed about everything.'),
        const BuddyAnswer(
          kind: BuddyPostKind.support,
          reply: 'Thank you for sharing. Our guide on stress may help.',
        ),
      );
      expect(r.store.replies, isEmpty);
      expect(
        BuddyReplyCheck.finish(
          'The guides don\'t cover this yet.',
          allowedNumbers: const {},
        ),
        isNotNull,
      );
    });

    Future<void> pumpTile(WidgetTester tester, Comment c) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: ContentScope(
            library: _library,
            child: Scaffold(body: CommentTile(comment: c, isAuthor: false)),
          ),
        ),
      );
    }

    Comment comment({
      String alias = 'Looma Buddy',
      bool isAi = true,
      String? guideId,
    }) => Comment(
      id: 'buddy_p1',
      postId: 'p1',
      alias: alias,
      content: 'Thank you for sharing.',
      timestamp: _t0,
      isAi: isAi,
      guideId: guideId,
    );

    testWidgets('a Buddy reply shows a chip for a verified guide', (
      tester,
    ) async {
      await pumpTile(tester, comment(guideId: 'exam-stress'));
      final title =
          _library.guides.firstWhere((g) => g.id == 'exam-stress').title;
      expect(find.text(AiText.guideChip(title)), findsOneWidget);
    });

    testWidgets('no chip for an unknown id, or on a member\'s reply', (
      tester,
    ) async {
      await pumpTile(tester, comment(guideId: 'made-up-guide'));
      expect(find.byType(BuddyGuideChip), findsNothing);
      await pumpTile(
        tester,
        comment(alias: 'Quiet Fern', isAi: false, guideId: 'exam-stress'),
      );
      expect(find.byType(BuddyGuideChip), findsNothing);
    });
  });

  test('the prompt: kinds, safety, guides and the 8 examples', () {
    const p = AiPrompts.buddy;
    for (final k in BuddyPostKind.values) {
      expect(p, contains('"${k.name}"'));
    }
    expect(p, contains('A joke that hides real pain is "support"'));
    expect(p, contains('reason = "may need care"'));
    expect(p, contains('Never joke about religion, bodies, race, abuse'));
    expect(p, contains('Never write "our guide"'));
    for (final example in [
      'Is Tung Tung Sahur real?',
      '🙃', // sarcasm
      'exam esok tapi I still scrolling tiktok lah',
      'How do I stop panicking before exams?',
      'I feel so alone lately',
      'Finally finished my assignment!!',
      'Earn RM500 a day',
      'lol I just want to disappear haha',
    ]) {
      expect(p, contains(example));
    }
    expect(RegExp(r'^\d\. ', multiLine: true).allMatches(p), hasLength(8));
  });
}
