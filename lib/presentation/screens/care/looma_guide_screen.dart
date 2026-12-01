import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/ai_text.dart';
import '../../../core/constants/helplines.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/haptics.dart';
import '../../../data/ai/ai_config.dart';
import '../../../data/ai/ai_input_check.dart';
import '../../../data/ai/ai_service.dart';
import '../../../data/ai/guide_knowledge.dart';
import '../../../data/content_library.dart';
import '../../../data/help_lines.dart';
import '../../widgets/ai_tag.dart';
import '../../widgets/contact_actions.dart';
import '../../widgets/content_width.dart';
import '../../widgets/fade_slide_in.dart';
import '../../widgets/looma_cat_blink.dart';
import '../../widgets/looma_header.dart';
import '../../widgets/paw_loader.dart';
import '../../widgets/press_scale.dart';
import '../../widgets/quick_exit_button.dart';
import '../help_screen.dart';
import 'guides_screen.dart';

/// Opens Looma Guide.
void openLoomaGuide(BuildContext context) {
  Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const LoomaGuideScreen()));
}

/// Looma Guide (AI demo): quick answers only from the checked guides, the
/// help lines and how Looma works (LOOMA_AI_SPEC 2).
///
/// The chat lives only in this screen's memory: it is never saved, and it
/// is gone when the screen closes. Before anything is sent, the safety
/// check runs: distress shows the help lines instead, and personal details
/// or abusive words are never sent.
class LoomaGuideScreen extends StatefulWidget {
  const LoomaGuideScreen({super.key, this.library, this.ai, this.bookmarks});

  /// For tests; otherwise the bundled library from ContentScope.
  final ContentLibrary? library;

  /// For tests; otherwise the app's AiService.
  final AiService? ai;
  final GuideBookmarks? bookmarks;

  @override
  State<LoomaGuideScreen> createState() => _LoomaGuideScreenState();
}

/// One thing in the chat.
sealed class _Item {
  const _Item();
}

/// What she asked.
class _Mine extends _Item {
  const _Mine(this.text);
  final String text;
}

/// Looma Guide's answer, with its real sources.
class _Answer extends _Item {
  const _Answer(this.answer, this.sources);
  final GuideAnswer answer;
  final List<GuideSource> sources;
}

/// Her message sounded like she may be in danger: help lines, no AI.
class _Care extends _Item {
  const _Care();
}

/// The AI could not answer.
class _Problem extends _Item {
  const _Problem(this.message, {required this.offerGuides});
  final String message;
  final bool offerGuides;
}

