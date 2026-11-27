import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:women_community_support/core/theme/app_colors.dart';
import 'package:women_community_support/core/theme/app_theme.dart';
import 'package:women_community_support/core/utils/greeting.dart';
import 'package:women_community_support/presentation/widgets/feed_greeting.dart';
import 'package:women_community_support/presentation/widgets/hero_card.dart';
import 'package:women_community_support/presentation/widgets/looma_cat_blink.dart';
import 'package:women_community_support/presentation/widgets/playful_cat.dart';

import 'support/real_fonts.dart';

DateTime _at(int h, [int m = 0]) => DateTime(2026, 11, 27, h, m);

final _card = find.byKey(const ValueKey('greeting-card'));
final _cat = find.byKey(const ValueKey('greeting-cat'));
final _checkIn = find.byKey(const ValueKey('greeting-check-in'));
final _breathe = find.byKey(const ValueKey('greeting-breathe'));

Future<void> _pump(
  WidgetTester tester, {
  required DateTime now,
  String? name = 'Najwa',
  double width = 390,
  double textScale = 1,
  bool dark = false,
  bool reduceMotion = false,
  VoidCallback? onCheckIn,
  VoidCallback? onBreathe,
}) async {
  tester.view.physicalSize = Size(width, 700);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: dark ? AppTheme.dark : AppTheme.light,
      builder:
          (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: reduceMotion,
            ),
            child: child!,
          ),
      home: Scaffold(
        body: ListView(
          children: [
            FeedGreeting(
              now: now,
              name: name,
              onCheckIn: onCheckIn ?? () {},
              onBreathe: onBreathe ?? () {},
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 500));
}

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(ValueKey(key))).data!;

