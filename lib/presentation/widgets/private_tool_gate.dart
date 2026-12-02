import 'package:flutter/material.dart';

import '../../data/encrypted_box.dart';
import '../screens/lock/lock_screen.dart';
import '../screens/me/app_lock_settings_screen.dart';
import 'adaptive.dart';
import 'app_lock_gate.dart';

/// Before "How are you feeling", "My journal" or "Safety plan" opens.
///
/// - Laptop or desktop browser: the "Available in the phone app" note,
///   and nothing opens.
/// - Phone's browser: a Looma PIN is required. The first time, she is asked
///   to set one. While Looma is locked (every start, and after the App lock
///   time in the background) she types it again; that also opens the keys
///   of her private data.
/// - Phone app: as before ([confirmPin]: the journal and safety plan ask
///   for the PIN every time when App lock is on).
///
/// True if the tool may open.
class PrivateToolGate {
  PrivateToolGate._();

  static const String pinTitle = 'Set a Looma PIN first';
  static const String pinMessage =
      'On the web, your mood log, journal and safety plan are locked with a '
      '6-digit PIN. Looma asks for it every time you open the app, and after '
      'a minute away.';
  static const String pinButton = 'Set a PIN';

  static Future<bool> open(
    BuildContext context, {
    bool confirmPin = false,
  }) async {
    if (EncryptedBox.explainOnWeb(context)) return false;
    final lock = AppLockScope.maybeOf(context);

    if (!EncryptedBox.isWeb) {
      if (confirmPin && lock != null && lock.enabled) {
        return confirmWithPin(context, lock);
      }
      return true;
    }

    // A phone's browser.
    if (lock == null) return false;
    if (!lock.enabled) {
      final yes = await showConfirmDialog(
        context,
        title: pinTitle,
        message: pinMessage,
        confirmLabel: pinButton,
        cancelLabel: 'Not now',
      );
      if (!yes || !context.mounted) return false;
      final set = await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => SetPinScreen(onSet: lock.setPin)),
      );
      return set == true && lock.privateUnlocked;
    }
    if (confirmPin || !lock.privateUnlocked) {
      final ok = await confirmWithPin(context, lock);
      if (!ok) return false;
    }
    return lock.privateUnlocked;
  }
}