class _LoomaGuideScreenState extends State<LoomaGuideScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _items = <_Item>[];
  bool _waiting = false;
  String? _inputError;

  ContentLibrary? _loaded;
  String? _knowledge;

  late final AiService _ai = widget.ai ?? context.read<AiService>();

  ContentLibrary? get _library =>
      widget.library ?? ContentScope.maybeOf(context) ?? _loaded;

  int get _turns => _items.whereType<_Answer>().length;
  bool get _full => _turns >= AiConfig.maxTurns;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_library == null) {
      ContentLibrary.load().then((library) {
        if (mounted) setState(() => _loaded = library);
      }, onError: (_) {});
    }
  }

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// The chat so far, as turns the AI understands: each question that got
  /// an answer, with that answer.
  List<AiTurn> _history() {
    final turns = <AiTurn>[];
    for (var i = 0; i + 1 < _items.length; i++) {
      final (mine, next) = (_items[i], _items[i + 1]);
      if (mine is _Mine && next is _Answer) {
        turns
          ..add(AiTurn.user(mine.text))
          ..add(AiTurn.ai(next.answer.answer));
      }
    }
    return turns;
  }

  Future<void> _send(String raw) async {
    final text = raw.trim();
    final library = _library;
    if (_waiting || _full || library == null) return;

    switch (AiInputCheck.check(text)) {
      case AiInputVerdict.empty:
        return;
      case AiInputVerdict.distress:
        // Never sent to the AI. The help lines, at once.
        AppHaptics.medium();
        setState(() {
          _items
            ..add(_Mine(text))
            ..add(const _Care());
          _input.clear();
          _inputError = null;
        });
        _toEnd();
        return;
      case AiInputVerdict.personalDetails:
        AppHaptics.warning();
        setState(() => _inputError = AiText.removePersonal);
        return;
      case AiInputVerdict.disrespectful:
        AppHaptics.warning();
        setState(() => _inputError = AiText.keepRespectful);
        return;
      case AiInputVerdict.ok:
        break;
    }

    AppHaptics.light();
    final history = _history();
    setState(() {
      _items.add(_Mine(text));
      _input.clear();
      _inputError = null;
      _waiting = true;
    });
    _toEnd();

    _Item reply;
    try {
      final answer = await _ai.askGuide(
        question: text,
        knowledge: _knowledge ??= GuideKnowledge.build(library),
        history: history,
      );
      reply = _Answer(answer, resolveSources(answer.sourceIds, library));
    } catch (e) {
      final kind = AiException.from(e).kind;
      reply = _Problem(
        AiText.forError(kind, AiText.guideName),
        offerGuides: kind != AiErrorKind.offline && kind != AiErrorKind.busy,
      );
    }
    if (!mounted) return;
    setState(() {
      _items.add(reply);
      _waiting = false;
    });
    _toEnd();
  }

  void _startFresh() {
    AppHaptics.selection();
    setState(() {
      _items.clear();
      _inputError = null;
    });
  }

  /// Scrolls to the newest message (a jump with Reduce motion).
  void _toEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final end = _scroll.position.maxScrollExtent;
      if (AppMotion.reduced(context)) {
        _scroll.jumpTo(end);
      } else {
        _scroll.animateTo(
          end,
          duration: AppMotion.medium,
          curve: AppMotion.enter,
        );
      }
    });
  }

  void _push(Widget screen) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => screen));

  void _openHelp() => _push(const HelpScreen(showBackButton: true));

  void _openSource(GuideSource source) {
    AppHaptics.selection();
    switch (source) {
      case GuideSourceGuide(:final guide):
        _push(
          GuideDetailScreen(
            guide: guide,
            bookmarks: widget.bookmarks ?? context.read<GuideBookmarks>(),
          ),
        );
      case GuideSourceLine():
        _openHelp();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final animate = !AppMotion.reduced(context);

    Widget entering(Widget child) =>
        FadeSlideIn(animate: animate, child: child);

    return Scaffold(
      backgroundColor: palette.background,
      body: Column(
        children: [
          Expanded(
            child: CustomScrollView(
              controller: _scroll,
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              slivers: [
                LoomaHeader(
                  title: AiText.guideName,
                  leading:
                      ModalRoute.of(context)?.canPop ?? false
                          ? const CupertinoNavigationBarBackButton()
                          : null,
                  trailing: const QuickExitButton(),
                ),
                SliverToBoxAdapter(
                  child: ContentWidth(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.screenHorizontal,
                        AppSpacing.sm,
                        AppSpacing.screenHorizontal,
                        AppSpacing.xl,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const _PrivacyCard(),
                          const SizedBox(height: AppSpacing.lg),
                          if (_items.isEmpty && !_waiting)
                            _EmptyChat(onAsk: _send),
                          for (final item in _items)
                            Padding(
                              padding: const EdgeInsets.only(
                                bottom: AppSpacing.md,
                              ),
                              child: entering(switch (item) {
                                _Mine(:final text) => _MyBubble(text),
                                _Answer() => _AnswerBubble(
                                  answer: item.answer,
                                  sources: item.sources,
                                  onSource: _openSource,
                                  onHelp: _openHelp,
                                ),
                                _Care() => _CareCard(onHelp: _openHelp),
                                _Problem() => _ProblemCard(
                                  message: item.message,
                                  onGuides:
                                      item.offerGuides
                                          ? () => _push(const GuidesScreen())
                                          : null,
                                ),
                              }),
                            ),
                          if (_waiting)
                            const Align(
                              alignment: Alignment.centerLeft,
                              child: PawLoader(
                                size: 40,
                                label: AiText.thinking,
                              ),
                            ),
                          if (_full) _StartFresh(onTap: _startFresh),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (!_full)
            _Composer(
              controller: _input,
              waiting: _waiting,
              error: _inputError,
              onSend: () => _send(_input.text),
              onChanged: () {
                if (_inputError != null) setState(() => _inputError = null);
              },
            ),
        ],
      ),
    );
  }
}

// ───────────────────────── Parts ─────────────────────────

/// The AI demo note, at the top of the screen (LOOMA_AI_SPEC rule 3).
class _PrivacyCard extends StatelessWidget {
  const _PrivacyCard();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: palette.softFill,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(padding: EdgeInsets.only(top: 1), child: AiTag()),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              AiText.privacyNote,
              style: TextStyle(
                fontSize: 14,
                height: 1.35,
                color: palette.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Before the first question: the blinking cat and 4 suggestions.
class _EmptyChat extends StatelessWidget {
  const _EmptyChat({required this.onAsk});

  final ValueChanged<String> onAsk;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      children: [
        const SizedBox(height: AppSpacing.md),
        const LoomaCatBlink(height: 110),
        const SizedBox(height: AppSpacing.md),
        Text(
          AiText.guideEmpty,
          textAlign: TextAlign.center,
          style: AppTypography.heading(19, palette.text, height: 1.3),
        ),
        const SizedBox(height: AppSpacing.lg),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final s in AiText.guideSuggestions)
              _Chip(label: s, onTap: () => onAsk(s)),
          ],
        ),
      ],
    );
  }
}

/// A small rounded chip (suggestions and sources).
class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.onTap, this.icon});

  final String label;
  final IconData? icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return PressScale(
      child: Material(
        color: palette.surface,
        shape: StadiumBorder(side: BorderSide(color: palette.border)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () {
            AppHaptics.selection();
            onTap();
          },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 16, color: palette.textSecondary),
                    const SizedBox(width: 6),
                  ],
                  Flexible(
                    child: Text(
                      label,
                      style: TextStyle(fontSize: 14, color: palette.text),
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

/// Her message: on the right, black.
class _MyBubble extends StatelessWidget {
  const _MyBubble(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.78,
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: palette.primary,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(18),
              topRight: Radius.circular(18),
              bottomLeft: Radius.circular(18),
              bottomRight: Radius.circular(6),
            ),
          ),
          child: Text(
            text,
            style: TextStyle(
              fontSize: 16,
              height: 1.35,
              color: palette.onPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

/// White card on the left, with the answer's sources and the footer.
class _LeftCard extends StatelessWidget {
  const _LeftCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.88,
        ),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: palette.surface,
            border: Border.all(color: palette.border),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(18),
              topRight: Radius.circular(18),
              bottomLeft: Radius.circular(6),
              bottomRight: Radius.circular(18),
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

class _AnswerBubble extends StatelessWidget {
  const _AnswerBubble({
    required this.answer,
    required this.sources,
    required this.onSource,
    required this.onHelp,
  });

  final GuideAnswer answer;
  final List<GuideSource> sources;
  final ValueChanged<GuideSource> onSource;
  final VoidCallback onHelp;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _LeftCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                answer.answer,
                style: TextStyle(
                  fontSize: 16,
                  height: 1.4,
                  color: palette.text,
                ),
              ),
              if (sources.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    for (final s in sources)
                      switch (s) {
                        GuideSourceGuide(:final guide) => _Chip(
                          icon: AppIcons.guides,
                          label: AiText.guideSource(guide.title),
                          onTap: () => onSource(s),
                        ),
                        GuideSourceLine(:final entry) => _Chip(
                          icon: AppIcons.phone,
                          label: AiText.helpLineSource(
                            entry.name,
                            entry.copyNumber ?? '',
                          ),
                          onTap: () => onSource(s),
                        ),
                      },
                  ],
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              Text(
                AiText.mistakesNote,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.3,
                  color: palette.textMuted,
                ),
              ),
            ],
          ),
        ),
        if (answer.showHelpLines) ...[
          const SizedBox(height: AppSpacing.sm),
          _TalkCard(onHelp: onHelp),
        ],
      ],
    );
  }
}

