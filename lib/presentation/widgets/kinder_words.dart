import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/ai_text.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/content_filter.dart';
import '../../core/utils/haptics.dart';
import '../../data/ai/ai_service.dart';
import 'adaptive.dart';
import 'ai_tag.dart';
import 'ios.dart';
import 'looma_button.dart';
import 'paw_loader.dart';
import '../../data/ai/ai_config.dart';
import '../../data/ai/ai_input_check.dart';

/// Kinder words (AI demo, LOOMA_AI_SPEC 3). Call it only when the text has
/// words Looma does not allow, AFTER the distress check, and only when AI
/// is on.
///
/// Asks "Say it more kindly?". If she wants a suggestion, sends ONLY this
/// post's [title] and [content] (empty title for replies) to the AI and
/// shows "Your words" next to the "Kinder version".
///
/// Returns the kinder text when she taps "Use this", otherwise null. It
/// never posts: the caller puts the text in the fields, she can edit it,
/// and she taps Post (or Send) herself.
Future<KinderText?> offerKinderWords(
  BuildContext context, {
  String title = '',
  required String content,
  AiService? ai,
}) async {
  final service = ai ?? context.read<AiService>();
  final want = await showOptionsSheet<bool>(
    context,
    title: AiText.kinderTitle,
    message: AiText.kinderMessage,
    options: const [
      SheetOption(value: true, label: AiText.kinderSuggest, isDefault: true),
    ],
    cancelLabel: AiText.kinderSelf,
  );
  if (want != true || !context.mounted) return null;
  return showLoomaSheet<KinderText>(
    context,
    builder:
        (_) => KinderWordsSheet(ai: service, title: title, content: content),
  );
}

/// The preview: her words (struck through) and the kinder version, with
/// "Use this", "Try again" (at most 2 times) and "Edit myself".
class KinderWordsSheet extends StatefulWidget {
  const KinderWordsSheet({
    super.key,
    required this.ai,
    required this.title,
    required this.content,
  });

  final AiService ai;
  final String title;
  final String content;

  /// One suggestion, then at most this many more.
  static const int maxRetries = 2;

  @override
  State<KinderWordsSheet> createState() => _KinderWordsSheetState();
}

class _KinderWordsSheetState extends State<KinderWordsSheet> {
  KinderText? _suggestion;
  String? _error;
  bool _loading = true;
  int _asked = 0;

  bool get _canRetry => _asked <= KinderWordsSheet.maxRetries;

  @override
  void initState() {
    super.initState();
    _ask();
  }

  Future<void> _ask() async {
    setState(() {
      _loading = true;
      _error = null;
      _suggestion = null;
    });
    _asked++;
    String? error;
    KinderText? suggestion;
    try {
      final raw = await widget.ai.kinderWords(
        title: widget.title,
        content: widget.content,
      );
      // Only the first 1,500 characters went to the AI: the rest of her
      // text is kept as she wrote it, never lost.
      final full = widget.content.trim();
      final sent = AiSafetyGate.cut(full, AiConfig.maxOtherChars);
      final rest = full.substring(sent.length);
      final result =
          rest.isEmpty
              ? raw
              : KinderText(title: raw.title, content: '${raw.content}$rest');
      // Checked again: a suggestion that still breaks the rules (or sounds
      // like distress) is never offered.
      final all = '${result.title} ${result.content}';
      if (ContentFilter.isDisrespectful(all) ||
          ContentFilter.suggestsDistress(all)) {
        throw const AiException(AiErrorKind.blocked, 'still not allowed');
      }
      suggestion = result;
    } catch (e) {
      error = AiText.forError(AiException.from(e).kind, AiText.kinderName);
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _suggestion = suggestion;
      _error = error;
    });
  }

  void _use() {
    AppHaptics.light();
    Navigator.of(context).pop(_suggestion);
  }

  void _editMyself() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final suggestion = _suggestion;

    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: palette.textSecondary,
          letterSpacing: 0.2,
        ),
      ),
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenHorizontal,
        0,
        AppSpacing.screenHorizontal,
        AppSpacing.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  AiText.kinderName,
                  style: AppTypography.heading(24, palette.text),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              const AiTag(),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            AiText.privacyNote,
            style: TextStyle(
              fontSize: 13,
              height: 1.35,
              color: palette.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          // Her words, struck through.
          label(AiText.yourWords),
          Text(
            [
              if (widget.title.isNotEmpty) widget.title,
              widget.content,
            ].join('\n'),
            maxLines: 6,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              height: 1.4,
              color: palette.textMuted,
              decoration: TextDecoration.lineThrough,
              decorationColor: palette.textMuted,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),

          label(AiText.kinderVersion),
          Container(
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: palette.softFill,
              borderRadius: BorderRadius.circular(16),
            ),
            child:
                _loading
                    ? const Center(
                      child: PawLoader(size: 40, label: AiText.kinderLoading),
                    )
                    : suggestion != null
                    ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (suggestion.title.isNotEmpty) ...[
                          Text(
                            suggestion.title,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: palette.text,
                            ),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                        ],
                        Text(
                          suggestion.content,
                          style: TextStyle(
                            fontSize: 16,
                            height: 1.4,
                            color: palette.text,
                          ),
                        ),
                      ],
                    )
                    : Text(
                      _error ?? AiText.failed,
                      style: TextStyle(fontSize: 15, color: palette.text),
                    ),
          ),
          const SizedBox(height: AppSpacing.lg),

          if (suggestion != null) ...[
            LoomaButton.primary(
              label: AiText.useThis,
              showArrow: false,
              onPressed: _use,
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (!_loading && _canRetry) ...[
            LoomaButton.outline(label: AiText.tryAgain, onPressed: _ask),
            const SizedBox(height: AppSpacing.xs),
          ],
          TextButton(
            onPressed: _editMyself,
            child: Text(
              AiText.editMyself,
              style: TextStyle(fontSize: 16, color: palette.text),
            ),
          ),
        ],
      ),
    );
  }
}
