import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_icons.dart';
import '../../core/theme/app_spacing.dart';
import '../../data/encrypted_box.dart';

/// On the web only: a clear note at the top of the mood log, journal and
/// safety plan, saying where the data lives and how it can be lost.
class WebPrivateNote extends StatelessWidget {
  const WebPrivateNote({super.key});

  /// [body] with the note above it on the web; just [body] in the phone app.
  static Widget wrap(Widget body) {
    if (!EncryptedBox.isWeb) return body;
    return Column(children: [const WebPrivateNote(), Expanded(child: body)]);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      container: true,
      child: Container(
        key: const ValueKey('web-private-note'),
        width: double.infinity,
        color: palette.chipFill,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.screenHorizontal,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(AppIcons.lock, size: 16, color: palette.text),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                EncryptedBox.webPhoneNote,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(color: palette.text),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
