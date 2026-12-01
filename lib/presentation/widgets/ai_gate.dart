import 'package:flutter/widgets.dart';

import '../../data/ai/ai_config.dart';
import '../providers/app_settings.dart';

/// Wrap every AI entry point (a Care tile, a link, a button) in this.
/// It shows [child] only when AI is on: AiConfig.enabled and "AI demo
/// features" in Me → Settings. Otherwise it shows [fallback] (nothing by
/// default), so the app works exactly as it did without AI.
class AiGate extends StatelessWidget {
  const AiGate({
    super.key,
    required this.child,
    this.fallback = const SizedBox.shrink(),
    this.enabled = AiConfig.enabled,
  });

  final Widget child;
  final Widget fallback;

  /// The code switch; tests can pass false.
  final bool enabled;

  @override
  Widget build(BuildContext context) =>
      AppSettings.aiOn(context, enabled: enabled) ? child : fallback;
}
