/// Settings for the AI demo features (FYP2). The only place the Gemini
/// model name lives.
///
/// The AI runs through Firebase AI Logic with the Gemini Developer API on
/// the free tier. There is no API key in the app: Firebase keeps it on
/// Google's side.
class AiConfig {
  AiConfig._();

  /// The one switch for all AI features. When false, every AI entry point
  /// is hidden and the app works exactly as before.
  ///
  /// Default on for the demo. To build without AI (for example if the
  /// booth Wi-Fi is bad): `flutter build web --dart-define=LOOMA_AI=false`.
  static const bool enabled = bool.fromEnvironment(
    'LOOMA_AI',
    defaultValue: true,
  );

  /// The Gemini model. A Flash-Lite model: on the free tier it allows many
  /// more requests a day than Flash. If the Firebase console (AI Logic)
  /// shows a newer Flash or Flash-Lite model for the free tier, change it
  /// here only.
  static const String model = 'gemini-3.5-flash-lite';

  /// The free-tier requests-per-day limit for [model], as Google AI Studio
  /// shows it for this project (aistudio.google.com/rate-limit). Checked
  /// there by the team; the Buddy desk shows e.g. "12 of 500". If AI Studio
  /// shows a different number, change it here and in AiText.planNote.
  static const int dailyRequestLimit = 500;

  /// The free-tier requests-per-minute limit, from the same page.
  static const int minuteRequestLimit = 15;

  /// Longest message she can type to the AI (Looma Guide).
  static const int maxInputChars = 300;

  /// Longest text sent for every other AI call (Kinder words, a Buddy
  /// reply, Ask Buddy). Longer text is cut safely (see AiSafetyGate).
  static const int maxOtherChars = 1500;

  /// Longest chat (her message + the answer = one turn). After this the
  /// chat starts fresh.
  static const int maxTurns = 8;

  /// How long to wait for an answer before giving up.
  static const Duration timeout = Duration(seconds: 20);

  /// reCAPTCHA Enterprise (Fraud Defense) site key for App Check on the
  /// web, registered in the Firebase console for both web apps. A site key
  /// is public (it is not the Gemini key). App Check is enforced for AI
  /// Logic, so on the web every AI request needs it.
  static const String recaptchaSiteKey =
      '6LcndTsuAAAAADZxcgQdYP7dybG4WcJE8m4c5G6w';
}
