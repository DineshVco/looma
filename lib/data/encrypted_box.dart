import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb, visibleForTesting;

import 'package:flutter/material.dart'
    show BuildContext, MediaQuery, ScaffoldMessenger, SnackBar, Text;

import '../core/security/pin_vault.dart';
import '../core/security/secure_store.dart';

/// Private data that stays ONLY on this device: the safety plan, the mood
/// log and the journal.
///
/// The JSON is encrypted with AES-256-GCM. Phones: the random key and the
/// encrypted data both live in secure storage (Android Keystore / iOS
/// Keychain "this device only"), so nothing readable is ever written to
/// disk, sent to a server or included in phone backups (Android backup is
/// switched off). If she loses or resets the phone, the data is gone too.
///
/// Web (phones only): browser storage keeps its own key next to the data,
/// so the data key is also sealed with her Looma PIN ([PinVault]) and can
/// only be opened while Looma is unlocked. The data itself is stored in the
/// same format as on the phone app.
class EncryptedBox {
  EncryptedBox(
    this._store, {
    required this.keyName,
    required this.dataName,
    this.vault,
  });

  final SecureStore _store;
  final String keyName;
  final String dataName;

  /// Web: seals the data key with her PIN. Null on phones.
  final PinVault? vault;
  final AesGcm _cipher = AesGcm.with256bits();

  /// Running in a browser (tests can pretend).
  static bool get isWeb => debugPretendWeb ?? kIsWeb;

  /// Tests set this to true to see the web version.
  @visibleForTesting
  static bool? debugPretendWeb;

  /// Not in a browser: the phone app, where the private tools always work.
  static bool get supported => !isWeb;

  /// A phone's browser: a mobile browser, or a phone-sized screen.
  /// Laptops and desktops are not.
  static bool isPhoneBrowser(BuildContext context) {
    final mobile =
        defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
    return mobile || MediaQuery.sizeOf(context).shortestSide < 600;
  }

  /// The mood log, journal and safety plan can be used here: the phone
  /// app, or a phone's browser (with a PIN, see PrivateToolGate).
  static bool availableIn(BuildContext context) =>
      !isWeb || isPhoneBrowser(context);

  /// Laptops and desktops.
  static const String webNote =
      'Available in the phone app. Browsers cannot keep it safely locked.';

  /// On every private screen on the web (phones).
  static const String webPhoneNote =
      'Saved only in this browser on this phone. If you delete Looma from '
      'your Home Screen or clear browser data, it is gone.';

  /// On a laptop or desktop browser, says why instead of opening a private
  /// tool. False where it can be used.
  static bool explainOnWeb(BuildContext context) {
    if (availableIn(context)) return false;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text(webNote)));
    return true;
  }

  Future<SecretKey> _key({required bool create}) async {
    final vault = this.vault;
    final saved = await _store.read(keyName);
    if (saved != null) {
      return SecretKey(
        vault == null ? base64Decode(saved) : await vault.open(saved),
      );
    }
    if (!create) throw StateError('No key yet.');
    // Web: refuse before making a key that could not be sealed.
    if (vault != null && !vault.unlocked) throw const VaultLockedException();
    final key = await _cipher.newSecretKey();
    final bytes = await key.extractBytes();
    await _store.write(
      keyName,
      vault == null ? base64Encode(bytes) : await vault.seal(bytes),
    );
    return key;
  }

  /// The saved JSON, or null when nothing is saved yet.
  Future<Object?> read() async {
    final data = await _store.read(dataName);
    if (data == null) return null;
    final box = SecretBox.fromConcatenation(
      base64Decode(data),
      nonceLength: _cipher.nonceLength,
      macLength: _cipher.macAlgorithm.macLength,
    );
    final clear = await _cipher.decrypt(
      box,
      secretKey: await _key(create: false),
    );
    return jsonDecode(utf8.decode(clear));
  }

  Future<void> write(Object json) async {
    final box = await _cipher.encrypt(
      utf8.encode(jsonEncode(json)),
      secretKey: await _key(create: true),
    );
    await _store.write(dataName, base64Encode(box.concatenation()));
  }

  /// Deletes the data and its key.
  Future<void> clear() async {
    await _store.delete(dataName);
    await _store.delete(keyName);
  }
}
