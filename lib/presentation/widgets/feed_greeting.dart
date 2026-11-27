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

  /// The card's least height (it is as tall as its text and buttons need:
  /// about 160 px on a phone, more with larger text, never cutting).
  static const double heroHeight = 140;

  /// Inside the card, text grows at most this much (even with 2x text).
  static const double maxTextScale = 1.4;

  /// The painted cat in the corner: this tall, and how much of its height
  /// the card's bottom edge crops.
  /// On a phone (card about 342 px wide) the cat is 125 px tall; on a
  /// narrow phone a little smaller, so the buttons keep their room.
  static const double catHeight = 125;
  static const double catCropped = 12;

  static double catHeightFor(double cardWidth) =>
      (cardWidth * 0.366).clamp(96.0, catHeight);

  /// Space around the card's text.
  static const double padding = 12;

  /// How wide a cat [height] tall shows inside the card (it sits 4 px past
  /// the edge).
  static double catVisibleWidth(double height) =>
      height * LoomaCatBlink.aspect - 4;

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
    final dark = Theme.of(context).brightness == Brightness.dark;
    // The buttons and caption end before the cat (which shows this wide,
    // plus a small gap).
    final catHeight = FeedGreeting.catHeightFor(cardWidth);
    final bottomWidth =
        cardWidth -
        FeedGreeting.padding -
        FeedGreeting.catVisibleWidth(catHeight) -
        8;
    return HeroCard(
      key: const ValueKey('greeting-card'),
      scene: dark ? HeroScene.forTimeDark(time) : HeroScene.forTime(time),
      darkDim: HeroVeil.greetingDarkDim,
      minHeight: FeedGreeting.heroHeight,
      veil: HeroVeil.greeting,
      padding: const EdgeInsets.all(FeedGreeting.padding),
      // The painted Looma cat (both eyes and the flower showing) peeks up
      // from the corner, a little cropped by the card's bottom edge, with
      // its yarn ball rolling 6 px above that edge. No circle behind it.
      corner: Positioned(
        right: -4,
        bottom: -FeedGreeting.catCropped,
        child: PlayfulCat(
          key: const ValueKey('greeting-cat'),
          catHeight: catHeight,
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
              // Beside the cat, so it ends before it.
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: bottomWidth),
                child: Text(
                  greetingLine(time),
                  key: const ValueKey('greeting-line'),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: palette.text,
                    height: 1.3,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              // The buttons, and "You are not alone here." beside them when
              // there is room; otherwise it (or a button) moves to the next
              // line (small phone, large text). Never under the cat.
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: bottomWidth),
                child: Wrap(
                  spacing: 4,
                  runSpacing: 0,
                  crossAxisAlignment: WrapCrossAlignment.center,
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
                    // Smaller and lighter than the buttons.
                    Padding(
                      padding: const EdgeInsets.only(left: 2),
                      child: Text(
                        greetingReassurance,
                        key: const ValueKey('greeting-caption'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w400,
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
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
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
