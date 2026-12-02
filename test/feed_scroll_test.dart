import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:women_community_support/core/security/secure_store.dart';
import 'package:women_community_support/core/theme/app_theme.dart';
import 'package:women_community_support/data/encrypted_box.dart';
import 'package:women_community_support/data/mood.dart';
import 'package:women_community_support/presentation/screens/care/breathe_screen.dart';
import 'package:women_community_support/presentation/screens/care/mood_screen.dart';
import 'package:women_community_support/presentation/widgets/playful_cat.dart';
import 'package:women_community_support/presentation/widgets/quick_exit_button.dart';
import 'package:women_community_support/core/utils/greeting.dart';
import 'package:women_community_support/data/models/community.dart';
import 'package:women_community_support/data/models/post.dart';
import 'package:women_community_support/data/repositories/post_repository.dart';
import 'package:women_community_support/presentation/screens/home_screen.dart';
import 'package:women_community_support/presentation/widgets/fade_slide_in.dart';

import 'support/real_fonts.dart';
import 'package:women_community_support/presentation/widgets/looma_header.dart';
import 'package:women_community_support/presentation/widgets/hero_card.dart';
import 'package:women_community_support/presentation/widgets/looma_card.dart';
import 'package:women_community_support/presentation/widgets/post_card.dart';

// The bug: "after scrolling up and down a few times, the feed gets stuck".
// Cause: the long-press menu on each post (CupertinoContextMenu) floated a
// copy of the post over the app while a finger rested on it. A quick fling
// threw the post out of the list before the copy shrank back, and Flutter
// never removed the copy: an invisible pane that swallowed every touch on
// that spot. These tests drive the real Discuss screen the same way.

class _NoDb implements FirebaseFirestore {
  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError('$i');
}

class _NoAuth implements FirebaseAuth {
  @override
  dynamic noSuchMethod(Invocation i) => throw UnimplementedError('$i');
}

/// Live in-memory streams instead of Firestore.
class _FakeRepo extends PostRepository {
  _FakeRepo() : super(firestore: _NoDb(), auth: _NoAuth());

  final _updates = StreamController<List<Post>>.broadcast();
  List<Post> posts = _posts();

  @override
  String? get myUid => 'me';

  @override
  Stream<String?> watchGreetingName() => Stream.value('Bee');

  /// Every limit the screen asked for.
  final limits = <int>[];

  /// Give only [limit] posts, like Firestore (the scroll tests want all).
  bool honourLimit = false;

  @override
  Stream<List<Post>> watchFeed({int limit = PostRepository.feedPage}) async* {
    limits.add(limit);
    yield honourLimit ? posts.take(limit).toList() : posts;
    yield* _updates.stream;
  }

  @override
  Stream<SmallWinsThread?> watchSmallWins() => Stream.value(null);

  @override
  Stream<ThemedWeek?> watchThemedWeek() => Stream.value(null);

  @override
  Stream<bool> watchVoted(String postId) => Stream.value(false);

  void push(List<Post> next) => _updates.add(posts = next);
}

/// Plain posts, polls and Looma Team posts mixed, like the real feed.
List<Post> _posts({int votes = 0}) => [
  for (var i = 0; i < 40; i++)
    Post(
      id: 'p$i',
      alias: i % 5 == 0 ? 'Looma Team' : 'Quiet Fox',
      categoryId: 'health_wellness',
      title: 'Post number $i',
      content: i % 3 == 0 ? '' : 'Some words about this post. ' * 4,
      timestamp: DateTime(2026, 11, 19).subtract(Duration(hours: i)),
      type: i % 3 == 0 ? 'poll' : null,
      options: i % 3 == 0 ? const ['Yes', 'No', 'Sometimes'] : const [],
      voteCounts: i % 3 == 0 ? [votes, 1, 2] : const [],
    ),
];

