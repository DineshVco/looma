import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:women_community_support/core/constants/ai_text.dart';
import 'package:women_community_support/core/theme/app_theme.dart';
import 'package:women_community_support/core/utils/content_filter.dart';
import 'package:women_community_support/data/ai/ai_config.dart';
import 'package:women_community_support/data/ai/ai_input_check.dart';
import 'package:women_community_support/data/ai/ai_service.dart';
import 'package:women_community_support/data/ai/ai_usage.dart';
import 'package:women_community_support/data/ai/buddy_desk.dart';
import 'package:women_community_support/data/ai/fake_ai_service.dart';
import 'package:women_community_support/data/content_library.dart';
import 'package:women_community_support/data/models/post.dart';
import 'package:women_community_support/presentation/widgets/kinder_words.dart';

/// One shared gate for every AI call: danger words, personal details, and
/// a safe length cut. No screen can skip it.

/// Every AI call, with [text] as what she (or a post) wrote.
Map<String, Future<Object?> Function(AiService, String)> _calls = {
  'Looma Guide': (ai, text) => ai.askGuide(question: text, knowledge: 'k'),
  'Kinder words': (ai, text) => ai.kinderWords(content: text),
  'Buddy reply':
      (ai, text) => ai.buddyReply(
        title: 'Hi',
        content: text,
        category: 'education',
        knowledge: 'k',
      ),
  'Ask Buddy': (ai, text) => ai.reviewSuggestion(content: text),
};

Matcher _refused(AiInputVerdict v) =>
    throwsA(isA<AiInputRefused>().having((e) => e.verdict, 'verdict', v));

