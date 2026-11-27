import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/greeting.dart';
import '../../core/theme/app_icons.dart';
import 'fade_slide_in.dart';
import 'card_picture.dart';
import 'living_cat.dart';
import 'hero_card.dart';
import 'looma_cat_blink.dart';
import 'playful_cat.dart';
import '../../core/utils/haptics.dart';

/// The top of Discuss: a painted card (by time of day, about 180 px) with
/// the greeting, a warm line for the time of day, two soft buttons ("Check
/// in" and "Breathe 1 min") and "You are not alone here.", and the painted
/// Looma cat peeking up from the bottom right corner, cropped by the card's
/// edge. Counts and the starter-posts note live in the empty state.
///
/// It follows the clock: at the start of every hour, and whenever Looma
/// comes back to the front, it looks at the time again (no restart needed).
class FeedGreeting extends StatefulWidget {
  const FeedGreeting({
    super.key,
    this.now,
    this.clock,
    this.name,
    this.onCheckIn,
    this.onBreathe,
  });

  /// For tests: a fixed time. Otherwise [clock], or the phone's local time.
  final DateTime? now;

  /// For tests: where "now" comes from.
  final DateTime Function()? clock;

  /// Her chosen name, or the first word of her Google name; shown only
  /// here, on her phone. Null: just "Good morning".
  final String? name;

  /// "Check in": the mood check-in. "Breathe 1 min": the Breathe screen.
  final VoidCallback? onCheckIn;
  final VoidCallback? onBreathe;

  /// The card's height with normal text on a phone (it grows with larger
  /// text, never cutting anything).
  static const double heroHeight = 176;

  /// Inside the card, text grows at most this much (even with 2x text).
  static const double maxTextScale = 1.4;

  /// The painted cat in the corner: this tall, and how much of its height
  /// the card's bottom edge crops.
  static const double catHeight = 104;
  static const double catCropped = 22;

  /// How wide the cat shows inside the card (it sits 4 px past the edge).
  static const double catVisibleWidth = catHeight * LoomaCatBlink.aspect - 4;

  /// The soft buttons: cream, a little see-through, in light and dark mode
  /// (their dark text passes AA on it).
  static const Color pillFill = Color(0xE6FEF7F2);
  static const Color pillText = Color(0xFF2A211E);

  @override
  State<FeedGreeting> createState() => _FeedGreetingState();
}

