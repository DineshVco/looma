import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../core/constants/ai_text.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/haptics.dart';
import '../../data/ai/ai_config.dart';
import '../../data/ai/ai_service.dart';
import '../../data/ai/ai_usage.dart';
import '../../data/ai/buddy_desk.dart';
import '../../data/content_library.dart';
import '../../data/help_lines.dart';
import '../../data/repositories/post_repository.dart';
import '../widgets/ai_tag.dart';
import '../widgets/content_width.dart';
import '../widgets/ios.dart';
import '../widgets/quick_exit_button.dart';

/// Me → Report queue → Buddy desk (moderators only, AI demo).
///
/// Looma Buddy runs only while this screen is open, on and online: the app
/// is on the free plan, so there is no server. The screen stays awake while
/// Buddy is on. Leaving the screen switches Buddy off.
class BuddyDeskScreen extends StatefulWidget {
  const BuddyDeskScreen({
    super.key,
    this.desk,
    this.usage,
    this.keepAwake = true,
  });

  /// Today's AI requests; otherwise the app's counter.
  final AiUsage? usage;

  /// For tests; otherwise made from the app's AI, posts and guides.
  final BuddyDesk? desk;

  /// Tests switch the screen wake lock off (no phone to keep awake).
  final bool keepAwake;

  @override
  State<BuddyDeskScreen> createState() => _BuddyDeskScreenState();
}

class _BuddyDeskScreenState extends State<BuddyDeskScreen> {
  BuddyDesk? _desk;
  bool _ownDesk = false;
  AiUsage? _usage;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_usage == null) {
      try {
        _usage = widget.usage ?? context.read<AiUsage>();
      } on ProviderNotFoundException {
        _usage = null; // no counter here (e.g. some tests)
      }
    }
    if (_desk != null) return;
    if (widget.desk != null) {
      _desk = widget.desk;
      return;
    }
    final ai = context.read<AiService>();
    final store = RepositoryBuddyStore(context.read<PostRepository>());
    final library = ContentScope.maybeOf(context);
    if (library != null) {
      _desk = BuddyDesk(ai: ai, store: store, library: library);
      _ownDesk = true;
    } else {
      ContentLibrary.load().then((library) {
        if (!mounted) return;
        setState(() {
          _desk = BuddyDesk(ai: ai, store: store, library: library);
          _ownDesk = true;
        });
      }, onError: (_) {});
    }
  }

  @override
  void dispose() {
    // Leaving the desk switches Buddy off.
    _desk?.stop(); // never throws, even after dispose
    if (_ownDesk) _desk?.dispose();
    _keepAwake(false);
    super.dispose();
  }

  void _keepAwake(bool on) {
    if (!widget.keepAwake) return;
    try {
      // A Future: its error must be caught here too, or the browser shows
      // an "Uncaught Error".
      WakelockPlus.toggle(enable: on).catchError((_) {});
    } catch (_) {
      // Not available here: Buddy still works while the screen is on.
    }
  }

  void _toggle(bool on) {
    final desk = _desk;
    if (desk == null) return;
    AppHaptics.medium();
    if (on) {
      desk.start();
    } else {
      desk.stop();
    }
    _keepAwake(on);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final desk = _desk;

    return Scaffold(
      appBar: loomaNavBar(
        context,
        title: AiText.deskTitle,
        trailing: const QuickExitButton(),
      ),
      body: SafeArea(
        top: false,
        child: ContentWidth(
          child:
              desk == null
                  ? const Center(child: CupertinoActivityIndicator())
                  : ListenableBuilder(
                    listenable: Listenable.merge([desk, _usage]),
                    builder:
                        (context, _) => ListView(
                          padding: const EdgeInsets.only(
                            top: AppSpacing.md,
                            bottom: AppSpacing.xxl,
                          ),
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppSpacing.screenHorizontal,
                              ),
                              child: _Note(
                                icon: AppIcons.sparkle,
                                text: AiText.deskWarning,
                                strong: true,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.lg),
                            GroupedSection(
                              children: [
                                GroupedSwitchRow(
                                  icon: AppIcons.sparkle,
                                  title: AiText.deskSwitch,
                                  subtitle: AiText.deskSubtitle,
                                  value: desk.on,
                                  onChanged: _toggle,
                                ),
                              ],
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                AppSpacing.screenHorizontal,
                                AppSpacing.sm,
                                AppSpacing.screenHorizontal,
                                AppSpacing.lg,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    AiText.deskHow,
                                    style: TextStyle(
                                      fontSize: 14,
                                      height: 1.4,
                                      color: palette.textSecondary,
                                    ),
                                  ),
                                  const SizedBox(height: AppSpacing.md),
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const AiTag(),
                                      const SizedBox(width: AppSpacing.sm),
                                      Expanded(
                                        child: Text(
                                          AiText.privacyNote,
                                          style: TextStyle(
                                            fontSize: 14,
                                            height: 1.4,
                                            color: palette.textSecondary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            if (_usage case final usage?) ...[
                              GroupedSection(
                                footer:
                                    '${AiText.planNote}\n\n'
                                    '${AiText.usageNote}',
                                children: [
                                  GroupedRow(
                                    icon: AppIcons.sparkle,
                                    title: AiText.usageTitle,
                                    value: AiText.usageValue(
                                      usage.today,
                                      AiConfig.dailyRequestLimit,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.lg),
                            ],
                            GroupedSection(
                              header: 'Log',
                              children: [
                                if (desk.log.isEmpty)
                                  const GroupedRow(title: AiText.deskEmptyLog)
                                else
                                  for (final entry in desk.log)
                                    GroupedRow(
                                      title: entry.text,
                                      value: _clock(entry.at),
                                    ),
                              ],
                            ),
                          ],
                        ),
                  ),
        ),
      ),
    );
  }

  static String _clock(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:'
      '${t.minute.toString().padLeft(2, '0')}';
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text, this.strong = false});

  final IconData icon;
  final String text;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: strong ? palette.emergencyFill : palette.softFill,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: palette.text),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 15, height: 1.4, color: palette.text),
            ),
          ),
        ],
      ),
    );
  }
}
