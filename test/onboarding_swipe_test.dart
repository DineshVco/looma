import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:women_community_support/core/theme/app_theme.dart';
import 'package:women_community_support/main.dart' show LoomaScrollBehavior;
import 'package:women_community_support/presentation/screens/onboarding_screen.dart';

import 'support/real_fonts.dart';

String _dots(WidgetTester tester) =>
    tester.getSemantics(find.byKey(const ValueKey('page-dots'))).label;

Future<void> _pump(
  WidgetTester tester, {
  double width = 390,
  double height = 844,
  double textScale = 1,
  bool reduceMotion = false,
  VoidCallback? onGetStarted,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light,
      // The app's own scroll behaviour (main.dart).
      scrollBehavior: const LoomaScrollBehavior(),
      builder:
          (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              disableAnimations: reduceMotion,
            ),
            child: child!,
          ),
      home: OnboardingScreen(
        onGetStarted: onGetStarted ?? () {},
        onSignIn: () {},
      ),
    ),
  );
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// A quick left swipe (a flick) from [from] with [kind] (touch or mouse).
Future<void> _swipeLeft(
  WidgetTester tester,
  Offset from, {
  PointerDeviceKind kind = PointerDeviceKind.touch,
  double distance = 200,
}) async {
  await tester.flingFrom(from, Offset(-distance, 0), 1200, deviceKind: kind);
  await _settle(tester);
}

void main() {
  setUpAll(loadRealFonts);

  for (final kind in [PointerDeviceKind.touch, PointerDeviceKind.mouse]) {
    testWidgets('a left swipe (${kind.name}) on the welcome cards moves on', (
      tester,
    ) async {
      await _pump(tester);
      expect(_dots(tester), 'Page 1 of 4');
      // Right on the feature cards, inside the page's vertical scroll.
      final card = tester.getCenter(find.text('Browse by Category'));
      await _swipeLeft(tester, card, kind: kind);
      expect(_dots(tester), 'Page 2 of 4');
      await _swipeLeft(tester, const Offset(300, 400), kind: kind);
      expect(_dots(tester), 'Page 3 of 4');
    });
  }

  testWidgets('a slightly diagonal swipe still turns the page', (tester) async {
    await _pump(tester);
    await tester.flingFrom(
      const Offset(300, 420),
      const Offset(-200, 50),
      1200,
    );
    await _settle(tester);
    expect(_dots(tester), 'Page 2 of 4');
  });

  testWidgets('the welcome page still scrolls up and down', (tester) async {
    await _pump(tester, width: 320, height: 640, textScale: 2);
    final scroll = find.byKey(const ValueKey('welcome-scroll'));
    final before =
        tester
            .state<ScrollableState>(
              find.descendant(of: scroll, matching: find.byType(Scrollable)),
            )
            .position
            .pixels;
    await tester.drag(scroll, const Offset(0, -200));
    await _settle(tester);
    final after =
        tester
            .state<ScrollableState>(
              find.descendant(of: scroll, matching: find.byType(Scrollable)),
            )
            .position
            .pixels;
    expect(after, greaterThan(before));
    expect(_dots(tester), 'Page 1 of 4');
  });

  testWidgets('320 px, 2x text: swiping works', (tester) async {
    await _pump(tester, width: 320, height: 640, textScale: 2);
    await _swipeLeft(tester, const Offset(250, 300), distance: 180);
    expect(_dots(tester), 'Page 2 of 4');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a swipe starting at the left edge still turns back a page', (
    tester,
  ) async {
    await _pump(tester);
    await _swipeLeft(tester, const Offset(300, 420));
    expect(_dots(tester), 'Page 2 of 4');
    // From 30 px in (iPhone's back gesture starts at the very edge).
    await tester.flingFrom(const Offset(30, 420), const Offset(200, 0), 1200);
    await _settle(tester);
    expect(_dots(tester), 'Page 1 of 4');
  });

  testWidgets('the dots are buttons that open their page', (tester) async {
    await _pump(tester);
    await tester.tap(find.bySemanticsLabel('Go to page 3'));
    await _settle(tester);
    expect(_dots(tester), 'Page 3 of 4');
    await tester.tap(find.bySemanticsLabel('Go to page 1'));
    await _settle(tester);
    expect(_dots(tester), 'Page 1 of 4');
  });

  testWidgets('Next goes on, page by page; none on the last page', (
    tester,
  ) async {
    await _pump(tester);
    final next = find.byKey(const ValueKey('onboarding-next'));
    for (final page in ['Page 2 of 4', 'Page 3 of 4', 'Page 4 of 4']) {
      await tester.tap(next);
      await _settle(tester);
      expect(_dots(tester), page);
    }
    expect(next.hitTestable(), findsNothing);
  });

  testWidgets('Reduce motion: Next and the dots jump without sliding', (
    tester,
  ) async {
    await _pump(tester, reduceMotion: true);
    await tester.tap(find.byKey(const ValueKey('onboarding-next')));
    await tester.pump();
    await tester.pump();
    expect(_dots(tester), 'Page 2 of 4');
    await tester.tap(find.bySemanticsLabel('Go to page 4'));
    await tester.pump();
    await tester.pump();
    expect(_dots(tester), 'Page 4 of 4');
  });

  testWidgets('Get Started works from any page', (tester) async {
    for (final page in [1, 3]) {
      var started = 0;
      await _pump(tester, onGetStarted: () => started++);
      if (page > 1) {
        await tester.tap(find.bySemanticsLabel('Go to page $page'));
        await _settle(tester);
      }
      await tester.tap(find.text('Get Started'));
      await tester.pump();
      expect(started, 1, reason: 'page $page');
    }
  });

  test('mouse and trackpad can drag on the web, as well as touch', () {
    const behavior = LoomaScrollBehavior();
    expect(
      behavior.dragDevices,
      containsAll([
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      ]),
    );
  });
}
