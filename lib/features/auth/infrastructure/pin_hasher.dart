import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

/// PBKDF2-HMAC-SHA256 for the offline unlock verifier.
///
/// Encoded as `pbkdf2-sha256$<iterations>$<salt b64>$<hash b64>` so the
/// cost can be raised later without invalidating stored verifiers.
///
/// A 6-digit PIN has only 10^6 values: no hash makes it safe once the
/// verifier leaks. The verifier lives in secure storage (Keychain/Keystore/
/// WebCrypto); the salt and the iteration count only make a leaked copy
/// slower to brute-force, and the lock screen's attempt limit bounds online
/// guessing.
class PinHasher {
  const PinHasher({this.iterations = defaultIterations});

  static const defaultIterations = 60000;
  static const _scheme = 'pbkdf2-sha256';
  static const _saltBytes = 16;

  final int iterations;

  /// A fresh random salt per call.
  String hash(String pin) {
    final random = Random.secure();
    final salt = Uint8List.fromList([
      for (var i = 0; i < _saltBytes; i++) random.nextInt(256),
    ]);
    final digest = _derive(utf8.encode(pin), (salt, iterations));
    return [
      _scheme,
      '$iterations',
      base64Encode(salt),
      base64Encode(digest),
    ].join(r'$');
  }

  /// [hash] on a background isolate: 60k HMAC rounds would freeze the UI
  /// for seconds on a phone (much longer in debug builds). On the web
  /// `compute` runs inline, which is still correct.
  Future<String> hashInBackground(String pin) =>
      compute(_hashEntry, (pin, iterations));

  /// [verify] on a background isolate (see [hashInBackground]).
  Future<bool> verifyInBackground(String pin, String encoded) =>
      compute(_verifyEntry, (pin, encoded));

  static String _hashEntry((String, int) args) =>
      PinHasher(iterations: args.$2).hash(args.$1);

  static bool _verifyEntry((String, String) args) =>
      const PinHasher().verify(args.$1, args.$2);

  /// `false` for a wrong PIN or a malformed/unknown [encoded] value.
  bool verify(String pin, String encoded) {
    final parts = encoded.split(r'$');
    final rounds = parts.length == 4 ? int.tryParse(parts[1]) : null;
    if (parts.first != _scheme || rounds == null || rounds < 1) {
      return false;
    }
    try {
      final salt = base64Decode(parts[2]);
      final derived = _derive(utf8.encode(pin), (salt, rounds));
      return _constantTimeEquals(derived, base64Decode(parts[3]));
    } on FormatException {
      return false;
    }
  }

  /// One 32-byte PBKDF2 block (RFC 8018), which is all SHA-256 needs.
  static List<int> _derive(List<int> password, (List<int>, int) params) {
    final (salt, rounds) = params;
    final hmac = Hmac(sha256, password);
    var block = hmac.convert([...salt, 0, 0, 0, 1]).bytes;
    final result = List<int>.of(block);
    for (var i = 1; i < rounds; i++) {
      block = hmac.convert(block).bytes;
      for (var j = 0; j < result.length; j++) {
        result[j] ^= block[j];
      }
    }
    return result;
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) {
      return false;
    }
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}
