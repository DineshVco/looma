import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_motion.dart';
import 'looma_cat_blink.dart';
import 'looma_loader.dart';

/// The painted Looma cat on the Discuss greeting card, gently alive:
///  * it blinks now and then (LoomaCatBlink: every 3 to 5 s, about 180 ms);
///  * it breathes: a very slow 3 px rise and fall (a 4 s loop, ease in-out);
///  * every 8 to 10 s (random) the small yarn ball beside it rolls about
///    24 px to the left and back in 2.5 s, turning as it rolls, its thin
///    pink thread following and a soft shadow under it, while the cat tilts
///    its head up to 6 degrees towards it. Then all rests until next time.
///
/// It is a still picture (open eyes, ball at rest, no timers) with Reduce
/// motion, while it is not visible (another page on top, another tab),
/// while the app is in the background, and when a newer cat is on screen:
/// only one cat moves at a time.
///
/// The ball rests in front of the cat, by its chest, and rolls to the left
/// and back within the cat's own width (so it never reaches anything beside
/// the cat), on a "floor" [floorFromBottom] px above this box's bottom edge
/// (the greeting card crops the bottom of the cat).
class PlayfulCat extends StatefulWidget {
  const PlayfulCat({
    super.key,
    this.catHeight = 104,
    this.floorFromBottom = 28,
    this.random,
  });

  final double catHeight;

  /// Where the ball rolls, measured up from this box's bottom edge.
  final double floorFromBottom;

  /// For tests: a seeded random for when the ball rolls.
  final math.Random? random;

  static const double ballSize = 18;

  /// How far the ball rolls to the left (and back).
  static const double roll = 24;

  /// For tests about other things (the feed's scrolling): the cat holds
  /// still, so "wait until nothing moves" can finish.
  @visibleForTesting
  static bool debugHoldStill = false;

  static const Duration breath = Duration(seconds: 4);
  static const double breathRise = 3;

  static const Duration play = Duration(milliseconds: 2500);
  static const Duration minRest = Duration(seconds: 8);
  static const Duration maxRest = Duration(seconds: 10);

  /// The most the head tilts towards the ball (6 degrees).
  static const double maxTilt = 6 * math.pi / 180;

  /// The box's width for a cat [catHeight] tall: just the cat (the ball
  /// plays in front of it).
  static double widthFor(double catHeight) => catHeight * LoomaCatBlink.aspect;

  /// Where the ball is during a roll, 0 (at rest) to 1 (furthest left), at
  /// [t] (0-1 of the roll): out and back, easing at both ends.
  static double ballAt(double t) => LoomaLoader.ballAt(t);

  /// The head's tilt (radians, negative: towards the ball on the left).
  static double tiltAt(double t) => -maxTilt * math.sin(math.pi * ballAt(t));

  @override
  State<PlayfulCat> createState() => PlayfulCatState();
}