void main() {
  setUpAll(loadRealFonts);

  group('line 2 follows the time slot', () {
    test('morning, afternoon, evening and late night, with boundaries', () {
      const morning = 'A gentle start. One small step at a time.';
      const afternoon = 'Pause for a moment. How is your day going?';
      const evening = 'You made it through today. Rest if you can.';
      const night = 'Cannot sleep? Try one slow breath with us.';
      expect(greetingLine(_at(5)), morning);
      expect(greetingLine(_at(11, 59)), morning);
      expect(greetingLine(_at(12)), afternoon);
      expect(greetingLine(_at(17, 59)), afternoon);
      expect(greetingLine(_at(18)), evening);
      expect(greetingLine(_at(21, 59)), evening);
      expect(greetingLine(_at(22)), night);
      expect(greetingLine(_at(0)), night);
      expect(greetingLine(_at(4, 59)), night);
    });

    for (final (hour, line) in [
      (8, 'A gentle start. One small step at a time.'),
      (14, 'Pause for a moment. How is your day going?'),
      (19, 'You made it through today. Rest if you can.'),
      (23, 'Cannot sleep? Try one slow breath with us.'),
    ]) {
      testWidgets('on the card at ${hour}h', (tester) async {
        await _pump(tester, now: _at(hour));
        expect(_text(tester, 'greeting-line'), line);
        expect(find.text(greetingReassurance), findsOneWidget);
      });
    }
  });

  testWidgets('with her name, and the heart', (tester) async {
    await _pump(tester, now: _at(14));
    expect(_text(tester, 'greeting'), 'Good afternoon, Najwa');
    expect(
      find.descendant(of: _card, matching: find.byIcon(Icons.favorite)),
      findsNothing, // Looma's own heart icon, not Material's
    );
    final row = find.ancestor(
      of: find.byKey(const ValueKey('greeting')),
      matching: find.byType(Row),
    );
    expect(
      find.descendant(of: row.first, matching: find.byType(Icon)),
      findsOneWidget,
    );
  });

  testWidgets('no name: just "Good afternoon"', (tester) async {
    await _pump(tester, now: _at(14), name: null);
    expect(_text(tester, 'greeting'), 'Good afternoon');
  });

  testWidgets('the two buttons call their screens', (tester) async {
    var checkIns = 0, breaths = 0;
    await _pump(
      tester,
      now: _at(14),
      onCheckIn: () => checkIns++,
      onBreathe: () => breaths++,
    );
    expect(find.text('Check in'), findsOneWidget);
    expect(find.text('Breathe 1 min'), findsOneWidget);
    await tester.tap(_checkIn);
    await tester.tap(_breathe);
    expect(checkIns, 1);
    expect(breaths, 1);
    // At least 44 px to tap.
    expect(tester.getSize(_checkIn).height, greaterThanOrEqualTo(44));
    expect(tester.getSize(_breathe).height, greaterThanOrEqualTo(44));
    expect(tester.getSemantics(_checkIn).label, 'Check in');
  });

  testWidgets('the painted cat peeks from the corner, cropped, no circle', (
    tester,
  ) async {
    await _pump(tester, now: _at(14));
    expect(find.byType(LoomaCatBlink), findsOneWidget);
    expect(find.byType(PeekingCat), findsNothing);
    final card = tester.getRect(_card);
    final cat = tester.getRect(
      find.descendant(of: _cat, matching: find.byType(LoomaCatBlink)),
    );
    // Bottom right, and the card's bottom edge crops it.
    expect(cat.center.dx, greaterThan(card.center.dx));
    expect(cat.bottom, greaterThan(card.bottom));
    expect(cat.top, lessThan(card.bottom));
  });

  for (final dark in [false, true]) {
    for (final hour in [8, 14, 19, 23]) {
      testWidgets('${dark ? 'dark' : 'light'} ${hour}h, 390 px: at most '
          '190 px; nothing under the cat', (tester) async {
        await _pump(tester, now: _at(hour), dark: dark);
        expect(tester.takeException(), isNull);
        expect(tester.getSize(_card).height, lessThanOrEqualTo(190));
        _expectClearOfCat(tester);
        // Side by side on a normal phone.
        expect(tester.getRect(_checkIn).top, tester.getRect(_breathe).top);
      });
    }
  }

  for (final dark in [false, true]) {
    for (final name in ['Najwa', 'Nurulhidayahtu', null]) {
      testWidgets('320 px, 2x text, ${dark ? 'dark' : 'light'}, name $name: '
          'no overflow; buttons wrap; the cat covers no text', (tester) async {
        await _pump(
          tester,
          now: _at(9),
          name: name,
          width: 320,
          textScale: 2,
          dark: dark,
        );
        expect(tester.takeException(), isNull);
        _expectClearOfCat(tester);
        // No room side by side: one under the other.
        expect(
          tester.getRect(_breathe).top,
          greaterThan(tester.getRect(_checkIn).top),
        );
      });
    }
  }

  test('text stays readable on any painting (AA), light and dark', () {
    // Text reaches at most this far across the card (see the 320 px and
    // 390 px checks above): the veil there is strong enough for AA even
    // over pure black or pure white paint.
    const veil = HeroVeil.greeting;
    double contrast(Color a, Color b) {
      final la = a.computeLuminance(), lb = b.computeLuminance();
      final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
      return (hi + 0.05) / (lo + 0.05);
    }

    for (final brightness in Brightness.values) {
      final palette =
          brightness == Brightness.dark ? AppPalette.dark : AppPalette.light;
      for (var x = 0.0; x <= 0.86; x += 0.02) {
        final tint = veil.colorAt(brightness, palette.discussHeroGradient, x);
        final alpha = veil.alphaAt(brightness, x);
        expect(alpha, greaterThanOrEqualTo(0.85), reason: 'x=$x');
        for (final paint in [
          const Color(0xFF000000),
          const Color(0xFFFFFFFF),
        ]) {
          final shown = Color.alphaBlend(tint.withValues(alpha: alpha), paint);
          expect(
            contrast(palette.text, shown),
            greaterThanOrEqualTo(4.5),
            reason: '$brightness x=$x over $paint',
          );
        }
      }
    }
  });

  testWidgets('Reduce motion: the cat is still (no blink timers)', (
    tester,
  ) async {
    await _pump(tester, now: _at(14), reduceMotion: true);
    expect(LoomaCatBlink.pendingTimers, 0);
  });
}

/// The greeting, its line, both buttons and the caption all end before the
/// cat, or above it.
void _expectClearOfCat(WidgetTester tester) {
  // The cat picture, and the yarn ball anywhere on its roll.
  final picture = tester.getRect(
    find.descendant(of: _cat, matching: find.byType(LoomaCatBlink)),
  );
  final ball = tester.getRect(find.byKey(const ValueKey('greeting-yarn')));
  final path = Rect.fromLTRB(
    ball.left - PlayfulCat.roll,
    ball.top,
    ball.right,
    ball.bottom,
  );
  for (final cat in [picture, path]) {
    _expectNothingOn(tester, cat);
  }
  // Inside the card, left to right.
  final card = tester.getRect(_card);
  expect(
    tester.getRect(find.byKey(const ValueKey('greeting'))).right,
    lessThanOrEqualTo(card.right),
  );
}

void _expectNothingOn(WidgetTester tester, Rect cat) {
  for (final finder in [
    find.byKey(const ValueKey('greeting')),
    find.byKey(const ValueKey('greeting-line')),
    _checkIn,
    _breathe,
    find.text(greetingReassurance),
  ]) {
    final rect = tester.getRect(finder);
    final overlap = rect.intersect(cat);
    expect(
      overlap.width > 0.5 && overlap.height > 0.5,
      isFalse,
      reason: '$finder at $rect, cat at $cat',
    );
  }
}
