import 'dart:async';
import 'dart:io';

import 'package:firebase_ai/firebase_ai.dart'
    show ServerException, FirebaseAIException;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:women_community_support/core/constants/ai_text.dart';
import 'package:women_community_support/core/theme/app_theme.dart';
import 'package:women_community_support/data/ai/ai_config.dart';
import 'package:women_community_support/data/ai/ai_input_check.dart'
    show AiSafetyGate;
import 'package:women_community_support/data/ai/ai_service.dart';
import 'package:women_community_support/data/ai/fake_ai_service.dart';
import 'package:women_community_support/presentation/providers/app_settings.dart';
import 'package:women_community_support/presentation/providers/theme_provider.dart';
import 'package:women_community_support/presentation/screens/profile_screen.dart'
    show SettingsSection;
import 'package:women_community_support/presentation/widgets/ai_gate.dart';
import 'package:women_community_support/presentation/widgets/ios.dart';

/// AI demo, Phase 1 (LOOMA_AI_SPEC.md): config, AiService, FakeAiService,
/// the on/off setting, and no key anywhere.
void main() {
  group('AiConfig', () {
    test('limits from the spec; a Flash model; on by default', () {
      expect(AiConfig.enabled, isTrue);
      expect(AiConfig.model, startsWith('gemini-'));
      expect(AiConfig.model, contains('flash'));
      expect(AiConfig.maxInputChars, 300);
      expect(AiConfig.maxTurns, 8);
      expect(AiConfig.timeout, const Duration(seconds: 20));
    });

    test('the model name lives only in AiConfig', () {
      for (final file in Directory('lib').listSync(recursive: true)) {
        if (file is! File || !file.path.endsWith('.dart')) continue;
        if (file.path.endsWith('ai_config.dart')) continue;
        expect(
          file.readAsStringSync().contains("'gemini-"),
          isFalse,
          reason: file.path,
        );
      }
    });

    test('what she types is cut to 300 characters', () {
      expect(AiSafetyGate.cut('  hi  ', AiConfig.maxInputChars), 'hi');
      expect(AiSafetyGate.cut('a' * 500, AiConfig.maxInputChars).length, 300);
    });
  });

  group('FakeAiService', () {
    test('answers every method and remembers what was sent', () async {
      final ai = FakeAiService();
      final guide = await ai.askGuide(question: 'Quick exit?', knowledge: 'k');
      expect(guide.answer, isNotEmpty);
      final kinder = await ai.kinderWords(title: 'T', content: 'C');
      expect(kinder.content, isNotEmpty);
      expect(
        (await ai.buddyReply(
          title: 'T',
          content: 'C',
          category: 'health',
          knowledge: 'k',
        )).reply,
        isNotEmpty,
      );
      final review = await ai.reviewSuggestion(content: 'C');
      expect(review.verdict, BuddyVerdict.keep);
      expect(ai.calls, hasLength(4));
      expect(ai.sentText, contains('Quick exit?'));
    });

    test('can fail on purpose, and still records the call', () async {
      final ai = FakeAiService(error: const AiException(AiErrorKind.busy));
      await expectLater(
        ai.askGuide(question: 'q', knowledge: 'k'),
        throwsA(
          isA<AiException>().having((e) => e.kind, 'kind', AiErrorKind.busy),
        ),
      );
      expect(ai.calls, ['askGuide: q']);
    });
  });

  group('reading the AI JSON', () {
    test('GuideAnswer: safe defaults; only text ids; empty is an error', () {
      final a = GuideAnswer.fromJson({
        'answer': ' Hold 1 second. ',
        'sourceIds': ['quick_exit', 3, '', null],
        'showHelpLines': 'yes',
      });
      expect(a.answer, 'Hold 1 second.');
      expect(a.sourceIds, ['quick_exit']);
      expect(a.showHelpLines, isFalse); // only exactly true counts
      expect(
        () => GuideAnswer.fromJson({'answer': '  '}),
        throwsA(isA<AiException>()),
      );
    });

    test('KinderText and BuddyReview', () {
      expect(KinderText.fromJson({'content': 'ok'}).title, '');
      expect(() => KinderText.fromJson({}), throwsA(isA<AiException>()));
      final r = BuddyReview.fromJson({'decision': 'remove', 'reason': 'Rude.'});
      expect(r.verdict, BuddyVerdict.remove);
      expect(
        () => BuddyReview.fromJson({'decision': 'maybe'}),
        throwsA(isA<AiException>()),
      );
    });
  });

  group('errors become simple messages', () {
    AiErrorKind kindOf(Object e) => AiException.from(e).kind;

    test('rate limit and quota: busy', () {
      expect(
        // firebase_ai's QuotaExceeded (not exported) carries this message.
        kindOf(FirebaseAIException('Quota exceeded for requests')),
        AiErrorKind.busy,
      );
      expect(
        kindOf(ServerException('429 Too Many Requests')),
        AiErrorKind.busy,
      );
      expect(
        AiText.forError(AiErrorKind.busy, 'Looma Guide'),
        'Looma Guide is busy right now. Please try again in a minute.',
      );
    });

    test('no internet: offline', () {
      expect(
        kindOf(Exception('SocketException: Failed host lookup')),
        AiErrorKind.offline,
      );
      expect(kindOf(Exception('XMLHttpRequest error.')), AiErrorKind.offline);
      expect(
        AiText.forError(AiErrorKind.offline, 'Looma Guide'),
        "You're offline. Looma Guide needs the internet.",
      );
    });

    test('timeout, blocked and anything else: try again', () {
      expect(kindOf(TimeoutException('slow')), AiErrorKind.timeout);
      expect(
        kindOf(FirebaseAIException('Response was blocked due to SAFETY')),
        AiErrorKind.blocked,
      );
      expect(kindOf(StateError('?')), AiErrorKind.failed);
      for (final k in [
        AiErrorKind.timeout,
        AiErrorKind.blocked,
        AiErrorKind.failed,
      ]) {
        expect(AiText.forError(k, 'Looma Guide'), AiText.failed);
      }
    });
  });

  group('AI demo features setting', () {
    test('on by default; remembered on the phone', () async {
      SharedPreferences.setMockInitialValues({});
      final settings = await AppSettings.load();
      expect(settings.aiFeatures, isTrue);
      await settings.setAiFeatures(false);
      expect((await AppSettings.load()).aiFeatures, isFalse);
    });

    Future<AppSettings> pumpGate(
      WidgetTester tester, {
      bool setting = true,
      bool enabled = true,
      bool withSettings = true,
    }) async {
      final settings = AppSettings(aiFeatures: setting);
      final gate = AiGate(enabled: enabled, child: const Text('AI entry'));
      await tester.pumpWidget(
        MaterialApp(
          home:
              withSettings
                  ? AppSettingsScope(settings: settings, child: gate)
                  : gate,
        ),
      );
      return settings;
    }

    testWidgets('AI entry points show when on', (tester) async {
      await pumpGate(tester);
      expect(find.text('AI entry'), findsOneWidget);
    });

    testWidgets('hidden when the setting is off, and at once when turned off', (
      tester,
    ) async {
      await pumpGate(tester, setting: false);
      expect(find.text('AI entry'), findsNothing);

      final settings = await pumpGate(tester);
      expect(find.text('AI entry'), findsOneWidget);
      SharedPreferences.setMockInitialValues({});
      await settings.setAiFeatures(false);
      await tester.pump();
      expect(find.text('AI entry'), findsNothing);
    });

    testWidgets('hidden when AiConfig.enabled is false, whatever the setting', (
      tester,
    ) async {
      await pumpGate(tester, enabled: false);
      expect(find.text('AI entry'), findsNothing);
    });

    testWidgets('hidden where no settings are provided', (tester) async {
      await pumpGate(tester, withSettings: false);
      expect(find.text('AI entry'), findsNothing);
    });

    testWidgets('Me → Settings: the switch turns AI off and on', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(390, 2000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final settings = AppSettings();
      await tester.pumpWidget(
        ChangeNotifierProvider<ThemeProvider>.value(
          value: ThemeProvider(),
          child: MaterialApp(
            theme: AppTheme.light,
            home: AppSettingsScope(
              settings: settings,
              child: Scaffold(
                body: ListenableBuilder(
                  listenable: settings,
                  builder:
                      (_, _) => ListView(
                        children: [
                          SettingsSection(settings: settings),
                          const AiGate(child: Text('AI entry')),
                        ],
                      ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.text(AiText.settingTitle), findsOneWidget);
      expect(find.text('AI entry'), findsOneWidget);

      final row = find.ancestor(
        of: find.text(AiText.settingTitle),
        matching: find.byType(GroupedRow),
      );
      final aiSwitch = find.descendant(
        of: row,
        matching: find.byType(LoomaSwitch),
      );
      await tester.tap(aiSwitch);
      await tester.pumpAndSettle();
      expect(settings.aiFeatures, isFalse);
      expect(find.text('AI entry'), findsNothing);

      await tester.tap(aiSwitch);
      await tester.pumpAndSettle();
      expect(settings.aiFeatures, isTrue);
      expect(find.text('AI entry'), findsOneWidget);
    });
  });

  group('no key, and the web can reach the AI', () {
    test('no API key anywhere in the app or web files', () {
      final files = [
        ...Directory('lib').listSync(recursive: true),
        ...Directory('web').listSync(recursive: true),
      ].whereType<File>().where(
        (f) => f.path.endsWith('.dart') || f.path.endsWith('.html'),
      );
      for (final file in files) {
        final text = file.readAsStringSync();
        // Firebase's own config keys (public) live only here.
        if (!file.path.endsWith('firebase_options.dart')) {
          expect(text.contains('AIza'), isFalse, reason: file.path);
        }
        expect(text.contains('GEMINI_API_KEY'), isFalse, reason: file.path);
        expect(
          text.contains('generativelanguage.googleapis.com'),
          isFalse,
          reason: '${file.path}: call Gemini through Firebase AI Logic only',
        );
      }
    });

    test('no Content Security Policy blocks Firebase AI Logic', () {
      for (final path in ['web/index.html', 'firebase.json']) {
        final text = File(path).readAsStringSync();
        if (text.toLowerCase().contains('content-security-policy')) {
          expect(
            text,
            contains('firebasevertexai.googleapis.com'),
            reason: '$path has a CSP: allow the Firebase AI endpoint',
          );
        }
      }
    });
  });
}
