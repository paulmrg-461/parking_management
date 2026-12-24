library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_ce/hive_ce.dart';

/// At-rest encryption for the Hive boxes.
///
/// Hive stores plain files: a device backup, a rooted phone or a shared
/// workstation exposes the outbox (plates and amounts), the cached sessions,
/// the settings and the notifications. Every box goes through
/// [openEncryptedBox], which uses a 32-byte key kept in Keychain/Keystore
/// (`flutter_secure_storage`) and migrates a plain box in place the first
/// time.
///
/// Web: `flutter_secure_storage` needs a secure context. On plain HTTP (a LAN
/// demo) the key is unavailable and the box stays plain, logged once; the
/// mobile builds always encrypt.

/// Raised when a box cannot be read with the key we have (wrong key, corrupt
/// file). The box is left untouched: no silent recreation.
class HiveEncryptionError implements Exception {
  HiveEncryptionError(this.box, this.cause);

  final String box;
  final Object cause;

  @override
  String toString() => 'HiveEncryptionError($box): $cause';
}

/// The platform store cannot provide a key (insecure web origin, broken
/// keystore). The caller falls back to a plain box for this session.
class HiveKeyUnavailable implements Exception {
  const HiveKeyUnavailable(this.reason);
  final String reason;

  @override
  String toString() => 'HiveKeyUnavailable: $reason';
}

/// 32 bytes for `HiveAesCipher`.
abstract class HiveKeyProvider {
  Future<List<int>> key();
}

/// A minimal secret store so the key logic is testable without a plugin.
abstract class SecretStore {
  Future<String?> read(String key);

  Future<void> write(String key, String? value);
}

/// Keychain (iOS) / Keystore (Android) / WebCrypto-wrapped localStorage (web),
/// through the same plugin the bearer token uses.
class PlatformSecretStore implements SecretStore {
  PlatformSecretStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String? value) =>
      _storage.write(key: key, value: value);
}

class SecureStorageHiveKeyProvider implements HiveKeyProvider {
  SecureStorageHiveKeyProvider(
    SecretStore store, {
    this.keyName = 'hive_key_v1',
  }) : _store = store;

  final SecretStore _store;
  final String keyName;

  @override
  Future<List<int>> key() async {
    final String? stored;
    try {
      stored = await _store.read(keyName);
    } on Object catch (error) {
      // Insecure web origin (no crypto.subtle) or a locked keystore.
      throw HiveKeyUnavailable('$error');
    }
    if (stored != null && stored.isNotEmpty) {
      return base64Decode(stored);
    }
    final generated = Hive.generateSecureKey();
    try {
      await _store.write(keyName, base64Encode(generated));
    } on Object catch (error) {
      throw HiveKeyUnavailable('$error');
    }
    return generated;
  }
}

/// Opens (and migrates) the encrypted boxes. One instance per process,
/// configured before the first box is opened (see `injection.dart`).
class HiveVault {
  HiveVault(this._keys, {void Function(String message)? log})
    : _log = log ?? _ignoreLog;

  final HiveKeyProvider _keys;
  final void Function(String message) _log;
  bool _warnedPlain = false;

  /// Opens in progress. A second caller must join the first: Hive would answer
  /// its probe for a plain box with the encrypted one still opening, and the
  /// migration would then close and delete it under the first caller.
  final _opening = <String, Future<Object>>{};

  Future<Box<T>> open<T>(String name) async {
    if (!_opening.containsKey(name) && Hive.isBoxOpen(name)) {
      return Hive.box<T>(name);
    }
    final opening = _opening[name] ??= _open<T>(name).whenComplete(() {
      _opening.remove(name);
    });
    return await opening as Box<T>;
  }

  Future<Box<T>> _open<T>(String name) async {
    final List<int>? key;
    try {
      key = await _keys.key();
    } on HiveKeyUnavailable catch (error) {
      if (!_warnedPlain) {
        _warnedPlain = true;
        _log('hive: no key available ($error); boxes stay unencrypted');
      }
      return Hive.openBox<T>(name);
    }
    final cipher = HiveAesCipher(key);
    if (!await Hive.boxExists(name)) {
      return Hive.openBox<T>(name, encryptionCipher: cipher);
    }
    try {
      // A plain box opens without a cipher; an encrypted one throws here.
      final plain = await Hive.openBox<T>(name);
      return await _migrate<T>(name, plain, cipher);
    } on HiveError {
      try {
        return await Hive.openBox<T>(name, encryptionCipher: cipher);
      } on HiveError catch (error) {
        // Wrong key or corrupt file: never delete the data.
        throw HiveEncryptionError(name, error);
      }
    }
  }

  /// Reads every entry of the plain box into memory, replaces the file with an
  /// encrypted one and writes the entries back. Any failure rewrites the plain
  /// box before rethrowing, so a half migration never loses data.
  Future<Box<T>> _migrate<T>(
    String name,
    Box<T> plain,
    HiveAesCipher cipher,
  ) async {
    final entries = <dynamic, T>{};
    for (final key in plain.keys) {
      // A null in a typed box is corruption: fail before touching the file.
      entries[key] = plain.get(key) as T;
    }
    await plain.close();
    await Hive.deleteBoxFromDisk(name);

    Box<T> box;
    try {
      box = await Hive.openBox<T>(name, encryptionCipher: cipher);
    } on Object catch (error) {
      await _restore<T>(name, entries);
      throw HiveEncryptionError(name, error);
    }
    try {
      await _writeAll(box, entries);
      if (box.length != entries.length) {
        throw StateError('migrated ${box.length} of ${entries.length} entries');
      }
      return box;
    } on Object catch (error) {
      await box.close();
      await Hive.deleteBoxFromDisk(name);
      await _restore<T>(name, entries);
      throw HiveEncryptionError(name, error);
    }
  }

  Future<void> _restore<T>(String name, Map<dynamic, T> entries) async {
    final plain = await Hive.openBox<T>(name);
    await _writeAll(plain, entries);
    await plain.close();
  }

  Future<void> _writeAll<T>(Box<T> box, Map<dynamic, T> entries) async {
    for (final entry in entries.entries) {
      await box.put(entry.key, entry.value);
    }
  }

  static void _ignoreLog(String message) {
    if (kDebugMode) {
      debugPrint(message);
    }
  }
}

HiveVault? _vault;

/// Configures the process vault. Without a vault every box opens plain, which
/// keeps isolated tests and command-line tooling working.
void configureHiveVault(HiveVault vault) {
  _vault = vault;
}

@visibleForTesting
void resetHiveVault() {
  _vault = null;
}

/// Opens [name] through the configured vault (encrypted on a device).
Future<Box<T>> openEncryptedBox<T>(String name) {
  final vault = _vault;
  if (vault == null) {
    return Hive.openBox<T>(name);
  }
  return vault.open<T>(name);
}
