import 'dart:convert';
import 'dart:math';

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
  const PinHasher({
    this.iterations = defaultIterations,
    this.cooperative = kIsWeb,
  });

  static const defaultIterations = 60000;
  static const _scheme = 'pbkdf2-sha256';
  static const _saltBytes = 16;

  /// Work done between two breaths of the event loop: below one 60 Hz frame.
  static const _slice = Duration(milliseconds: 12);

  final int iterations;

  /// Hash on this thread in short slices instead of on an isolate. The web has
  /// no isolates: there `compute` runs inline and froze the page.
  final bool cooperative;

  /// A fresh random salt per call.
  String hash(String pin) {
    final salt = _newSalt();
    return _encode(salt, _Pbkdf2(pin, salt, iterations).finish());
  }

  /// [hash] without freezing the UI: 60k HMAC rounds take seconds on a phone
  /// (much longer in debug builds).
  Future<String> hashInBackground(String pin) async {
    if (!cooperative) {
      return compute(_hashEntry, (pin, iterations));
    }
    final salt = _newSalt();
    return _encode(salt, await _inSlices(_Pbkdf2(pin, salt, iterations)));
  }

  /// [verify] without freezing the UI (see [hashInBackground]).
  Future<bool> verifyInBackground(String pin, String encoded) async {
    if (!cooperative) {
      return compute(_verifyEntry, (pin, encoded));
    }
    final stored = _decode(encoded);
    if (stored == null) {
      return false;
    }
    final derived = await _inSlices(_Pbkdf2(pin, stored.salt, stored.rounds));
    return _constantTimeEquals(derived, stored.digest);
  }

  static Future<List<int>> _inSlices(_Pbkdf2 work) async {
    while (!work.runFor(_slice)) {
      // A timer, not a microtask: frames and input run in between.
      await Future<void>.delayed(Duration.zero);
    }
    return work.finish();
  }

  static String _hashEntry((String, int) args) =>
      PinHasher(iterations: args.$2).hash(args.$1);

  static bool _verifyEntry((String, String) args) =>
      const PinHasher().verify(args.$1, args.$2);

  /// `false` for a wrong PIN or a malformed/unknown [encoded] value.
  bool verify(String pin, String encoded) {
    final stored = _decode(encoded);
    return stored != null &&
        _constantTimeEquals(
          _Pbkdf2(pin, stored.salt, stored.rounds).finish(),
          stored.digest,
        );
  }

  static List<int> _newSalt() {
    final random = Random.secure();
    return [for (var i = 0; i < _saltBytes; i++) random.nextInt(256)];
  }

  String _encode(List<int> salt, List<int> digest) => [
    _scheme,
    '$iterations',
    base64Encode(salt),
    base64Encode(digest),
  ].join(r'$');

  static ({int rounds, List<int> salt, List<int> digest})? _decode(
    String encoded,
  ) {
    final parts = encoded.split(r'$');
    final rounds = parts.length == 4 ? int.tryParse(parts[1]) : null;
    if (parts.first != _scheme || rounds == null || rounds < 1) {
      return null;
    }
    try {
      return (
        rounds: rounds,
        salt: base64Decode(parts[2]),
        digest: base64Decode(parts[3]),
      );
    } on FormatException {
      return null;
    }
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

/// One 32-byte PBKDF2 block (RFC 8018), which is all SHA-256 needs, as work
/// that can pause between rounds.
class _Pbkdf2 {
  _Pbkdf2(String pin, List<int> salt, this._rounds)
    : _hmac = Hmac(sha256, utf8.encode(pin)) {
    _block = _hmac.convert([...salt, 0, 0, 0, 1]).bytes;
    _result = List<int>.of(_block);
  }

  /// Rounds between two looks at the clock.
  static const _batch = 64;

  final Hmac _hmac;
  final int _rounds;
  late List<int> _block;
  late final List<int> _result;
  int _done = 1;

  /// Works for about [budget]; `true` once every round is done.
  bool runFor(Duration budget) {
    final watch = Stopwatch()..start();
    while (_done < _rounds && watch.elapsed < budget) {
      _advance(min(_done + _batch, _rounds));
    }
    return _done >= _rounds;
  }

  /// Runs whatever is left and returns the derived key.
  List<int> finish() {
    _advance(_rounds);
    return _result;
  }

  void _advance(int target) {
    for (; _done < target; _done++) {
      _block = _hmac.convert(_block).bytes;
      for (var j = 0; j < _result.length; j++) {
        _result[j] ^= _block[j];
      }
    }
  }
}
