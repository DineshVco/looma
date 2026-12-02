import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/ai/ai_config.dart';

/// Which screen Quick exit shows.
enum QuickExitScreen {
  weather('Weather'),
  calculator('Calculator');

  const QuickExitScreen(this.label);
  final String label;
}

/// Settings from the Me tab: Gentle mode, Reduce motion, the Quick exit
/// screen, the weather city and AI demo features. Stored on the phone only
/// (SharedPreferences), never in Firestore.
class AppSettings extends ChangeNotifier {
  AppSettings({
    bool gentleMode = false,
    bool reduceMotion = false,
    QuickExitScreen quickExitScreen = QuickExitScreen.weather,
    String weatherCity = defaultCity,
    bool aiFeatures = true,
  }) : _gentleMode = gentleMode,
       _reduceMotion = reduceMotion,
       _quickExitScreen = quickExitScreen,
       _weatherCity = weatherCity,
       _aiFeatures = aiFeatures;

  static const String defaultCity = 'Kuala Lumpur';
  static const String quickExitKey = 'looma.settings.quickExitScreen';
  static const String cityKey = 'looma.settings.weatherCity';

  static const String gentleKey = 'looma.settings.gentleMode';
  static const String reduceMotionKey = 'looma.settings.reduceMotion';
  static const String aiFeaturesKey = 'looma.settings.aiFeatures';

  static Future<AppSettings> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return AppSettings(
        gentleMode: prefs.getBool(gentleKey) ?? false,
        reduceMotion: prefs.getBool(reduceMotionKey) ?? false,
        aiFeatures: prefs.getBool(aiFeaturesKey) ?? true,
        quickExitScreen: QuickExitScreen.values.firstWhere(
          (s) => s.name == prefs.getString(quickExitKey),
          orElse: () => QuickExitScreen.weather,
        ),
        weatherCity: prefs.getString(cityKey) ?? defaultCity,
      );
    } catch (_) {
      return AppSettings();
    }
  }

  bool _gentleMode;
  bool _reduceMotion;
  QuickExitScreen _quickExitScreen;
  String _weatherCity;

  QuickExitScreen get quickExitScreen => _quickExitScreen;

  /// City shown on the weather disguise.
  String get weatherCity => _weatherCity;

  Future<void> setQuickExitScreen(QuickExitScreen value) async {
    if (_quickExitScreen == value) return;
    _quickExitScreen = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(quickExitKey, value.name);
    } catch (_) {}
  }

  Future<void> setWeatherCity(String city) async {
    final value = city.trim().isEmpty ? defaultCity : city.trim();
    if (_weatherCity == value) return;
    _weatherCity = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(cityKey, value);
    } catch (_) {}
  }

  /// Hides numbers (replies, "me too", how many new discussions), so
  /// nothing feels like a popularity contest.
  bool get gentleMode => _gentleMode;

  /// Turns animations off in the app even if the phone setting is off.
  bool get reduceMotion => _reduceMotion;

  Future<void> setGentleMode(bool value) async {
    if (_gentleMode == value) return;
    _gentleMode = value;
    notifyListeners();
    await _save(gentleKey, value);
  }

  Future<void> setReduceMotion(bool value) async {
    if (_reduceMotion == value) return;
    _reduceMotion = value;
    notifyListeners();
    await _save(reduceMotionKey, value);
  }

  /// "AI demo features" in Me → Settings. On by default for the demo.
  /// Use [aiOn] to decide whether to show an AI feature.
  bool get aiFeatures => _aiFeatures;
  bool _aiFeatures;

  Future<void> setAiFeatures(bool value) async {
    if (_aiFeatures == value) return;
    _aiFeatures = value;
    notifyListeners();
    await _save(aiFeaturesKey, value);
  }

  /// True when AI features may show: AiConfig.enabled (the one switch in
  /// code) AND her setting. False where no settings are provided (e.g.
  /// widget tests), so AI never appears by accident.
  static bool aiOn(BuildContext context, {bool enabled = AiConfig.enabled}) =>
      enabled &&
      (context
              .dependOnInheritedWidgetOfExactType<AppSettingsScope>()
              ?.notifier
              ?.aiFeatures ??
          false);

  Future<void> _save(String key, bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, value);
    } catch (_) {
      // Still applies for this session.
    }
  }

  /// The settings, or null where none are provided (e.g. widget tests).
  static AppSettings? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppSettingsScope>()?.notifier;

  /// True when Gentle mode is on. False where no settings are provided
  /// (e.g. in widget tests).
  static bool gentleOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<AppSettingsScope>()
          ?.notifier
          ?.gentleMode ??
      false;
}

/// Makes [AppSettings] available below it and rebuilds readers on change.
class AppSettingsScope extends InheritedNotifier<AppSettings> {
  const AppSettingsScope({
    super.key,
    required AppSettings settings,
    required super.child,
  }) : super(notifier: settings);
}