Future<_FakeRepo> _pumpHome(
  WidgetTester tester, {
  List<Post>? posts,
  bool sixInchPhone = false,
  bool reduceMotion = false,
  bool honourLimit = false,
}) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  if (sixInchPhone) {
    // A 6-inch phone: 390 x 844 points, 47 pt status bar, 34 pt home bar.
    tester.view.padding = const FakeViewPadding(top: 141, bottom: 102);
  }
  addTearDown(tester.view.reset);
  final repo = _FakeRepo()..honourLimit = honourLimit;
  if (posts != null) repo.posts = posts;
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<PostRepository>.value(value: repo),
        Provider<MoodStore>.value(value: MoodStore(MemorySecureStore())),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        builder:
            (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(disableAnimations: reduceMotion),
              child: child!,
            ),
        home: const HomeScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

Finder get _feed => find.byType(Scrollable).first;

double _offset(WidgetTester tester) =>
    tester.state<ScrollableState>(_feed).position.pixels;

void main() {
  setUpAll(loadRealFonts);
  // The greeting card's cat breathes in a loop; these tests wait until
  // nothing moves, so it holds still here (playful_cat_test covers it).
  setUp(() => PlayfulCat.debugHoldStill = true);
  tearDown(() => PlayfulCat.debugHoldStill = false);

  for (final restMs in [150, 300, 450]) {
    testWidgets('finger rests ${restMs}ms on a post, then flings: the feed '
        'still scrolls from that spot', (tester) async {
      await _pumpHome(tester);
      await tester.drag(_feed, const Offset(0, -600));
      await tester.pumpAndSettle();

      const spot = Offset(195, 500);
      for (var round = 0; round < 3; round++) {
        // Rest on a post (frame by frame, like a phone), then fling it away.
        final finger = await tester.startGesture(spot);
        for (var t = 0; t < restMs; t += 16) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        for (var i = 0; i < 12; i++) {
          await finger.moveBy(Offset(0, round.isEven ? -120 : 120));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await finger.up();
        await tester.pumpAndSettle();
      }

      // Nothing floats over the app, and a drag from the same spot scrolls.
      expect(find.byType(CupertinoActionSheet), findsNothing);
      final before = _offset(tester);
      await tester.dragFrom(spot, const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(_offset(tester), greaterThan(before));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('many flings up and down while the feed updates live', (
    tester,
  ) async {
    final repo = await _pumpHome(tester);
    for (var round = 0; round < 6; round++) {
      await tester.fling(_feed, const Offset(0, -900), 3000);
      repo.push(_posts(votes: round)); // someone votes somewhere
      await tester.pumpAndSettle();
      await tester.fling(_feed, const Offset(0, 900), 3000);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    final before = _offset(tester);
    await tester.drag(_feed, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(_offset(tester), greaterThan(before));
  });

  testWidgets('press and hold a post still offers Save, Share and Report', (
    tester,
  ) async {
    await _pumpHome(tester);
    await tester.longPress(find.text('Post number 0'));
    await tester.pumpAndSettle();
    expect(find.text('Save'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);
    final report = tester.widget<CupertinoActionSheetAction>(
      find.widgetWithText(CupertinoActionSheetAction, 'Report'),
    );
    expect(report.isDestructiveAction, isTrue);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Save'), findsNothing);
  });

  testWidgets('at the end of the feed, "Write a post" covers no card', (
    tester,
  ) async {
    await _pumpHome(tester);
    // Scroll all the way down.
    for (var i = 0; i < 20; i++) {
      await tester.fling(_feed, const Offset(0, -2000), 5000);
      await tester.pumpAndSettle();
    }
    final pill = tester.getRect(find.byType(WritePill));
    final cards = find.byType(LoomaCard);
    final lastBottom = cards
        .evaluate()
        .map((e) => tester.getRect(find.byWidget(e.widget)).bottom)
        .reduce((a, b) => a > b ? a : b);
    expect(lastBottom, lessThanOrEqualTo(pill.top));
  });

  group('design pass 3: a shorter top', () {
    /// Ordinary posts (no polls), as most of the feed is.
    List<Post> plain() => [
      for (var i = 0; i < 10; i++)
        Post(
          id: 'q$i',
          alias: 'Quiet Fox',
          categoryId: 'education',
          title: 'Scholarship tips for first-year students?',
          content: 'Any advice for the first application? ' * 3,
          timestamp: DateTime(2026, 11, 23).subtract(Duration(hours: i)),
          meTooCount: 2,
          commentCount: 1,
        ),
    ];

    testWidgets('at least 1.5 posts show on a 6-inch phone', (tester) async {
      await _pumpHome(tester, posts: plain(), sixInchPhone: true);
      // What she sees: above the tab bar (56 pt) and the home bar.
      const visibleBottom = 844.0 - 34 - 56;
      final cards = [
        for (final e in find.byType(PostCard).evaluate())
          tester.getRect(find.byWidget(e.widget)),
      ]..sort((a, b) => a.top.compareTo(b.top));
      final first = cards[0];
      final second = cards[1];
      expect(first.bottom, lessThanOrEqualTo(visibleBottom));
      final shown = (visibleBottom - second.top) / second.height;
      expect(shown, greaterThanOrEqualTo(0.5));
    });

    testWidgets('only the empty feed shows the cat and its warm line', (
      tester,
    ) async {
      // Reduce motion: the empty-state cat would otherwise keep living.
      await _pumpHome(tester, posts: const [], reduceMotion: true);
      expect(
        find.text('Nothing here yet. Be the first to say hello.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('empty-cat')), findsOneWidget);
      expect(find.text('Write a post'), findsWidgets);
    });

    testWidgets('hero and question scroll away; search and filters stay', (
      tester,
    ) async {
      await _pumpHome(tester, sixInchPhone: true);
      await tester.drag(_feed, const Offset(0, -900));
      await tester.pumpAndSettle();
      final filters = tester.getRect(
        find.byKey(const ValueKey('discuss-filters')),
      );
      // Pinned right under the collapsed header (status bar + its 48 px
      // row), still on screen.
      expect(filters.top, closeTo(47 + LoomaHeader.minRow, 1));
      expect(find.text('Search discussions'), findsOneWidget);
      expect(find.text('All'), findsOneWidget);
      // The hero and the question card have scrolled away.
      expect(find.byType(HeroCard).hitTestable(), findsNothing);
      expect(find.text('Question of the day').hitTestable(), findsNothing);
    });
  });

  testWidgets('cards fade up with a short stagger; Reduce motion: none', (
    tester,
  ) async {
    Future<List<double>> opacities(bool reduce) async {
      // A tall screen, so several cards are on it at once.
      tester.view.physicalSize = const Size(1170, 6000);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        Provider<PostRepository>.value(
          value: _FakeRepo(),
          child: MaterialApp(
            theme: AppTheme.light,
            builder:
                (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(disableAnimations: reduce),
                  child: child!,
                ),
            home: const HomeScreen(),
          ),
        ),
      );
      // Wait for the first frame with posts, then 60 ms into the entrance.
      for (var i = 0; i < 20 && find.byType(PostCard).evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      for (var t = 0; t < 60; t += 15) {
        await tester.pump(const Duration(milliseconds: 15));
      }
      return tester
          .widgetList<FadeTransition>(
            // Each card's own entrance (FadeSlideIn wraps one card).
            find.descendant(
              of: find.byType(FadeSlideIn),
              matching: find.byType(FadeTransition),
            ),
          )
          .map((f) => f.opacity.value)
          .toList();
    }

    final moving = await opacities(false);
    // Mid-entrance: the first card is further along than a later one.
    expect(moving.first, greaterThan(moving.last));
    expect(moving.last, lessThan(1));

    await tester.pumpWidget(const SizedBox());
    final still = await opacities(true);
    expect(still, everyElement(1.0));
  });

  group('"Write a post": always there at rest, hidden only while scrolling '
      'down', () {
    bool pillVisible(WidgetTester tester) =>
        !tester
            .widget<IgnorePointer>(
              find.byKey(const ValueKey('write-pill-gate')),
            )
            .ignoring;

    /// Drags the feed by [dy] per step (negative: scrolls down), [steps]
    /// times, one frame each. Returns the finger, still down.
    Future<TestGesture> drag(
      WidgetTester tester,
      double dy, {
      int steps = 10,
      Offset from = const Offset(200, 500),
    }) async {
      final finger = await tester.startGesture(from);
      for (var i = 0; i < steps; i++) {
        await finger.moveBy(Offset(0, dy));
        await tester.pump(const Duration(milliseconds: 16));
      }
      return finger;
    }

    testWidgets('visible at rest, at the top', (tester) async {
      await _pumpHome(tester, sixInchPhone: true);
      expect(pillVisible(tester), isTrue);
      expect(find.text('Write a post'), findsOneWidget);
    });

    testWidgets('hidden while scrolling down; back once she stops', (
      tester,
    ) async {
      await _pumpHome(tester, sixInchPhone: true);
      final finger = await drag(tester, -40);
      expect(pillVisible(tester), isFalse);

      // The finger rests (no movement): back after about 300 ms.
      await tester.pump(const Duration(milliseconds: 200));
      expect(pillVisible(tester), isFalse);
      await tester.pump(const Duration(milliseconds: 150));
      expect(pillVisible(tester), isTrue);

      // Down again, then let go with momentum: back after it settles.
      await finger.moveBy(const Offset(0, -40));
      await tester.pump(const Duration(milliseconds: 16));
      await finger.moveBy(const Offset(0, -40));
      await tester.pump(const Duration(milliseconds: 16));
      expect(pillVisible(tester), isFalse);
      await finger.up();
      await tester.pumpAndSettle();
      await tester.pump(HomeScreen.pillReturnDelay);
      expect(pillVisible(tester), isTrue);
    });

    testWidgets('a fling down: hidden while it glides, back at rest', (
      tester,
    ) async {
      await _pumpHome(tester, sixInchPhone: true);
      await tester.fling(_feed, const Offset(0, -600), 2000);
      await tester.pump(const Duration(milliseconds: 50));
      expect(pillVisible(tester), isFalse);
      await tester.pumpAndSettle();
      await tester.pump(HomeScreen.pillReturnDelay);
      expect(pillVisible(tester), isTrue);
    });

    testWidgets('back at once when she scrolls up', (tester) async {
      await _pumpHome(tester, sixInchPhone: true);
      final down = await drag(tester, -40, steps: 15);
      await down.up();
      await tester.pumpAndSettle();
      // Down again so it is hidden, then straight up without stopping.
      final finger = await drag(tester, -30, steps: 5);
      expect(pillVisible(tester), isFalse);
      await finger.moveBy(const Offset(0, 20));
      await tester.pump(const Duration(milliseconds: 16));
      await finger.moveBy(const Offset(0, 20));
      await tester.pump(const Duration(milliseconds: 16));
      expect(pillVisible(tester), isTrue);
      await finger.up();
      await tester.pumpAndSettle();
    });

    testWidgets('a short list: never hidden', (tester) async {
      await _pumpHome(
        tester,
        sixInchPhone: true,
        posts: _posts().sublist(0, 1),
      );
      final finger = await drag(tester, -40);
      expect(pillVisible(tester), isTrue);
      await finger.up();
      await tester.pumpAndSettle();
      expect(pillVisible(tester), isTrue);
    });

    testWidgets('pull to refresh at the top: still visible', (tester) async {
      await _pumpHome(tester, sixInchPhone: true);
      final finger = await drag(tester, 30, steps: 6);
      expect(pillVisible(tester), isTrue);
      await finger.up();
      await tester.pumpAndSettle();
      expect(pillVisible(tester), isTrue);
    });

    testWidgets('the bounce at the end does not hide it', (tester) async {
      await _pumpHome(tester, sixInchPhone: true);
      for (var i = 0; i < 20; i++) {
        await tester.fling(_feed, const Offset(0, -2000), 5000);
        await tester.pumpAndSettle();
      }
      await tester.pump(HomeScreen.pillReturnDelay);
      expect(pillVisible(tester), isTrue);
      // Pull past the end and let it spring back.
      final finger = await drag(tester, -20, steps: 6);
      await finger.up();
      await tester.pumpAndSettle();
      await tester.pump(HomeScreen.pillReturnDelay);
      expect(pillVisible(tester), isTrue);
    });

    testWidgets('Reduce motion: it just shows or hides', (tester) async {
      await _pumpHome(tester, sixInchPhone: true, reduceMotion: true);
      final finger = await tester.startGesture(const Offset(100, 600));
      await finger.moveBy(const Offset(0, -60));
      await tester.pump();
      await finger.moveBy(const Offset(0, -60));
      await tester.pump();
      // Hidden at once: no fade still running.
      expect(pillVisible(tester), isFalse);
      final opacity = tester.widget<AnimatedOpacity>(
        find.ancestor(
          of: find.byType(WritePill),
          matching: find.byType(AnimatedOpacity),
        ),
      );
      expect(opacity.opacity, 0);
      // Scrolling up: back at once, fully shown in one frame.
      await finger.moveBy(const Offset(0, 40));
      await tester.pump();
      await finger.up();
      await tester.pump();
      if (pillVisible(tester)) {
        final shown = tester.widget<AnimatedOpacity>(
          find.ancestor(
            of: find.byType(WritePill),
            matching: find.byType(AnimatedOpacity),
          ),
        );
        expect(shown.opacity, 1);
        final scale = tester.widget<AnimatedScale>(
          find
              .ancestor(
                of: find.byType(WritePill),
                matching: find.byType(AnimatedScale),
              )
              .first,
        );
        expect(scale.duration, Duration.zero); // no animation
      }
    });
  });

  testWidgets('Discuss greets her by her first name', (tester) async {
    await _pumpHome(tester);
    expect(find.text(greetingFor(DateTime.now(), name: 'Bee')), findsOneWidget);
  });

  group('the greeting card on Discuss', () {
    testWidgets('about 180 px; Quick exit is not covered', (tester) async {
      await _pumpHome(tester, sixInchPhone: true);
      final card = tester.getRect(find.byKey(const ValueKey('greeting-card')));
      expect(card.height, lessThanOrEqualTo(190));
      expect(card.height, greaterThanOrEqualTo(150));
      final exit = tester.getRect(find.byType(QuickExitButton));
      expect(exit.overlaps(card), isFalse);
      expect(find.byType(QuickExitButton).hitTestable(), findsOneWidget);
    });

    testWidgets('"Check in" opens the mood check-in', (tester) async {
      await _pumpHome(tester, sixInchPhone: true);
      await tester.tap(find.byKey(const ValueKey('greeting-check-in')));
      await tester.pumpAndSettle();
      expect(find.byType(MoodScreen), findsOneWidget);
    });

    testWidgets('"Breathe 1 min" opens Breathe', (tester) async {
      await _pumpHome(tester, sixInchPhone: true);
      await tester.tap(find.byKey(const ValueKey('greeting-breathe')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(BreatheScreen), findsOneWidget);
    });

    testWidgets(
      'on a laptop browser, "Check in" explains it is in the phone app',
      (tester) async {
        EncryptedBox.debugPretendWeb = true;
        addTearDown(() => EncryptedBox.debugPretendWeb = null);
        await _pumpHome(tester);
        // A laptop window.
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1;
        tester.view.resetPadding();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.byKey(const ValueKey('greeting-check-in')));
        await tester.pump(const Duration(milliseconds: 600));
        expect(find.byType(MoodScreen), findsNothing);
        expect(find.text(EncryptedBox.webNote), findsOneWidget);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );
  });

  group('Load more', () {
    testWidgets('20 posts first, then 20 more with "Load more"', (
      tester,
    ) async {
      final repo = await _pumpHome(tester, honourLimit: true);
      expect(repo.limits.first, 20);

      // At the end of the first 20: post 19, then "Load more".
      final more = find.byKey(const ValueKey('load-more'));
      await tester.scrollUntilVisible(more, 600, scrollable: _feed);
      await tester.pumpAndSettle();
      expect(find.text('Post number 19', skipOffstage: false), findsOneWidget);
      expect(find.text('Post number 20', skipOffstage: false), findsNothing);

      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(repo.limits.last, 40);
      await tester.scrollUntilVisible(
        find.text('Post number 20'),
        300,
        scrollable: _feed,
      );
      expect(find.text('Post number 20'), findsOneWidget);
    });

    testWidgets('no "Load more" when fewer than 20 came back', (tester) async {
      await _pumpHome(
        tester,
        honourLimit: true,
        posts: _posts().take(7).toList(),
      );
      expect(
        find.byKey(const ValueKey('load-more'), skipOffstage: false),
        findsNothing,
      );
    });
  });
}
