import '../../data/ai/ai_service.dart';

/// Every line the AI demo features show, in one place.
class AiText {
  AiText._();

  /// On every AI screen (LOOMA_AI_SPEC rule 3).
  static const String privacyNote =
      "AI demo. Please don't share personal details. Google may review "
      'what you type to improve its AI.';

  /// Under every AI answer.
  static const String mistakesNote =
      'AI can make mistakes. This is general information, not medical or '
      'legal advice.';

  /// Me → Settings.
  static const String settingsHeader = 'AI demo';
  static const String settingTitle = 'AI demo features';
  static const String settingSubtitle =
      "Looma's AI helpers. Turn off to hide them everywhere.";

  /// The little tag next to an AI feature's name.
  static const String tag = 'AI';

  static String offline(String feature) =>
      "You're offline. $feature needs the internet.";

  static String busy(String feature) =>
      '$feature is busy right now. Please try again in a minute.';

  static const String failed = 'Something went wrong. Please try again.';

  /// What to show for an [AiException] from [feature] (e.g. "Looma Guide").
  static String forError(AiErrorKind kind, String feature) => switch (kind) {
    AiErrorKind.offline => offline(feature),
    AiErrorKind.busy => busy(feature),
    AiErrorKind.timeout ||
    AiErrorKind.blocked ||
    AiErrorKind.disabled ||
    AiErrorKind.failed => failed,
  };
}
