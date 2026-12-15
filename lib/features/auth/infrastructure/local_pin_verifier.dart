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
///
/// Combined with a 6-digit PIN the verifier makes offline guessing cheap if
/// the device is lost, so wrong attempts are counted in the secure store
/// (they survive a restart) and the verifier is erased after [maxFailures]:
/// from then on unlocking requires the server, whose lockout hook bounds the
/// attempts per account.
class LocalPinVerifier {
  LocalPinVerifier(
    this._store, [
    this._hasher = const PinHasher(),
    this.maxFailures = 5,
  ]);

  final PinVerifierStore _store;
  final PinHasher _hasher;
  final int maxFailures;

  Future<void> remember(String username, String pin) async {
    final encoded = await _hasher.hashInBackground(pin);
    await _store.write(_encode(username, encoded, 0));
  }

  /// Whether a verifier is already stored for [username], so an online
  /// unlock can skip re-hashing.
  Future<bool> holds(String username) async {
    final entry = _decode(await _store.read());
    return entry != null && entry.username == _normalize(username);
  }

  /// `null` when no verifier is stored for [username] (cannot tell).
  Future<bool?> verify(String username, String pin) async {
    final entry = _decode(await _store.read());
    if (entry == null || entry.username != _normalize(username)) {
      return null;
    }
    if (entry.failures >= maxFailures) {
      // Should not happen (the verifier is erased at the limit); fail closed.
      await _store.delete();
      return false;
    }
    final matches = await _hasher.verifyInBackground(pin, entry.encoded);
    if (matches) {
      if (entry.failures > 0) {
        await _store.write(_encode(entry.username, entry.encoded, 0));
      }
      return true;
    }
    final failures = entry.failures + 1;
    if (failures >= maxFailures) {
      await _store.delete();
    } else {
      await _store.write(_encode(entry.username, entry.encoded, failures));
    }
    return false;
  }

  Future<void> forget() => _store.delete();

  static String _encode(String username, String encoded, int failures) =>
      '${_normalize(username)}\n$encoded\n$failures';

  /// Two lines (older builds) or three (with the failure counter).
  static ({String username, String encoded, int failures})? _decode(
    String? stored,
  ) {
    final lines = stored?.split('\n');
    if (lines == null || lines.length < 2) {
      return null;
    }
    final failures = lines.length >= 3 ? int.tryParse(lines[2]) ?? 0 : 0;
    return (username: lines[0], encoded: lines[1], failures: failures);
  }

  static String _normalize(String username) => username.trim().toLowerCase();
}
