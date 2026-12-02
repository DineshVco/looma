import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/constants/ai_text.dart';
import '../../core/theme/app_icons.dart';
import '../../core/utils/haptics.dart';
import '../../data/ai/guide_knowledge.dart';
import '../../data/content_library.dart';
import '../../data/help_lines.dart';
import '../screens/care/guides_screen.dart';
import 'press_scale.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_radius.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/time_format.dart';
import '../../data/models/comment.dart';
import 'team_badge.dart';

class CommentTile extends StatelessWidget {
  const CommentTile({
    super.key,
    required this.comment,
    required this.isAuthor,
    this.isReply = false,
    this.onReply,
    this.onReport,
  });

  final Comment comment;

  /// True when this comment was written by the person who started the post.
  final bool isAuthor;
  final bool isReply;
  final VoidCallback? onReply;

  /// Report this reply (same reasons as posts).
  final VoidCallback? onReport;

  /// The verified guide a Buddy reply points to, or null (not Buddy, no
  /// guide, or an id that is not a checked guide: never shown then).
  Guide? _buddyGuide(BuildContext context) {
    final id = comment.guideId;
    if (id == null) return null;
    if (!(LoomaBuddy.isBuddy(comment.alias) || comment.isAi)) return null;
    final library = ContentScope.maybeOf(context);
    if (library == null) return null;
    for (final g in GuideKnowledge.guides(library)) {
      if (g.id == id) return g;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = context.palette;

    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            // The team is named once, by its black badge.
            if (LoomaTeam.isTeam(comment.alias))
              const TeamBadge()
            else
              Flexible(
                child: Text(
                  comment.alias,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge,
                ),
              ),
            // Looma Buddy always shows it is AI.
            if (LoomaBuddy.isBuddy(comment.alias) || comment.isAi) ...[
              const SizedBox(width: 6),
              const AiBadge(),
            ],
            if (isAuthor) ...[
              const SizedBox(width: AppSpacing.sm),
              // Small black tag for the person who started the discussion.
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: palette.primary,
                  borderRadius: BorderRadius.circular(AppRadius.tag),
                ),
                child: Text(
                  'Original poster',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: palette.onPrimary,
                    letterSpacing: 0.2,
                  ),
                ),
              ),
            ],
            const SizedBox(width: AppSpacing.sm),
            Text(timeAgo(comment.timestamp), style: theme.textTheme.bodySmall),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(comment.content, style: theme.textTheme.bodyLarge),
        if (_buddyGuide(context) case final guide?) ...[
          const SizedBox(height: AppSpacing.sm),
          BuddyGuideChip(guide: guide),
        ],
        if (onReply != null || onReport != null)
          Row(
            children: [
              if (onReply != null)
                TextButton(
                  onPressed: onReply,
                  style: TextButton.styleFrom(
                    foregroundColor: palette.textSecondary,
                    padding: const EdgeInsets.symmetric(horizontal: 0),
                    minimumSize: const Size(48, 44),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Reply'),
                ),
              if (onReply != null && onReport != null)
                const SizedBox(width: AppSpacing.md),
              if (onReport != null)
                TextButton(
                  onPressed: onReport,
                  style: TextButton.styleFrom(
                    foregroundColor: palette.textSecondary,
                    padding: const EdgeInsets.symmetric(horizontal: 0),
                    minimumSize: const Size(48, 44),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('Report'),
                ),
            ],
          ),
      ],
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.screenHorizontal + (isReply ? AppSpacing.xl : 0),
        AppSpacing.md,
        AppSpacing.screenHorizontal,
        AppSpacing.xs,
      ),
      child:
          isReply
              ? Container(
                padding: const EdgeInsets.only(left: AppSpacing.md),
                decoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(color: palette.border, width: 2),
                  ),
                ),
                child: body,
              )
              : body,
    );
  }
}

/// Under a Looma Buddy reply: the verified guide it points to. Opens the
/// guide.
class BuddyGuideChip extends StatelessWidget {
  const BuddyGuideChip({super.key, required this.guide});

  final Guide guide;

  void _open(BuildContext context) {
    final GuideBookmarks bookmarks;
    try {
      bookmarks = context.read<GuideBookmarks>();
    } on ProviderNotFoundException {
      return; // no guides here (some tests)
    }
    AppHaptics.selection();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GuideDetailScreen(guide: guide, bookmarks: bookmarks),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return PressScale(
      child: Material(
        key: ValueKey('buddy-guide-${guide.id}'),
        color: palette.surface,
        shape: StadiumBorder(side: BorderSide(color: palette.border)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () => _open(context),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(AppIcons.guides, size: 16, color: palette.textSecondary),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      AiText.guideChip(guide.title),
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