/// "Want to talk to someone?" under an answer.
class _TalkCard extends StatelessWidget {
  const _TalkCard({required this.onHelp});

  final VoidCallback onHelp;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: palette.emergencyFill,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              AiText.talkTitle,
              style: AppTypography.heading(18, palette.text),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          FilledButton(
            onPressed: onHelp,
            style: FilledButton.styleFrom(
              backgroundColor: palette.primary,
              foregroundColor: palette.onPrimary,
              shape: const StadiumBorder(),
            ),
            child: const Text(AiText.talkButton),
          ),
        ],
      ),
    );
  }
}

/// Shown instead of an AI answer when she may be in danger.
class _CareCard extends StatelessWidget {
  const _CareCard({required this.onHelp});

  final VoidCallback onHelp;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    const emergency = Helplines.emergency;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.card),
      child: Container(
        decoration: BoxDecoration(
          color: palette.emergencyFill,
          border: Border(left: BorderSide(color: palette.danger, width: 4)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              AiText.distressTitle,
              style: AppTypography.heading(22, palette.text),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              AiText.distressMessage,
              style: TextStyle(fontSize: 15, height: 1.4, color: palette.text),
            ),
            const SizedBox(height: AppSpacing.md),
            SizedBox(
              height: AppSpacing.buttonHeight,
              child: FilledButton(
                onPressed: onHelp,
                style: FilledButton.styleFrom(
                  backgroundColor: palette.primary,
                  foregroundColor: palette.onPrimary,
                  shape: const StadiumBorder(),
                ),
                child: const Text(AiText.distressHelp),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            SizedBox(
              height: AppSpacing.buttonHeight,
              child: FilledButton.icon(
                onPressed: () => ContactActions.call(context, emergency.number),
                style: FilledButton.styleFrom(
                  backgroundColor: palette.emergencyButton,
                  foregroundColor: palette.onEmergencyButton,
                  shape: const StadiumBorder(),
                ),
                icon: const Icon(AppIcons.phone),
                label: Text('Call ${emergency.number}'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The AI could not answer: a calm message, and the Guides library when
/// it is not about the internet or being busy.
class _ProblemCard extends StatelessWidget {
  const _ProblemCard({required this.message, this.onGuides});

  final String message;
  final VoidCallback? onGuides;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return _LeftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            message,
            style: TextStyle(fontSize: 15, height: 1.4, color: palette.text),
          ),
          if (onGuides != null) ...[
            const SizedBox(height: AppSpacing.sm),
            _Chip(
              icon: AppIcons.guides,
              label: AiText.openGuides,
              onTap: onGuides!,
            ),
          ],
        ],
      ),
    );
  }
}

/// After AiConfig.maxTurns answers: start again with an empty chat.
class _StartFresh extends StatelessWidget {
  const _StartFresh({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Column(
        children: [
          Text(
            AiText.chatFull,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: palette.textSecondary),
          ),
          const SizedBox(height: AppSpacing.sm),
          FilledButton(
            onPressed: onTap,
            style: FilledButton.styleFrom(
              backgroundColor: palette.primary,
              foregroundColor: palette.onPrimary,
              shape: const StadiumBorder(),
              minimumSize: const Size(0, AppSpacing.buttonHeight),
            ),
            child: const Text(AiText.startFresh),
          ),
        ],
      ),
    );
  }
}

/// The input at the bottom: 300 characters, a black send button.
class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.waiting,
    required this.error,
    required this.onSend,
    required this.onChanged,
  });

  final TextEditingController controller;
  final bool waiting;
  final String? error;
  final VoidCallback onSend;
  final VoidCallback onChanged;

  static OutlineInputBorder _pill(Color color, double width) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(24),
        borderSide: BorderSide(color: color, width: width),
      );

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border(top: BorderSide(color: palette.border)),
      ),
      child: SafeArea(
        top: false,
        child: ContentWidth(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screenHorizontal,
              AppSpacing.sm,
              AppSpacing.sm,
              AppSpacing.sm,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                    child: Text(
                      error!,
                      style: TextStyle(fontSize: 14, color: palette.danger),
                    ),
                  ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: controller,
                        enabled: !waiting,
                        minLines: 1,
                        maxLines: 4,
                        maxLength: AiConfig.maxInputChars,
                        textCapitalization: TextCapitalization.sentences,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => onSend(),
                        onChanged: (_) => onChanged(),
                        // The count shows only near the limit.
                        buildCounter:
                            (
                              _, {
                              required currentLength,
                              required isFocused,
                              maxLength,
                            }) =>
                                currentLength < AiConfig.maxInputChars - 50
                                    ? null
                                    : Text('$currentLength/$maxLength'),
                        decoration: InputDecoration(
                          hintText: AiText.guideHint,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 13,
                          ),
                          enabledBorder: _pill(palette.border, 1),
                          disabledBorder: _pill(palette.border, 1),
                          border: _pill(palette.border, 1),
                          focusedBorder: _pill(palette.borderStrong, 1.8),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    PressScale(
                      enabled: !waiting,
                      child: IconButton.filled(
                        onPressed: waiting ? null : onSend,
                        tooltip: AiText.send,
                        style: IconButton.styleFrom(
                          backgroundColor: palette.primary,
                          foregroundColor: palette.onPrimary,
                          disabledBackgroundColor: palette.border,
                          fixedSize: const Size(48, 48),
                        ),
                        icon: const Icon(AppIcons.arrowUp),
                      ),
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
}