void main() {
  group('danger words: English, Malay and Manglish', () {
    const danger = [
      // from the review
      "I can't go on",
      'I cant go on anymore',
      'i just want to disappear',
      'there is no reason to live',
      'everyone is better off without me',
      'I want to hurt myself',
      'aku nak mati',
      'tak nak hidup dah',
      'penat hidup macam ni',
      'rasa nak bunuh diri',
      'kms',
      // more, and misspellings
      'thinking about suicide',
      'sucide',
      'suicidal thoughts',
      'i wanna die',
      'I wish I was dead',
      'kil myself',
      'I want to end it all',
      'nothing to live for',
      "I don't want to live",
      'self-harm again',
      'cutting myself',
      'nk mati je rasa',
      'x nak hidup',
      'letih hidup',
      'lebih baik aku mati',
      'rasa nak hilang',
    ];
    for (final text in danger) {
      test('"$text"', () {
        expect(ContentFilter.suggestsDistress(text), isTrue, reason: text);
      });
    }

    test('everyday words are not danger words', () {
      for (final text in [
        'this exam is killing me',
        "I'm dying to see the new movie",
        'my phone died lol',
        'barang aku hilang je',
        'pokok tu tak hidup',
        'kill time before class',
        'I can go on a trip',
        'success in my studies',
        'penat sangat hari ni',
      ]) {
        expect(ContentFilter.suggestsDistress(text), isFalse, reason: text);
      }
    });
  });

  group('every AI call passes through the gate', () {
    for (final MapEntry(key: name, value: call) in _calls.entries) {
      test('$name: danger words never reach the AI', () async {
        final ai = FakeAiService();
        await expectLater(
          call(ai, 'tak nak hidup dah'),
          _refused(AiInputVerdict.distress),
        );
        expect(ai.calls, isEmpty);
      });

      test('$name: phone, email, IC and links never reach the AI', () async {
        for (final text in [
          'call me 012-345 6789',
          'me@mail.com',
          'IC 900101-14-5678',
          'see https://example.org',
          'go to www.example.org',
          'order at shop.my now',
          'bit.ly/abc',
        ]) {
          final ai = FakeAiService();
          await expectLater(
            call(ai, text),
            _refused(AiInputVerdict.personalDetails),
            reason: '$name: $text',
          );
          expect(ai.calls, isEmpty, reason: '$name: $text');
        }
      });
    }

    test(
      'lengths: Looma Guide 300 characters, everything else 1,500',
      () async {
        final ai = FakeAiService();
        final long = 'word ' * 1000;
        await ai.askGuide(question: long, knowledge: 'k');
        await ai.kinderWords(content: long);
        await ai.reviewSuggestion(content: long);
        String sent(String call) => call.split(': ').skip(1).join(': ');
        expect(sent(ai.calls[0]).length, lessThanOrEqualTo(300));
        expect(
          sent(ai.calls[1]).split(' | ').last.length,
          lessThanOrEqualTo(AiConfig.maxOtherChars),
        );
        expect(sent(ai.calls[2]).split(' | ').last.length, greaterThan(1400));
      },
    );

    test('a safe cut: never inside an emoji, at a space when close', () {
      // 299 letters then an emoji (2 code units): the emoji is left out,
      // never cut in half.
      final emoji = '${'a' * 299}😊😊';
      final cut = AiSafetyGate.cut(emoji, 300);
      expect(cut, '${'a' * 299}😊');
      expect(cut.characters.length, 300);
      // A word is not cut in half when a space is near.
      final words = AiSafetyGate.cut('hello wonderful world', 15);
      expect(words, 'hello');
      expect(AiSafetyGate.cut('  short  ', 300), 'short');
    });

    test('a refused call is not counted as an AI request', () async {
      SharedPreferences.setMockInitialValues({});
      final usage = AiUsage();
      final ai = CountingAiService(FakeAiService(), usage);
      await expectLater(
        ai.askGuide(question: 'kms', knowledge: 'k'),
        throwsA(isA<AiInputRefused>()),
      );
      expect(usage.today, 0);
      await ai.askGuide(question: 'How do I use Quick exit?', knowledge: 'k');
      expect(usage.today, 1);
    });

    test('a refusal is said simply', () {
      expect(
        AiText.forError(AiErrorKind.refused, 'Looma Guide'),
        AiText.refused,
      );
    });
  });

  test('the Privacy centre says exactly what the code sends', () {
    const t = AiText.aiPrivacy;
    // Every AI call is named, with its length limit.
    for (final name in [
      'Looma Guide',
      'Kinder words',
      'Looma Buddy',
      'Ask Buddy',
    ]) {
      expect(t, contains(name));
    }
    expect(t, contains('up to ${AiConfig.maxInputChars} characters'));
    expect(AiConfig.maxOtherChars, 1500);
    expect(t, contains('up to 1,500 characters'));
    // What the gate refuses.
    expect(t, contains('danger is never sent'));
    for (final item in ['phone number', 'email', 'IC number', 'link']) {
      expect(t, contains(item));
    }
    expect(t, contains('Looma does not save these chats'));
    expect(AiText.buddyPrivacy, contains('personal details or a'));
  });

  group('Looma Buddy', () {
    final library = ContentLibrary.parse(
      guidesJson: File('content/guides.json').readAsStringSync(),
      directoryJson: File('content/directory.json').readAsStringSync(),
    );

    test('a post with personal details: skipped and logged', () async {
      final posts = StreamController<List<Post>>.broadcast();
      final ai = FakeAiService();
      var t = DateTime(2026, 12, 2, 10);
      final desk = BuddyDesk(
        ai: ai,
        store: _Store(posts),
        library: library,
        now: () => t,
        wait: (d) async => t = t.add(d),
      );
      addTearDown(desk.dispose);
      desk.start();
      posts.add([
        Post(
          id: 'p1',
          alias: 'Quiet Fern',
          categoryId: 'education',
          title: 'Selling notes',
          content: 'WhatsApp me at 012-345 6789',
          timestamp: t.add(const Duration(seconds: 1)),
        ),
      ]);
      for (var i = 0; i < 50; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(ai.calls, isEmpty);
      expect(desk.log.single.text, AiText.logPersonal('Selling notes'));
      expect(desk.log.single.text, 'Skipped (personal details): Selling notes');
    });
  });

  testWidgets('Kinder words: text past 1,500 characters is kept, not lost', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final first = 'This group is useless. ${'x' * 1480}';
    const rest = ' And the end of my story.';
    final ai = FakeAiService(
      kinderText: const KinderText(content: 'This group is not helping.'),
    );
    KinderText? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder:
              (context) => TextButton(
                onPressed: () async {
                  picked = await Navigator.of(context).push<KinderText>(
                    MaterialPageRoute(
                      builder:
                          (_) => Scaffold(
                            body: KinderWordsSheet(
                              ai: ai,
                              title: '',
                              content: first + rest,
                            ),
                          ),
                    ),
                  );
                },
                child: const Text('open'),
              ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final suggest = find.text(AiText.kinderSuggest);
    if (suggest.evaluate().isNotEmpty) {
      await tester.tap(suggest);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }
    // Only the first part went to the AI ...
    expect(ai.calls.single.contains('And the end of my story'), isFalse);
    // ... and the rest is still there in what she would use.
    await tester.tap(find.text(AiText.useThis));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(picked!.content, startsWith('This group is not helping.'));
    expect(picked!.content, endsWith('And the end of my story.'));
  });
}

class _Store implements BuddyStore {
  _Store(this.posts);

  final StreamController<List<Post>> posts;

  @override
  Stream<List<Post>> watchNewPosts() => posts.stream;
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
