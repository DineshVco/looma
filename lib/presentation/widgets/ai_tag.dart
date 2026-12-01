import 'package:flutter/material.dart';

import '../../core/constants/ai_text.dart';
import '../../core/theme/app_colors.dart';

/// A small "AI" pill next to an AI feature's name. Blush, so it reads as a
/// label, not a button.
class AiTag extends StatelessWidget {
  const AiTag({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
      decoration: BoxDecoration(
        color: palette.blush,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        AiText.tag,
        semanticsLabel: 'AI feature',
        style: const TextStyle(
          fontSize: 13, // the app's smallest text size
          height: 1.2,
          fontWeight: FontWeight.w700,
          // Dark text on blush in both themes (blush stays light).
          color: Color(0xFF3A2C28),
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}
