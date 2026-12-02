import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';

import 'secure_store.dart';

/// Thrown when private data is read or written while Looma is locked.
class VaultLockedException implements Exception {
  const VaultLockedException();

  @override
  String toString() => 'Locked: enter the PIN first.';
}

/// Web only: keeps the keys of the private tools (mood log, journal, safety
/// plan) locked with her Looma PIN.
///
/// Why: in a browser, "secure storage" keeps its own AES key in
/// localStorage, right next to the data, so it is not really locked. Here
/// each tool's data key is sealed with a vault key, and the vault key is
/// sealed with a key made from her PIN (PBKDF2-HMAC-SHA256, many rounds,
/// in the browser's WebCrypto). Neither the PIN nor that key is ever
/// stored. While Looma is unlocked the vault key is in memory only; when
/// Looma locks (every start, and after the App lock time in the
/// background) it is forgotten, so the data cannot be read until she types
/// her PIN again.
///
/// Phones keep their keys in the Android Keystore / iOS Keychain and do not
/// use this.
class PinVault extends ChangeNotifier {
  PinVault(this._store, {this.rounds = defaultRounds});

  final SecureStore _store;

  /// PBKDF2 rounds. Tests use a small number.
  final int rounds;

  /// OWASP's 2023 advice for PBKDF2-HMAC-SHA256. About a second on a
  /// phone's browser, once per unlock.
  static const int defaultRounds = 600000;

  static const String saltKey = 'looma.vault.salt';
  static const String sealedKey = 'looma.vault.key';

  final AesGcm _cipher = AesGcm.with256bits();

  SecretKey? _vaultKey;

  /// The vault key is in memory: private data can be read and written.
  bool get unlocked => _vaultKey != null;

  /// A vault was made on this browser (she has set a PIN here).
  Future<bool> exists() async => await _store.read(sealedKey) != null;

  Future<SecretKey> _pinKey(String pin, List<int> salt) {
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: rounds,
      bits: 256,
    );
    return pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(pin)),
      nonce: salt,
    );
  }

  Future<String> _sealWith(SecretKey key, List<int> clear) async {
    final box = await _cipher.encrypt(clear, secretKey: key);
    return base64Encode(box.concatenation());
  }

  Future<List<int>> _openWith(SecretKey key, String sealed) {
    final box = SecretBox.fromConcatenation(
      base64Decode(sealed),
      nonceLength: _cipher.nonceLength,
      macLength: _cipher.macAlgorithm.macLength,
    );
    return _cipher.decrypt(box, secretKey: key);
  }

  /// Seals the vault key with [pin] under a new salt.
  Future<void> _save(SecretKey vaultKey, String pin) async {
    final random = Random.secure();
    final salt = List<int>.generate(16, (_) => random.nextInt(256));
    final sealed = await _sealWith(
      await _pinKey(pin, salt),
      await vaultKey.extractBytes(),
    );
    await _store.write(saltKey, base64Encode(salt));
    await _store.write(sealedKey, sealed);
  }

  /// After the PIN was checked: opens the vault (or makes it the first
  /// time). True if it is now unlocked. A PIN that does not open it leaves
  /// it locked.
  Future<bool> unlock(String pin) async {
    final sealed = await _store.read(sealedKey);
    final salt = await _store.read(saltKey);
    if (sealed == null || salt == null) {
      final key = await _cipher.newSecretKey();
      await _save(key, pin);
      _vaultKey = key;
      notifyListeners();
      return true;
    }
    try {
      final bytes = await _openWith(
        await _pinKey(pin, base64Decode(salt)),
        sealed,
      );
      _vaultKey = SecretKey(bytes);
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// A new PIN: the same vault key, sealed with the new PIN. Must be
  /// unlocked (she typed her old PIN first); otherwise a new, empty vault
  /// is made.
  Future<void> changePin(String pin) async {
    final key = _vaultKey;
    if (key == null) {
      await wipe();
      await unlock(pin);
      return;
    }
    await _save(key, pin);
  }

  /// Forgets the vault key (Looma locked). The data stays, sealed.
  void lock() {
    if (_vaultKey == null) return;
    _vaultKey = null;
    notifyListeners();
  }

  /// Deletes the vault: whatever it sealed can never be read again.
  Future<void> wipe() async {
    await _store.delete(sealedKey);
    await _store.delete(saltKey);
    _vaultKey = null;
    notifyListeners();
  }

  /// Seals a data key. Throws [VaultLockedException] while locked.
  Future<String> seal(List<int> clear) async {
    final key = _vaultKey;
    if (key == null) throw const VaultLockedException();
    return _sealWith(key, clear);
  }

  /// Opens a sealed data key. Throws [VaultLockedException] while locked.
  Future<List<int>> open(String sealed) async {
    final key = _vaultKey;
    if (key == null) throw const VaultLockedException();
    return _openWith(key, sealed);
  }
}
