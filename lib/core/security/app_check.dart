import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';

import '../../data/ai/ai_config.dart';

/// Starts Firebase App Check, so only the real Looma app can use the AI.
///
/// Enforcement is OFF in the Firebase console until App Check works on the
/// iPhone web build; until then a missing or failing token changes
/// nothing. Never throws: App Check must never stop the app from starting.
///
/// - Web: reCAPTCHA v3 (needs AiConfig.recaptchaSiteKey; skipped while it
///   is empty).
/// - Android: Play Integrity; the debug provider in debug builds (the
///   emulator). The debug token is printed in the log once; add it in the
///   console under App Check → Apps → Manage debug tokens.
/// - iPhone app: App Attest (DeviceCheck on older phones); debug provider
///   in debug builds.
Future<void> startAppCheck() async {
  if (kIsWeb && AiConfig.recaptchaSiteKey.isEmpty) return;
  try {
    await _activate();
    appCheckStarted = true;
  } catch (e) {
    debugPrint('App Check did not start: $e');
  }
}

/// True once App Check has started on this device.
bool appCheckStarted = false;

/// An App Check token, or null if App Check is not started or not working
/// (for example an Android debug token not yet added in the console).
Future<String?> tryAppCheckToken() async {
  if (!appCheckStarted) return null;
  try {
    return await FirebaseAppCheck.instance.getToken().timeout(
      const Duration(seconds: 5),
    );
  } catch (e) {
    debugPrint('No App Check token: $e');
    return null;
  }
}

Future<void> _activate() => FirebaseAppCheck.instance.activate(
  webProvider: kIsWeb ? ReCaptchaV3Provider(AiConfig.recaptchaSiteKey) : null,
  androidProvider:
      kDebugMode ? AndroidProvider.debug : AndroidProvider.playIntegrity,
  appleProvider:
      kDebugMode
          ? AppleProvider.debug
          : AppleProvider.appAttestWithDeviceCheckFallback,
);
