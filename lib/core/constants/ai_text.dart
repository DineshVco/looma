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

  // ───────── Looma Guide ─────────
  // Not "Ask Looma": "Ask Looma Team" (the human team) already exists.
  static const String guideName = 'Looma Guide';
  static const String guideSubtitle =
      "Quick answers from Looma's guides and help lines";
  static const String guideLink = "Can't find it? Ask Looma Guide";
  static const String guideEmpty =
      'Ask me about Looma, the guides or where to get help.';
  static const List<String> guideSuggestions = [
    'How do I use Quick exit?',
    'Who can I call about abuse?',
    'Tips for exam stress',
    'Is my journal private?',
  ];
  static const String guideHint = 'Ask Looma Guide';
  static const String send = 'Send';
  static const String startFresh = "Let's start fresh";
  static const String chatFull =
      "That's a long chat. Start fresh to ask something new.";
  static const String thinking = 'Looma Guide is thinking';
  static const String openGuides = 'Open the Guides library';

  /// Source chips under an answer.
  static String guideSource(String title) => 'Guide: $title';
  static String helpLineSource(String name, String number) =>
      number.isEmpty ? 'Help line: $name' : 'Help line: $name $number';

  /// Under an answer when the AI thinks she may need a person.
  static const String talkTitle = 'Want to talk to someone?';
  static const String talkButton = 'Get help';

  /// Before sending (LOOMA_AI_SPEC 2.4). Distress: the same kind words as
  /// the "Are you okay?" sheet; nothing is sent to the AI.
  static const String distressTitle = 'Are you okay?';
  static const String distressMessage =
      'What you wrote sounds heavy. Talking to someone right now may help. '
      'The people on these lines are there to listen.';
  static const String distressHelp = 'See who I can call';
  static const String removePersonal =
      'Please remove personal details before sending.';
  static const String keepRespectful = 'Please keep it respectful.';

  // ───────── Kinder words ─────────
  static const String kinderName = 'Kinder words';
  static const String kinderTitle = 'Say it more kindly?';
  static const String kinderMessage =
      "Some words here are not allowed on Looma. Looma's AI can suggest a "
      'kinder way to say the same thing.';
  static const String kinderSuggest = 'Suggest kinder words';
  static const String kinderSelf = "I'll edit it myself";
  static const String kinderLoading = 'Finding kinder words';
  static const String yourWords = 'Your words';
  static const String kinderVersion = 'Kinder version';
  static const String useThis = 'Use this';
  static const String tryAgain = 'Try again';
  static const String editMyself = 'Edit myself';

  /// After "Use this": nothing is posted until she taps Post herself.
  static const String kinderUsedPost =
      'Kinder words added. Read them, change anything, then tap Post.';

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
