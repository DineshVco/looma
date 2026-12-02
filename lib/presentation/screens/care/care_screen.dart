import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/ai_text.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../data/encrypted_box.dart';
import '../../../data/content_library.dart';
import '../../../data/help_lines.dart';
import '../../../data/models/category.dart';
import '../../../data/today_for_you.dart';
import '../../providers/app_settings.dart';
import '../../widgets/ai_tag.dart';
import '../../widgets/check_in_row.dart';
import '../../widgets/content_width.dart';
import '../../widgets/today_for_you_card.dart';
import '../../widgets/fade_slide_in.dart';
import '../../widgets/hero_card.dart';
import '../../widgets/ios.dart';
import '../../widgets/quick_exit_button.dart';
import '../create_post_screen.dart';
import '../help_screen.dart';
import '../me/safety_plan_screen.dart';
import 'breathe_screen.dart';
import 'directory_screen.dart';
import '../../widgets/private_tool_gate.dart';
import 'ground_screen.dart';
import 'guides_screen.dart';
import 'journal_screen.dart';
import 'looma_guide_screen.dart';
import 'mood_screen.dart';
import '../../../core/theme/app_icons.dart';

/// Opens the journal. With App lock on, she confirms her PIN first (on a
/// phone's browser a PIN is required; on a laptop, a note instead).
Future<void> openJournal(BuildContext context) async {
  final ok = await PrivateToolGate.open(context, confirmPin: true);
  if (!ok || !context.mounted) return;
  await Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const JournalScreen()));
}

/// The Care tab: calm tools that work offline, the help lines, the guides
/// library and the directory. "Get help" now lives here.
class CareScreen extends StatefulWidget {
  const CareScreen({super.key});

  /// How much bigger the flower vase is drawn on the hero.
  static const double vaseScale = 1.4;

  /// The hero's link: it scrolls down to the Tools list.
  static const String heroAction = 'See all tools';

  static const String heroTitle = 'A calm corner for you';

  static const String intro =
      'Small tools for hard moments. What you write here stays on your phone.';

  /// Opens compose in the "Ask Looma Team" category.
  @override
  State<CareScreen> createState() => _CareScreenState();
}

class _CareScreenState extends State<CareScreen> {
  /// Marks the Tools list, for "See all tools".
  final GlobalKey _toolsKey = GlobalKey(debugLabel: 'care-tools');

  /// Scrolls the Tools list into view (a jump with Reduce motion).
  Future<void> _showTools() async {
    final target = _toolsKey.currentContext;
    if (target == null) return;
    await Scrollable.ensureVisible(
      target,
      duration: AppMotion.of(context, AppMotion.slow),
      curve: AppMotion.enter,
      // Just under the header row, not hidden behind it.
      alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
      alignment: 0.12,
    );
  }

