import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:women_community_support/core/constants/ai_text.dart';
import 'package:women_community_support/core/theme/app_theme.dart';
import 'package:women_community_support/data/ai/ai_config.dart';
import 'package:women_community_support/data/ai/ai_service.dart';
import 'package:women_community_support/data/ai/ai_usage.dart';
import 'package:women_community_support/data/ai/buddy_desk.dart';
import 'package:women_community_support/data/ai/fake_ai_service.dart';
import 'package:women_community_support/data/content_library.dart';
import 'package:women_community_support/data/models/post.dart';
import 'package:women_community_support/presentation/screens/buddy_desk_screen.dart';
import 'package:women_community_support/presentation/screens/me/privacy_centre_screen.dart';

/// AI demo, Phase 5: booth readiness (one AI call per Buddy post, today's
/// usage count, the privacy line).

class _NoPosts implements BuddyStore {
  @override
  Stream<List<Post>> watchNewPosts() => const Stream.empty();
  @override
  Future<bool> hasBuddyReply(String postId) async => false;
  @override
  Future<void> addBuddyReply({
    required String postId,
    required String content,
    String? guideId,
  }) async {}
  @override
  Future<void> addBuddyReport({
    required Post post,
    required String reason,
  }) async {}
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('Buddy: one answer for the check and the reply', () {
    test('a normal post: a reply', () {
      final a = BuddyAnswer.fromJson({
        'needsReview': false,
        'reason': '',
        'reply': ' Thank you for sharing. ',
      });
      expect(a.needsReview, isFalse);
      expect(a.reply, 'Thank you for sharing.');
    });

    test('needs review: no reply needed', () {
      final a = BuddyAnswer.fromJson({
        'needsReview': true,
        'reason': 'Selling bags.',
        'reply': '',
      });
      expect(a.needsReview, isTrue);
      expect(a.reason, 'Selling bags.');
    });

    test('no review and no reply: an error, nothing posted', () {
      expect(
        () => BuddyAnswer.fromJson({'needsReview': false, 'reply': ' '}),
        throwsA(isA<AiException>()),
      );
      // Only exactly true counts as "needs review".
      expect(
        () => BuddyAnswer.fromJson({'needsReview': 'yes'}),
        throwsA(isA<AiException>()),
      );
    });
  });

  group("today's AI usage", () {
    test('the quota day ends at midnight Pacific time', () {
      // Winter (PST, UTC-8): 07:59 UTC is still the day before.
      expect(
        AiUsage.pacificDay(DateTime.utc(2026, 12, 2, 7, 59)),
        '2026-12-01',
      );
      expect(AiUsage.pacificDay(DateTime.utc(2026, 12, 2, 8)), '2026-12-02');
      // Summer (PDT, UTC-7): the day changes at 07:00 UTC.
      expect(AiUsage.pacificDay(DateTime.utc(2026, 7, 2, 6, 59)), '2026-07-01');
      expect(AiUsage.pacificDay(DateTime.utc(2026, 7, 2, 7)), '2026-07-02');
      // 2026: summer time starts 8 March and ends 1 November.
      expect(AiUsage.pacificDay(DateTime.utc(2026, 3, 8, 9, 59)), '2026-03-08');
      expect(
        AiUsage.pacificDay(DateTime.utc(2026, 11, 1, 8, 59)),
        '2026-11-01',
      );
    });

    test(
      'counts every request, resets with the quota, survives a restart',
      () async {
        var now = DateTime.utc(2026, 12, 1, 10);
        final usage = AiUsage(now: () => now);
        await usage.load();
        final ai = CountingAiService(FakeAiService(), usage);

        await ai.askGuide(question: 'q', knowledge: 'k');
        await ai.kinderWords(content: 'c');
        await ai.buddyReply(
          title: 't',
          content: 'c',
          category: 'x',
          knowledge: 'k',
        );
        await ai.reviewSuggestion(content: 'c');
        expect(usage.today, 4);

        // A failed request still counts (Google counts it too).
        final failing = CountingAiService(
          FakeAiService(error: const AiException(AiErrorKind.busy)),
          usage,
        );
        await expectLater(
          failing.askGuide(question: 'q', knowledge: 'k'),
          throwsA(isA<AiException>()),
        );
        expect(usage.today, 5);

        // Saved on the phone: a new start reads it back.
        final again = AiUsage(now: () => now);
        await again.load();
        expect(again.today, 5);

        // After midnight Pacific: 0.
        now = DateTime.utc(2026, 12, 2, 8, 1);
        expect(usage.today, 0);
        await usage.record();
        expect(usage.today, 1);
      },
    );

    testWidgets('the Buddy desk shows the count, live', (tester) async {
      tester.view.physicalSize = const Size(390, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final usage = AiUsage();
      final desk = BuddyDesk(
        ai: FakeAiService(),
        store: _NoPosts(),
        library: ContentLibrary.parse(
          guidesJson: File('content/guides.json').readAsStringSync(),
          directoryJson: File('content/directory.json').readAsStringSync(),
        ),
      );
      addTearDown(desk.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: BuddyDeskScreen(desk: desk, usage: usage, keepAwake: false),
        ),
      );
      await tester.pump();
      expect(find.text(AiText.usageTitle), findsOneWidget);
      expect(find.text('0 of 500'), findsOneWidget);
      expect(find.textContaining(AiText.planNote), findsOneWidget);
      expect(find.textContaining(AiText.usageNote), findsOneWidget);

      await tester.runAsync(() async {
        await usage.record();
        await usage.record();
      });
      await tester.pump();
      expect(find.text('2 of 500'), findsOneWidget);
      expect(AiText.usageValue(12, null), '12');
    });

    test('the free plan note matches AiConfig', () {
      expect(AiConfig.dailyRequestLimit, 500);
      expect(AiConfig.minuteRequestLimit, 15);
      expect(
        AiText.planNote,
        'Free plan: 500 AI requests a day and 15 a minute, shared by '
        'everyone. Resets at 4 pm Malaysia time.',
      );
      expect(AiText.planNote, contains('${AiConfig.dailyRequestLimit} AI'));
      expect(AiText.planNote, contains('${AiConfig.minuteRequestLimit} a'));
    });
  });

  test(
    'Privacy centre: what the AI demo sends, and that chats are not saved',
    () {
      final texts = PrivacyCentreScreen.sections.map((s) => s.$2).toList();
      expect(texts, contains(AiText.aiPrivacy));
      expect(AiText.aiPrivacy, contains('Looma does not save these chats'));
      expect(AiText.aiPrivacy, contains('Google may review it'));
    },
  );
}
