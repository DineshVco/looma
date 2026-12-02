import 'package:flutter/material.dart';

import '../screens/help_screen.dart';
import 'adaptive.dart';

enum SupportChoice { getHelp, postAnyway }

/// "Are you okay?": shown before posting when the text sounds like the
/// writer is struggling. Cupertino action sheet on iPhone, Material sheet
/// on Android.
///
/// [canPostAnyway] is false when the text cannot be posted as it is (it
/// also has words Looma does not allow): then there is no "Post anyway".
Future<SupportChoice?> showSupportSheet(
  BuildContext context, {
  bool canPostAnyway = true,
}) {
  return showOptionsSheet<SupportChoice>(
    context,
    title: 'Are you okay?',
    message:
        canPostAnyway
            ? 'What you wrote sounds heavy. You can still post it, but '
                'talking to someone right now may help. The people on these '
                'lines are there to listen.'
            : 'What you wrote sounds heavy. Talking to someone right now may '
                'help. The people on these lines are there to listen.',
    options: [
      const SheetOption(
        value: SupportChoice.getHelp,
        label: 'See who I can call',
        isDefault: true,
      ),
      if (canPostAnyway)
        const SheetOption(
          value: SupportChoice.postAnyway,
          label: 'Post anyway',
        ),
    ],
    cancelLabel: 'Keep editing',
  );
}

/// Opens Get help on top of the current page.
void openGetHelp(BuildContext context) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => const HelpScreen(showBackButton: true),
    ),
  );
}
