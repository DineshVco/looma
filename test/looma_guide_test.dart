import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:women_community_support/core/constants/ai_text.dart';
import 'package:women_community_support/core/security/secure_store.dart';
import 'package:women_community_support/core/theme/app_theme.dart';
import 'package:women_community_support/data/ai/ai_config.dart';
import 'package:women_community_support/data/ai/ai_input_check.dart';
import 'package:women_community_support/data/ai/ai_service.dart';
import 'package:women_community_support/data/ai/fake_ai_service.dart';
import 'package:women_community_support/data/ai/guide_knowledge.dart';
import 'package:women_community_support/data/content_library.dart';
import 'package:women_community_support/presentation/providers/app_settings.dart';
import 'package:women_community_support/presentation/screens/care/care_screen.dart';
import 'package:women_community_support/presentation/screens/care/guides_screen.dart';
import 'package:women_community_support/presentation/screens/care/looma_guide_screen.dart';
import 'package:women_community_support/presentation/widgets/ai_tag.dart';
import 'package:women_community_support/presentation/widgets/paw_loader.dart';

/// AI demo, Phase 2: Looma Guide (LOOMA_AI_SPEC.md section 2).

/// A small library: one checked guide, one unchecked, one with [VERIFY]
/// left, and two help lines.
final _library = ContentLibrary.parse(
  guidesJson: jsonEncode({
    'guides': [
      {
        'id': 'exam-stress',
        'verified': true,
        'category': 'education',
        'title': 'Exam stress: small steps that help',
        'sections': [
          {'h': 'Start small', 'p': 'Study 25 minutes, rest 5.'},
        ],
      },
      {
        'id': 'draft-guide',
        'verified': false,
        'category': 'health_wellness',
        'title': 'An unchecked draft',
        'sections': [
          {'h': 'Draft', 'p': 'Not checked yet.'},
        ],
      },
      {
        'id': 'needs-check',
        'verified': true,
        'category': 'health_wellness',
        'title': 'Still has a mark',
        'sections': [
          {'h': 'Fact', 'p': 'A number [VERIFY] here.'},
        ],
      },
    ],
  }),
  directoryJson: jsonEncode({
    'entries': [
      {
        'id': 'talian-kasih',
        'name': 'Talian Kasih',
        'number': '15999',
        'helps': 'Abuse and family crises',
        'hours': '24 hours',
        'verified': true,
        'lastChecked': '2026-11-18',
      },
      {
        'id': 'wao-tina',
        'name': 'WAO TINA',
        'whatsapp': '018-988 8058',
        'helps': 'Text support',
        'verified': true,
      },
    ],
  }),
);

/// Answers only after [release] (to see the loader).
class _SlowAi extends FakeAiService {
  final release = Completer<void>();

  @override
  Future<GuideAnswer> askGuide({
    required String question,
    required String knowledge,
    List<AiTurn> history = const [],
  }) async {
    calls.add('askGuide: $question');
    await release.future;
    return guideAnswer;
  }
}

