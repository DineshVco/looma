import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';

import '../../data/ai/ai_config.dart';

/// Starts Firebase App Check, so only the real Looma app can use the AI.
///
/// App Check is ENFORCED for Firebase AI Logic in the console: an AI
/// request without a valid token gets a 401. So the AI waits for this to
/// finish before its first request (see FirebaseAiService).
///
/// - Web: reCAPTCHA Enterprise (Fraud Defense), with
///   AiConfig.recaptchaSiteKey. Both web apps are registered in the console.
/// - Android: Play Integrity; the debug provider in debug builds (the
///   emulator). The debug token is printed in the log once; add it in the
///   console under App Check → Apps → Manage debug tokens.
/// - iPhone app: App Attest (DeviceCheck on older phones); debug provider
///   in debug builds.
///
/// Started once: later calls wait for the same start. If it fails, the
/// next call tries again. Never throws: App Check must never stop the app
/// from starting. True if App Check is running.
Future<bool> startAppCheck() => _starting ??= _start();

Future<bool>? _starting;

/// True once App Check has started on this device.
bool appCheckStarted = false;

Future<bool> _start() async {
  if (kIsWeb && AiConfig.recaptchaSiteKey.trim().isEmpty) return false;
  try {
    await _activate();
    appCheckStarted = true;
    return true;
  } catch (e) {
    debugPrint('App Check did not start: $e');
    _starting = null; // try again on the next AI request
    return false;
  }
}

Future<void> _activate() => FirebaseAppCheck.instance.activate(
  webProvider:
      kIsWeb ? ReCaptchaEnterpriseProvider(AiConfig.recaptchaSiteKey) : null,
  androidProvider:
      kDebugMode ? AndroidProvider.debug : AndroidProvider.playIntegrity,
  appleProvider:
      kDebugMode
          ? AppleProvider.debug
          : AppleProvider.appAttestWithDeviceCheckFallback,
);
