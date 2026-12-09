import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'pin_hasher.dart';

/// Secure key-value slot for the PIN verifier (tests use an in-memory one).
abstract class PinVerifierStore {
  Future<String?> read();

  Future<void> write(String value);

  Future<void> delete();
}

class SecurePinVerifierStore implements PinVerifierStore {
  SecurePinVerifierStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'pin_verifier';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String value) => _storage.write(key: _key, value: value);

  @override
  Future<void> delete() => _storage.delete(key: _key);
}

/// Lets the lock screen check the PIN while offline: the last successful
/// login leaves a salted PBKDF2 verifier bound to that username. Only one
/// user is remembered (the device's current session) and it is forgotten on
/// sign-out.
class LocalPinVerifier {
  LocalPinVerifier(this._store, [this._hasher = const PinHasher()]);

  final PinVerifierStore _store;
  final PinHasher _hasher;

  Future<void> remember(String username, String pin) async {
    final encoded = await _hasher.hashInBackground(pin);
    await _store.write('${_normalize(username)}\n$encoded');
  }

  /// Whether a verifier is already stored for [username], so an online
  /// unlock can skip re-hashing.
  Future<bool> holds(String username) async {
    final lines = (await _store.read())?.split('\n');
    return lines != null &&
        lines.length == 2 &&
        lines.first == _normalize(username);
  }

  /// `null` when no verifier is stored for [username] (cannot tell).
  Future<bool?> verify(String username, String pin) async {
    final stored = await _store.read();
    final lines = stored?.split('\n');
    if (lines == null || lines.length != 2) {
      return null;
    }
    if (lines.first != _normalize(username)) {
      return null;
    }
    return _hasher.verifyInBackground(pin, lines.last);
  }

  Future<void> forget() => _store.delete();

  static String _normalize(String username) => username.trim().toLowerCase();
}