class _FeedGreetingState extends State<FeedGreeting>
    with WidgetsBindingObserver {
  Timer? _nextHour;

  DateTime _now() => widget.now ?? widget.clock?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _waitForNextHour();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _nextHour?.cancel();
    super.dispose();
  }

  /// Back in front (from another app, or the phone was locked): the time
  /// may have moved on.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      setState(() {});
      _waitForNextHour();
    }
  }

  /// Wakes up just after the next full hour and looks again.
  void _waitForNextHour() {
    _nextHour?.cancel();
    if (widget.now != null) return;
    final now = _now();
    final next = DateTime(now.year, now.month, now.day, now.hour + 1);
    _nextHour = Timer(next.difference(now) + const Duration(seconds: 1), () {
      if (!mounted) return;
      setState(() {});
      _waitForNextHour();
    });
  }

  @override
  Widget build(BuildContext context) {
    final time = _now();
    final name = widget.name;

    return Padding(
      // 8 px under the header row.
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenHorizontal,
        AppSpacing.sm,
        AppSpacing.screenHorizontal,
        0,
      ),
      child: LayoutBuilder(
        builder: (context, card) => _card(context, time, name, card.maxWidth),
      ),
    );
  }

  Widget _card(
    BuildContext context,
    DateTime time,
    String? name,
    double cardWidth,
  ) {
    final theme = Theme.of(context);
    final palette = context.palette;
    // The buttons and caption end before the cat (which shows this wide,
    // plus a small gap).
    final bottomWidth =
        cardWidth - AppSpacing.md - FeedGreeting.catVisibleWidth - 8;
    return HeroCard(
      key: const ValueKey('greeting-card'),
      scene: HeroScene.forTime(time),
      minHeight: FeedGreeting.heroHeight,
      veil: HeroVeil.greeting,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
      ),
      // The painted Looma cat peeks up from the corner, cropped by the
      // card's bottom edge. No circle behind it. Blinks now and then;
      // still with Reduce motion.
      // The cat (with its yarn ball) in the corner, cropped by the card's
      // bottom edge; the ball rolls 6 px above that edge.
      corner: const Positioned(
        right: -4,
        bottom: -FeedGreeting.catCropped,
        child: PlayfulCat(
          key: ValueKey('greeting-cat'),
          catHeight: FeedGreeting.catHeight,
          floorFromBottom: FeedGreeting.catCropped + 6,
        ),
      ),
      children: [
        MediaQuery.withClampedTextScaling(
          maxScaleFactor: FeedGreeting.maxTextScale,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Handwritten (Caveat). One line; a long name ends with
              // "...". The heart is part of the line.
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      greetingFor(time, name: name),
                      key: const ValueKey('greeting'),
                      maxLines: 2, // two only with large text and a long name
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.script(28, palette.text),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(AppIcons.heart, size: 18, color: palette.text),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                greetingLine(time),
                key: const ValueKey('greeting-line'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: palette.text,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              // Side by side, or one under the other when there is no
              // room (small phone, large text); never under the cat.
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: bottomWidth),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: AppSpacing.xs,
                      children: [
                        _SoftPill(
                          key: const ValueKey('greeting-check-in'),
                          icon: AppIcons.mood,
                          label: 'Check in',
                          onTap: widget.onCheckIn,
                        ),
                        _SoftPill(
                          key: const ValueKey('greeting-breathe'),
                          icon: AppIcons.breathe,
                          label: 'Breathe 1 min',
                          onTap: widget.onBreathe,
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    // It ends before the yarn ball's path too.
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: bottomWidth - PlayfulCat.ballRoom,
                      ),
                      child: Text(
                        greetingReassurance,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 13,
                          color: palette.text,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// A soft cream pill with a small icon, at least 44 px to tap (the pill
/// itself is 36 px high).
class _SoftPill extends StatelessWidget {
  const _SoftPill({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap:
            onTap == null
                ? null
                : () {
                  AppHaptics.light();
                  onTap!();
                },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
          child: Center(
            widthFactor: 1,
            child: Container(
              constraints: const BoxConstraints(minHeight: 36),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: FeedGreeting.pillFill,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 16, color: FeedGreeting.pillText),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontFamily: AppTypography.bodyFont,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: FeedGreeting.pillText,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A small Looma cat on a cream circle (dark lines on cream pass AA in
/// light and dark mode). Decorative: screen readers skip it. It fades up
/// once when it appears, then gently lives (blinks, bobs 2 px, sleepy at
/// night, waves when she posts); with Reduce motion it is simply there.
class PeekingCat extends StatelessWidget {
  const PeekingCat({super.key, this.night = false});

  /// Late at night the cat is sleepy.
  final bool night;

  static const double size = 60;

  /// The circle behind the drawing, the same in light and dark mode.
  static const Color halo = Color(0xFFFEF7F2);

  /// Late at night: the painted cat asleep on its cushion, this wide.
  static const double sleepWidth = 92;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    if (night) {
      return ExcludeSemantics(
        child: FadeSlideIn(
          distance: 6,
          child: SizedBox(
            key: const ValueKey('sleeping-cat'),
            width: sleepWidth,
            height: sleepWidth / CardPictures.catSleepAspect,
            child: Image.asset(
              CardPictures.catSleep,
              fit: BoxFit.contain,
              excludeFromSemantics: true,
              errorBuilder:
                  (_, _, _) =>
                      LivingCat(size: size - 12, night: true, listen: false),
            ),
          ),
        ),
      );
    }
    return ExcludeSemantics(
      child: FadeSlideIn(
        distance: 6,
        child: Container(
          key: const ValueKey('peeking-cat'),
          width: size,
          height: size,
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: halo,
            shape: BoxShape.circle,
            border: Border.all(color: palette.border),
          ),
          // Blinks, bobs, waves when she posts (see LivingCat).
          child: LivingCat(size: size - 12, night: night),
        ),
      ),
    );
  }
}