@visibleForTesting
class PlayfulCatState extends State<PlayfulCat>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _breath = AnimationController(
    vsync: this,
    duration: PlayfulCat.breath,
  );
  late final AnimationController _play = AnimationController(
    vsync: this,
    duration: PlayfulCat.play,
  );
  late final math.Random _random = widget.random ?? math.Random();
  final GlobalKey _cat = GlobalKey(debugLabel: 'playful-cat');

  Timer? _nextPlay;
  bool _visible = true;
  bool _still = false;
  bool _foreground = true;

  /// For tests: a roll is waiting to start.
  @visibleForTesting
  bool get playScheduled => _nextPlay?.isActive ?? false;

  /// For tests: anything moving or waiting to move.
  @visibleForTesting
  bool get moving => playScheduled || _breath.isAnimating || _play.isAnimating;

  bool get _shouldMove =>
      !PlayfulCat.debugHoldStill &&
      _visible &&
      !_still &&
      _foreground &&
      // Only the newest cat on screen moves (before its first frame, this
      // one is about to be the newest).
      (_cat.currentState == null || LoomaCatBlink.isNewest(_cat));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    LoomaCatBlink.onScreenChanges.addListener(_update);
    final state = WidgetsBinding.instance.lifecycleState;
    _foreground = state == null || state == AppLifecycleState.resumed;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _visible = TickerMode.of(context);
    _still = AppMotion.reduced(context);
    _update();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    _update();
  }

  /// Starts or stops everything to match the current state.
  void _update() {
    if (!mounted) return;
    if (_shouldMove) {
      if (!_breath.isAnimating) _breath.repeat(reverse: true);
      if (!playScheduled && !_play.isAnimating) _schedulePlay();
    } else {
      _nextPlay?.cancel();
      _nextPlay = null;
      _breath
        ..stop()
        ..value = 0;
      _play
        ..stop()
        ..value = 0;
    }
  }

  void _schedulePlay() {
    final min = PlayfulCat.minRest.inMilliseconds;
    final spread = PlayfulCat.maxRest.inMilliseconds - min;
    _nextPlay = Timer(
      Duration(milliseconds: min + _random.nextInt(spread + 1)),
      () {
        _nextPlay = null;
        if (!mounted || !_shouldMove) return;
        _play.forward(from: 0).whenCompleteOrCancel(() {
          if (!mounted) return;
          _play.value = 0;
          _update();
        });
      },
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    LoomaCatBlink.onScreenChanges.removeListener(_update);
    _nextPlay?.cancel();
    _nextPlay = null;
    _breath.dispose();
    _play.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final thread = dark ? LoomaLoader.darkThread : LoomaLoader.lightThread;
    final shadow = Colors.black.withValues(alpha: dark ? 0.35 : 0.08);
    final catHeight = widget.catHeight;
    final catWidth = catHeight * LoomaCatBlink.aspect;
    final width = PlayfulCat.widthFor(catHeight);
    const ball = PlayfulCat.ballSize;
    final floor = catHeight - widget.floorFromBottom;
    // The ball rests in front of the cat's chest; even at the far end of
    // its roll it stays within the cat's width.
    final rest = math.max(PlayfulCat.roll + 2, catWidth * 0.46 - ball / 2);

    // Its own layer: the breathing redraws only this small corner, not the
    // card or the feed.
    return RepaintBoundary(
      child: ExcludeSemantics(
        child: SizedBox(
          width: width,
          height: catHeight,
          child: AnimatedBuilder(
            animation: Listenable.merge([_breath, _play]),
            builder: (context, _) {
              final t = _play.value;
              final rolling = _play.isAnimating;
              final x =
                  rest - (rolling ? PlayfulCat.ballAt(t) : 0) * PlayfulCat.roll;
              // Rolling to the left turns it the other way (distance / radius).
              final turn = (x - rest) / (ball / 2);
              final tilt = rolling ? PlayfulCat.tiltAt(t) : 0.0;
              final rise =
                  -PlayfulCat.breathRise *
                  Curves.easeInOut.transform(_breath.value);
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  // The thread from the cat's paw to the ball, behind both.
                  Positioned.fill(
                    child: CustomPaint(
                      key: const ValueKey('yarn-thread'),
                      painter: _ThreadPainter(
                        // From the ball to the cat's paw, off right.
                        from: Offset(width - 4, floor - 2),
                        to: Offset(x + ball * 0.8, floor - ball * 0.3),
                        floor: floor,
                        color: thread,
                      ),
                    ),
                  ),
                  // A soft shadow under the ball.
                  Positioned(
                    left: x + 2,
                    top: floor - 2,
                    child: Container(
                      width: ball - 4,
                      height: 4,
                      decoration: BoxDecoration(
                        color: shadow,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  // The cat: breathing, and tilting towards the ball.
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Transform.translate(
                      offset: Offset(0, rise),
                      child: Transform.rotate(
                        key: const ValueKey('playful-cat-tilt'),
                        angle: tilt,
                        alignment: Alignment.bottomCenter,
                        child: LoomaCatBlink(key: _cat, height: catHeight),
                      ),
                    ),
                  ),
                  Positioned(
                    left: x,
                    top: floor - ball,
                    child: Transform.rotate(
                      key: const ValueKey('greeting-yarn'),
                      angle: turn,
                      child: Image.asset(
                        LoomaLoader.ballAsset,
                        width: ball,
                        height: ball,
                        cacheWidth:
                            (ball * MediaQuery.devicePixelRatioOf(context))
                                .round(),
                        excludeFromSemantics: true,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// A thin, soft thread from the cat to the ball, sagging onto the floor.
class _ThreadPainter extends CustomPainter {
  const _ThreadPainter({
    required this.from,
    required this.to,
    required this.floor,
    required this.color,
  });

  final Offset from;
  final Offset to;
  final double floor;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final mid = Offset((from.dx + to.dx) / 2, floor + 1);
    final path =
        Path()
          ..moveTo(from.dx, from.dy)
          ..quadraticBezierTo(mid.dx, mid.dy, to.dx, to.dy);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_ThreadPainter old) =>
      old.from != from || old.to != to || old.color != color;
}