  Future<void> _askLooma(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final alias = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder:
            (_) => const CreatePostScreen(
              initialCategoryId: AppCategories.askLoomaId,
            ),
      ),
    );
    if (alias == null) return;
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          'Your question is in Discuss. The team will answer as Looma Team.',
        ),
      ),
    );
  }

  /// Opens what "Today for you" suggests. A guide that is not ready yet
  /// (or the journal on the web) falls back to Breathe.
  Future<void> _openToday(
    BuildContext context,
    TodaySuggestion suggestion,
  ) async {
    switch (suggestion.kind) {
      case TodayTargetKind.ground:
        _push(context, const GroundScreen());
      case TodayTargetKind.journal when EncryptedBox.availableIn(context):
        await openJournal(context);
      case TodayTargetKind.guide:
        final ready = ContentScope.maybeOf(context);
        final library = ready ?? await ContentLibrary.load();
        if (!context.mounted) return;
        final guide =
            library
                .visibleGuides()
                .where((g) => g.id == suggestion.guideId)
                .firstOrNull;
        if (guide == null) {
          _push(context, const BreatheScreen());
        } else {
          _push(
            context,
            GuideDetailScreen(
              guide: guide,
              bookmarks: context.read<GuideBookmarks>(),
            ),
          );
        }
      default:
        _push(context, const BreatheScreen());
    }
  }

  /// The next step offered after a check-in.
  void _openStep(BuildContext context, CheckInStep step) {
    switch (step) {
      case CheckInStep.breathe:
        _push(context, const BreatheScreen());
      case CheckInStep.ground:
        _push(context, const GroundScreen());
      case CheckInStep.journal:
        openJournal(context);
    }
  }

  void _push(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    const entrance = Entrance();
    // Private tools: the phone app, or a phone's browser (with a PIN).
    // Laptop and desktop browsers get a note instead.
    final private = EncryptedBox.availableIn(context);
    const side = EdgeInsets.symmetric(horizontal: AppSpacing.screenHorizontal);

    return LargeTitleScaffold(
      title: 'Care',
      trailing: const QuickExitButton(),
      slivers: [
        SliverToBoxAdapter(
          child: ContentWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: entrance.items([
                // ───────── Intro ─────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screenHorizontal,
                    AppSpacing.sm,
                    AppSpacing.screenHorizontal,
                    AppSpacing.lg,
                  ),
                  child: HeroCard(
                    scene: HeroScene.flowers,
                    // A wider text column so the title fits on one line.
                    veil: HeroVeil.care,
                    // The flower vase a little bigger.
                    paintingScale: CareScreen.vaseScale,
                    actionLabel: CareScreen.heroAction,
                    onTap: _showTools,
                    children: [
                      Text(
                        CareScreen.heroTitle,
                        // One line on a 390 px phone (with the 65% column).
                        style: AppTypography.heading(22, palette.text),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        CareScreen.intro,
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.4,
                          color: palette.text,
                        ),
                      ),
                    ],
                  ),
                ),

                // ───────── 1. In danger ─────────
                const Padding(padding: side, child: EmergencyCard()),
                const SizedBox(height: AppSpacing.lg),

                // ───────── 2. How are you today? (private, not on web) ─────────
                if (private)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: CheckInRow(
                      onStep: (step) => _openStep(context, step),
                    ),
                  ),
                // ───────── 3. Today for you (by time of day) ─────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: TodayForYouCard(
                    onOpen: (suggestion) => _openToday(context, suggestion),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),

                // ───────── 2. Tools ─────────
                GroupedSection(
                  key: _toolsKey,
                  header: 'Tools',
                  children: [
                    GroupedRow(
                      icon: AppIcons.breathe,
                      tint: palette.categoryFill('health_wellness'),
                      title: 'Breathe',
                      subtitle: 'Slow breathing with the cat, 1 to 5 minutes',
                      onTap: () => _push(context, const BreatheScreen()),
                    ),
                    GroupedRow(
                      icon: AppIcons.ground,
                      tint: palette.categoryFill('education'),
                      title: 'Ground yourself',
                      subtitle: '5-4-3-2-1: come back to right now',
                      onTap: () => _push(context, const GroundScreen()),
                    ),
                    GroupedRow(
                      icon: AppIcons.mood,
                      tint: palette.categoryFill('career_development'),
                      title: 'How are you feeling',
                      subtitle:
                          private ? 'A private check-in' : EncryptedBox.webNote,
                      enabled: private,
                      onTap: () async {
                        if (!await PrivateToolGate.open(context) ||
                            !context.mounted) {
                          return;
                        }
                        _push(context, const MoodScreen());
                      },
                    ),
                    GroupedRow(
                      icon: AppIcons.book,
                      tint: palette.categoryFill('personal_safety'),
                      title: 'My journal',
                      subtitle:
                          private
                              ? 'Private notes, only on this phone'
                              : EncryptedBox.webNote,
                      enabled: private,
                      onTap: () => openJournal(context),
                    ),
                    GroupedRow(
                      icon: AppIcons.safety,
                      tint: palette.categoryFill('health_wellness'),
                      title: 'Safety plan',
                      subtitle:
                          private
                              ? 'Contacts, a safe place, a code word'
                              : EncryptedBox.webNote,
                      enabled: private,
                      onTap: () => openSafetyPlan(context),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),

                // ───────── 3. Help lines ─────────
                // From content/directory.json (same as Get help).
                const Padding(padding: side, child: HelpLineGroupsView()),
                const Padding(padding: side, child: SafeWaysCard()),
                const SizedBox(height: AppSpacing.lg),
                const Padding(padding: side, child: QuickExitCard()),
                const SizedBox(height: AppSpacing.xl),

                // ───────── 4. Guides ─────────
                GroupedSection(
                  header: 'Guides',
                  children: [
                    // AI demo: only when AI is on (Me → Settings).
                    if (AppSettings.aiOn(context))
                      GroupedRow(
                        icon: AppIcons.sparkle,
                        tint: palette.blush,
                        title: AiText.guideName,
                        titleTag: const AiTag(),
                        subtitle: AiText.guideSubtitle,
                        onTap: () => openLoomaGuide(context),
                      ),
                    GroupedRow(
                      icon: AppIcons.guides,
                      tint: palette.categoryFill('education'),
                      title: 'Guides library',
                      subtitle: 'Short, kind guides you can read offline',
                      onTap: () => _push(context, const GuidesScreen()),
                    ),
                    GroupedRow(
                      icon: AppIcons.directory,
                      tint: palette.categoryFill('personal_safety'),
                      title: 'Directory',
                      subtitle: 'Organisations and help lines',
                      onTap: () => _push(context, const DirectoryScreen()),
                    ),
                    GroupedRow(
                      icon: AppIcons.askTeam,
                      tint: palette.categoryFill('career_development'),
                      title: 'Ask Looma Team',
                      subtitle:
                          'A question for the team, answered as Looma Team',
                      onTap: () => _askLooma(context),
                    ),
                  ],
                ),
              ]),
            ),
          ),
        ),
      ],
    );
  }
}
