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

  // ───────── Looma Buddy ─────────
  static const String buddyName = 'Looma Buddy';

  /// Ends EVERY Buddy reply, so nobody mistakes it for a woman.
  static const String buddySignature =
      "(I'm Looma Buddy, an AI. Members, please share your tips too.)";

  /// Onboarding (the "Report what feels wrong" page).
  static const String buddyOnboarding =
      'Looma Buddy is an AI helper. It is labelled AI.';

  /// Privacy centre ("Who can see what").
  static const String aiPrivacyTitle = 'AI demo features';
  static const String aiPrivacy =
      "What goes to Google's Gemini AI, and nothing else:\n"
      '• Looma Guide: your question (up to 300 characters), the earlier '
      "messages of that chat, and Looma's own guides and help lines.\n"
      '• Kinder words: the post or reply you are writing (up to 1,500 '
      'characters; the rest stays on your phone).\n'
      "• Looma Buddy (only while a moderator has it on): a new post's "
      'title, text and category (up to 1,500 characters).\n'
      '• Ask Buddy (moderators): the reported post or reply (up to 1,500 '
      'characters).\n'
      'Never sent: your name, email, birth year, account, journal, mood log, '
      'safety plan or chat profile. Text that sounds like someone may be in '
      'danger is never sent (Looma shows the help lines instead), and '
      'neither is text with a phone number, an email, an IC number or a '
      'link. Your sign-in goes with each request only so Firebase can limit '
      'how often the AI is used; the AI does not read it. Google may review '
      'what is sent to improve its AI. Looma does not save these chats.';

  /// Privacy centre.
  static const String buddyPrivacyTitle = 'Looma Buddy (AI demo)';
  static const String buddyPrivacy =
      'Looma Buddy is an AI, always labelled AI. While a moderator has Buddy '
      "on, a new post's title, text and category (never your name or email) "
      "are sent to Google's Gemini AI to write one reply. Posts that sound "
      'like someone may be in danger, or that have personal details or a '
      'link, are never sent. Google may review what is sent to improve its '
      'AI.';

  /// Buddy desk (moderators).
  static const String deskTitle = 'Buddy desk';
  static const String deskSubtitle =
      'Looma Buddy replies to new posts while this is on';
  static const String deskSwitch = 'Buddy is on';
  static const String deskWarning =
      'Buddy only works while this screen is open and online.';
  static const String deskHow =
      'For each new post Buddy waits about 20 seconds, then writes one '
      'reply, labelled AI. At most 1 reply every 20 seconds and 30 an hour. '
      'Posts that sound like someone may be in danger get the help lines '
      '(no AI) and go to the top of the Report queue. Buddy never hides or '
      'removes anything.';
  static const String deskEmptyLog = 'Nothing yet. New posts will show here.';

  /// Today's AI use on this device (resets at midnight Pacific time, when
  /// Google's daily quota does).
  static const String usageTitle = 'AI requests today';
  static String usageValue(int count, int? limit) =>
      limit == null ? '$count' : '$count of $limit';
  static const String usageNote =
      'Counted on this device only (Looma Guide, Kinder words and Buddy). '
      'See the total for every phone in Google AI Studio → Rate limit.';

  /// The free plan's limits (AiConfig.dailyRequestLimit and
  /// minuteRequestLimit), shown on the Buddy desk.
  static const String planNote =
      'Free plan: 500 AI requests a day and 15 a minute, shared by everyone. '
      'Resets at 4 pm Malaysia time.';

  /// [kind]: what Buddy thought the post was (joke, question...).
  static String logReplied(String title, [String? kind]) =>
      kind == null ? 'Replied to: $title' : 'Replied ($kind) to: $title';
  static String logCare(String title) =>
      'Replied gently and flagged (may need care): $title';

  /// The chip under a Buddy reply that names a verified guide.
  static String guideChip(String title) => 'Guide: $title';
  static String logHelpLines(String title) => 'Sent help lines to: $title';
  static String logFlagged(String title) => 'Flagged for review: $title';
  static String logLimit(String title) => 'Skipped (reply limit): $title';
  static String logBusy(String title) => 'Skipped (AI busy): $title';
  static String logRejected(String title) =>
      'Not posted (the reply failed the checks): $title';
  static String logPersonal(String title) =>
      'Skipped (personal details): $title';
  static String logFailed(String title) =>
      'Skipped (something went wrong): $title';

  /// Report queue reasons written by Buddy (firestore.rules lists them).
  static const String reasonReview = 'Buddy: please review';
  static const String reasonCare = 'Buddy: may need care';

  /// "Ask Buddy" in the Report queue (shown only there, never stored).
  static const String askBuddy = 'Ask Buddy';
  static const String buddyThinking = 'Buddy is reading';
  static String buddySuggests(bool remove) =>
      'Buddy suggests: ${remove ? 'Remove' : 'Keep'}';
  static const String buddyNotSent =
      'This may need care, so it was not sent to the AI. Please read it '
      'yourself.';

  static String offline(String feature) =>
      "You're offline. $feature needs the internet.";

  static String busy(String feature) =>
      '$feature is busy right now. Please try again in a minute.';

  static const String failed = 'Something went wrong. Please try again.';

  /// The gate refused it (personal details or a link; danger words are
  /// caught on screen first, with the help lines).
  static const String refused =
      'Not sent to the AI: it has personal details or a link. Please remove '
      'them first.';

  /// What to show for an [AiException] from [feature] (e.g. "Looma Guide").
  static String forError(AiErrorKind kind, String feature) => switch (kind) {
    AiErrorKind.refused => refused,
    AiErrorKind.offline => offline(feature),
    AiErrorKind.busy => busy(feature),
    AiErrorKind.timeout ||
    AiErrorKind.blocked ||
    AiErrorKind.disabled ||
    AiErrorKind.failed => failed,
  };
}
