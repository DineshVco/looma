import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:women_community_support/core/theme/app_theme.dart';
import 'package:women_community_support/presentation/widgets/feed_greeting.dart';
import 'package:women_community_support/presentation/widgets/looma_cat_blink.dart';
import 'package:women_community_support/presentation/widgets/playful_cat.dart';

final _closedEyes = find.byKey(const ValueKey('cat-closed-eyes'));
final _ball = find.byKey(const ValueKey('greeting-yarn'));
final _tilt = find.byKey(const ValueKey('playful-cat-tilt'));

double _eyesClosed(WidgetTester tester) =>
    tester.widget<Opacity>(_closedEyes).opacity;

double _tiltAngle(WidgetTester tester) => tester
    .widget<Transform>(_tilt)
    .transform
    .getRotation()
    .entry(1, 0)
    .let((s) => math.asin(s.clamp(-1.0, 1.0)));

double _ballX(WidgetTester tester) => tester.getTopLeft(_ball).dx;

PlayfulCatState _state(WidgetTester tester) =>
    tester.state<PlayfulCatState>(find.byType(PlayfulCat).first);

/// The greeting card, as on Discuss.
Widget _card({bool reduceMotion = false, bool visible = true}) => MaterialApp(
  theme: AppTheme.light,
  builder:
      (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
        child: child!,
      ),
  home: Scaffold(
    body: TickerMode(
      enabled: visible,
      child: ListView(
        children: [
          FeedGreeting(
            now: DateTime(2026, 11, 27, 14),
            name: 'Najwa',
            onCheckIn: () {},
            onBreathe: () {},
          ),
        ],
      ),
    ),
  ),
);

Future<void> _pumpCard(
  WidgetTester tester, {
  bool reduceMotion = false,
  bool visible = true,
}) async {
  tester.view.physicalSize = const Size(390, 700);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_card(reduceMotion: reduceMotion, visible: visible));
  await tester.pump();
}

/// Removes the card so no timer is left for the test framework.
Future<void> _done(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump();
}

void main() {
  testWidgets('on the card it blinks after 3 seconds, not before, softly', (
    tester,
  ) async {
    await _pumpCard(tester);
    expect(LoomaCatBlink.pendingTimers, 1); // really waiting to blink
    for (var ms = 0; ms < 2900; ms += 50) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(_eyesClosed(tester), 0, reason: 'at ${ms + 50} ms');
    }
    var most = 0.0;
    for (var ms = 2900; ms < 5300; ms += 20) {
      await tester.pump(const Duration(milliseconds: 20));
      most = math.max(most, _eyesClosed(tester));
    }
    expect(most, greaterThan(0.5)); // a clear blink
    expect(LoomaCatBlink.blink, const Duration(milliseconds: 180));
    await _done(tester);
  });

  testWidgets('it breathes: a slow 3 px rise and fall', (tester) async {
    await _pumpCard(tester);
    final rises = <double>[];
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      final move = tester.widget<Transform>(
        find.ancestor(of: _tilt, matching: find.byType(Transform)).first,
      );
      rises.add(move.transform.getTranslation().y);
    }
    expect(rises.reduce(math.min), closeTo(-3, 0.3));
    expect(rises.reduce(math.max), lessThanOrEqualTo(0));
    await _done(tester);
  });

  testWidgets('the ball rolls 24 px left and back; the head tilts at most 6°', (
    tester,
  ) async {
    await _pumpCard(tester);
    final rest = _ballX(tester);
    // Nothing for the first 8 seconds.
    for (var ms = 0; ms < 7900; ms += 100) {
      await tester.pump(const Duration(milliseconds: 100));
      expect(_ballX(tester), rest, reason: 'at ${ms + 100} ms');
      expect(_tiltAngle(tester), 0);
    }
    // Within the next 2 s it starts; it then takes 2.5 s.
    var leftMost = rest, mostTilt = 0.0;
    for (var ms = 7900; ms < 12600; ms += 20) {
      await tester.pump(const Duration(milliseconds: 20));
      leftMost = math.min(leftMost, _ballX(tester));
      final tilt = _tiltAngle(tester);
      expect(tilt.abs(), lessThanOrEqualTo(6 * math.pi / 180 + 1e-6));
      mostTilt = math.max(mostTilt, tilt.abs());
    }
    expect(rest - leftMost, closeTo(PlayfulCat.roll, 0.5));
    expect(mostTilt, greaterThan(5 * math.pi / 180)); // it does look
    // Back where it was, the cat upright, and the next roll planned.
    expect(_ballX(tester), rest);
    expect(_tiltAngle(tester), 0);
    expect(_state(tester).playScheduled, isTrue);
    await _done(tester);
  });

  testWidgets('Reduce motion: a still picture, no timers', (tester) async {
    await _pumpCard(tester, reduceMotion: true);
    final rest = _ballX(tester);
    await tester.pump(const Duration(seconds: 12));
    expect(_state(tester).moving, isFalse);
    expect(LoomaCatBlink.pendingTimers, 0);
    expect(_eyesClosed(tester), 0);
    expect(_ballX(tester), rest);
    expect(_tiltAngle(tester), 0);
  });

  testWidgets('not visible (another page or tab): still, no timers', (
    tester,
  ) async {
    await _pumpCard(tester, visible: false);
    expect(_state(tester).moving, isFalse);
    expect(LoomaCatBlink.pendingTimers, 0);
    // Visible again: it comes back to life.
    await tester.pumpWidget(_card());
    await tester.pump();
    expect(_state(tester).moving, isTrue);
    expect(LoomaCatBlink.pendingTimers, 1);
    await _done(tester);
  });

  testWidgets('in the background: still; back in front: alive', (tester) async {
    await _pumpCard(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(_state(tester).moving, isFalse);
    expect(LoomaCatBlink.pendingTimers, 0);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(_state(tester).moving, isTrue);
    await _done(tester);
  });

  testWidgets('scrolled away or closed: every timer is cancelled', (
    tester,
  ) async {
    await _pumpCard(tester);
    expect(_state(tester).moving, isTrue);
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.pump();
    expect(LoomaCatBlink.pendingTimers, 0);
    expect(find.byType(PlayfulCat), findsNothing);
    // (The test framework also fails if any timer were still pending.)
  });

  testWidgets('only one cat moves at a time: the newest', (tester) async {
    tester.view.physicalSize = const Size(600, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              PlayfulCat(key: const ValueKey('first'), random: math.Random(1)),
              PlayfulCat(key: const ValueKey('second'), random: math.Random(2)),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    PlayfulCatState cat(String key) =>
        tester.state<PlayfulCatState>(find.byKey(ValueKey(key)));
    expect(cat('first').moving, isFalse);
    expect(cat('second').moving, isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}

extension<T> on T {
  R let<R>(R Function(T) f) => f(this);
}