void _phone(WidgetTester tester, {double height = 1400}) {
  tester.view.physicalSize = Size(390, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _pumpGuide(
  WidgetTester tester,
  AiService ai, {
  bool reduceMotion = false,
}) async {
  _phone(tester);
  final bookmarks = GuideBookmarks(MemorySecureStore());
  await tester.pumpWidget(
    // The Guides library (opened after an error) reads bookmarks from the
    // app.
    Provider<GuideBookmarks>.value(
      value: bookmarks,
      child: MaterialApp(
        theme: AppTheme.light,
        builder:
            (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(disableAnimations: reduceMotion),
              child: child!,
            ),
        home: LoomaGuideScreen(ai: ai, library: _library, bookmarks: bookmarks),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> _ask(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.tap(find.byTooltip(AiText.send));
  // A few frames, so the scroll to the newest message can finish.
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('what the AI knows', () {
    test('only checked guides, every help line, how Looma works', () {
      final text = GuideKnowledge.build(_library);
      expect(text, contains('id: exam-stress'));
      expect(text, contains('Study 25 minutes'));
      expect(text, isNot(contains('draft-guide')));
      expect(text, isNot(contains('An unchecked draft')));
      expect(text, isNot(contains('needs-check')));
      expect(text, isNot(contains('[VERIFY')));
      expect(text, contains('id: talian-kasih'));
      expect(text, contains('call: 15999'));
      expect(text, contains('WhatsApp: 018-988 8058'));
      expect(text, contains('hours: 24 hours'));
      expect(text, contains('last checked: 2026-11-18'));
      expect(text, contains('Quick exit'));
      expect(text, contains('stored only on her phone'));
    });

    test('the real content files: no unchecked guide reaches the AI', () {
      final library = ContentLibrary.parse(
        guidesJson: File('content/guides.json').readAsStringSync(),
        directoryJson: File('content/directory.json').readAsStringSync(),
      );
      final text = GuideKnowledge.build(library);
      for (final g in library.guides) {
        expect(
          text.contains('id: ${g.id}\n'),
          g.publishable,
          reason: '${g.id} (verified: ${g.verified})',
        );
      }
      for (final e in library.directory) {
        expect(text, contains('id: ${e.id}\n'));
      }
    });

    test('made-up and unchecked source ids are dropped', () {
      final sources = resolveSources([
        'exam-stress',
        'made-up-guide',
        'talian-kasih',
        'exam-stress',
        'draft-guide',
        'needs-check',
        'fake-line',
      ], _library);
      expect(sources, hasLength(2));
      expect((sources[0] as GuideSourceGuide).guide.id, 'exam-stress');
      expect((sources[1] as GuideSourceLine).entry.id, 'talian-kasih');
    });
  });

  group('the safety check before sending', () {
    test('distress first, then personal details, then respect', () {
      expect(AiInputCheck.check('  '), AiInputVerdict.empty);
      expect(AiInputCheck.check('Tips for exam stress'), AiInputVerdict.ok);
      expect(AiInputCheck.check('Who can I call? 15999?'), AiInputVerdict.ok);
      expect(
        AiInputCheck.check('I want to die, call me 012-345 6789'),
        AiInputVerdict.distress,
      );
      for (final personal in [
        'my number is 012-345 6789',
        'email me at siti@mail.com',
        'IC 900101-14-5678',
        'IC 900101145678',
      ]) {
        expect(
          AiInputCheck.check(personal),
          AiInputVerdict.personalDetails,
          reason: personal,
        );
      }
      expect(AiInputCheck.check('you bitch'), AiInputVerdict.disrespectful);
    });
  });

  group('Looma Guide screen', () {
    testWidgets('empty: privacy note, AI tag, the cat and 4 suggestions', (
      tester,
    ) async {
      await _pumpGuide(tester, FakeAiService());
      expect(find.text(AiText.guideName), findsWidgets);
      expect(find.text(AiText.privacyNote), findsOneWidget);
      expect(find.byType(AiTag), findsOneWidget);
      expect(find.text(AiText.guideEmpty), findsOneWidget);
      for (final s in AiText.guideSuggestions) {
        expect(find.text(s), findsOneWidget, reason: s);
      }
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.maxLength, AiConfig.maxInputChars);
    });

    testWidgets('a suggestion asks; the answer has real sources and the '
        'footer', (tester) async {
      final ai = FakeAiService(
        guideAnswer: const GuideAnswer(
          answer: 'Study in small steps.',
          sourceIds: ['exam-stress', 'made-up', 'talian-kasih'],
        ),
      );
      await _pumpGuide(tester, ai);
      await tester.tap(find.text('Tips for exam stress'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(ai.calls, ['askGuide: Tips for exam stress']);
      expect(find.text('Tips for exam stress'), findsOneWidget); // her bubble
      expect(find.text('Study in small steps.'), findsOneWidget);
      expect(
        find.text('Guide: Exam stress: small steps that help'),
        findsOneWidget,
      );
      expect(find.text('Help line: Talian Kasih 15999'), findsOneWidget);
      expect(find.textContaining('made-up'), findsNothing);
      expect(find.text(AiText.mistakesNote), findsOneWidget);
      expect(find.text(AiText.talkTitle), findsNothing);
    });

    testWidgets('a guide chip opens that guide', (tester) async {
      final ai = FakeAiService(
        guideAnswer: const GuideAnswer(
          answer: 'See the guide.',
          sourceIds: ['exam-stress'],
        ),
      );
      await _pumpGuide(tester, ai);
      await _ask(tester, 'exam tips');
      await tester.tap(find.text('Guide: Exam stress: small steps that help'));
      await tester.pumpAndSettle();
      expect(find.byType(GuideDetailScreen), findsOneWidget);
    });

    testWidgets('showHelpLines: "Want to talk to someone?" with Get help', (
      tester,
    ) async {
      await _pumpGuide(
        tester,
        FakeAiService(
          guideAnswer: const GuideAnswer(
            answer: 'Please reach out.',
            showHelpLines: true,
          ),
        ),
      );
      await _ask(tester, 'someone hurts me at home');
      expect(find.text(AiText.talkTitle), findsOneWidget);
      expect(find.text(AiText.talkButton), findsOneWidget);
    });

    testWidgets('distress text never reaches the AI; the help lines show', (
      tester,
    ) async {
      final ai = FakeAiService();
      await _pumpGuide(tester, ai);
      await _ask(tester, 'I want to die');
      expect(ai.calls, isEmpty);
      expect(find.text(AiText.distressTitle), findsOneWidget);
      expect(find.text(AiText.distressHelp), findsOneWidget);
      expect(find.text('Call 999'), findsOneWidget);
    });

    testWidgets('personal details are blocked and kept in the box', (
      tester,
    ) async {
      final ai = FakeAiService();
      await _pumpGuide(tester, ai);
      for (final text in [
        'call me on 012-345 6789',
        'my email is siti@mail.com',
        'my IC is 900101-14-5678',
      ]) {
        await _ask(tester, text);
        expect(find.text(AiText.removePersonal), findsOneWidget);
        expect(find.text(text), findsOneWidget); // still in the field
      }
      expect(ai.calls, isEmpty);
    });

    testWidgets('abusive words are not sent', (tester) async {
      final ai = FakeAiService();
      await _pumpGuide(tester, ai);
      await _ask(tester, 'this app is shit sial');
      expect(find.text(AiText.keepRespectful), findsOneWidget);
      expect(ai.calls, isEmpty);
    });

    testWidgets('rate limit: the busy message', (tester) async {
      await _pumpGuide(
        tester,
        FakeAiService(error: const AiException(AiErrorKind.busy)),
      );
      await _ask(tester, 'How do I use Quick exit?');
      expect(
        find.text(
          'Looma Guide is busy right now. Please try again in a minute.',
        ),
        findsOneWidget,
      );
      expect(find.text(AiText.openGuides), findsNothing);
    });

    testWidgets('offline: its own message', (tester) async {
      await _pumpGuide(
        tester,
        FakeAiService(error: const AiException(AiErrorKind.offline)),
      );
      await _ask(tester, 'How do I use Quick exit?');
      expect(
        find.text("You're offline. Looma Guide needs the internet."),
        findsOneWidget,
      );
    });

    testWidgets('any other error: try again, and the Guides library', (
      tester,
    ) async {
      await _pumpGuide(
        tester,
        FakeAiService(error: const AiException(AiErrorKind.timeout)),
      );
      await _ask(tester, 'How do I use Quick exit?');
      expect(find.text(AiText.failed), findsOneWidget);
      await tester.tap(find.text(AiText.openGuides));
      await tester.pumpAndSettle();
      expect(find.byType(GuidesScreen), findsOneWidget);
    });

    testWidgets('after 8 turns: "Let\'s start fresh" clears the chat', (
      tester,
    ) async {
      final ai = FakeAiService();
      await _pumpGuide(tester, ai);
      for (var i = 0; i < AiConfig.maxTurns; i++) {
        await _ask(tester, 'question $i');
      }
      expect(ai.calls, hasLength(AiConfig.maxTurns));
      expect(find.byType(TextField), findsNothing);
      // The chat scrolled down to it by itself.
      expect(
        tester.getBottomLeft(find.text(AiText.startFresh)).dy,
        lessThan(1400),
      );
      await tester.tap(find.text(AiText.startFresh));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('question 0'), findsNothing);
      expect(find.byType(TextField), findsOneWidget);
      expect(find.text(AiText.guideEmpty), findsOneWidget);
    });

    testWidgets('waiting shows the paw loader', (tester) async {
      final ai = _SlowAi();
      await _pumpGuide(tester, ai);
      await _ask(tester, 'Is my journal private?');
      expect(find.byType(PawLoader), findsOneWidget);
      ai.release.complete();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(PawLoader), findsNothing);
    });

    testWidgets('Reduce motion: nothing moves, even while waiting', (
      tester,
    ) async {
      final ai = _SlowAi();
      await _pumpGuide(tester, ai, reduceMotion: true);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await _ask(tester, 'Is my journal private?');
      expect(find.byType(PawLoader), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      expect(tester.binding.hasScheduledFrame, isFalse);
      // The answer is simply there: no fade, no slide.
      ai.release.complete();
      await tester.pump();
      await tester.pump();
      final answer = find.text(FakeAiService().guideAnswer.answer);
      expect(answer, findsOneWidget);
      for (final fade in tester.widgetList<FadeTransition>(
        find.ancestor(of: answer, matching: find.byType(FadeTransition)),
      )) {
        expect(fade.opacity.value, 1);
      }
      // (The text box's blinking cursor is not motion: close the keyboard.)
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  });

  group('where Looma Guide is', () {
    Future<void> pumpWith(
      WidgetTester tester,
      Widget home, {
      required bool ai,
    }) async {
      _phone(tester, height: 3400);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: AppSettingsScope(
            settings: AppSettings(aiFeatures: ai),
            child: home,
          ),
        ),
      );
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('Care: the tile sits just above "Guides library"', (
      tester,
    ) async {
      await pumpWith(tester, const CareScreen(), ai: true);
      expect(find.text(AiText.guideName), findsOneWidget);
      expect(find.text(AiText.guideSubtitle), findsOneWidget);
      expect(find.byType(AiTag), findsOneWidget);
      final tile = tester.getTopLeft(find.text(AiText.guideName));
      final library = tester.getTopLeft(find.text('Guides library'));
      expect(tile.dy, lessThan(library.dy));
    });

    testWidgets('Care: no tile when AI is off', (tester) async {
      await pumpWith(tester, const CareScreen(), ai: false);
      expect(find.text(AiText.guideName), findsNothing);
      expect(find.byType(AiTag), findsNothing);
      expect(find.text('Guides library'), findsOneWidget);
    });

    testWidgets('Guides: "Can\'t find it?" link only when AI is on', (
      tester,
    ) async {
      final guides = GuidesScreen(
        library: _library,
        bookmarks: GuideBookmarks(MemorySecureStore()),
        includeDrafts: false,
      );
      await pumpWith(tester, guides, ai: true);
      expect(find.text(AiText.guideLink), findsOneWidget);
      await tester.tap(find.text(AiText.guideLink));
      await tester.pumpAndSettle();
      expect(find.byType(LoomaGuideScreen), findsOneWidget);
    });

    testWidgets('Guides: no link when AI is off', (tester) async {
      await pumpWith(
        tester,
        GuidesScreen(
          library: _library,
          bookmarks: GuideBookmarks(MemorySecureStore()),
          includeDrafts: false,
        ),
        ai: false,
      );
      expect(find.text(AiText.guideLink), findsNothing);
    });
  });
}
