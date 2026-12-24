import 'client_ref.dart';

/// Idempotency key of ONE logical attempt (a session, a merchant+session
/// pair...). Retries of the same attempt reuse the key; a different attempt,
/// or the same one after [release], gets a new key.
class AttemptKey {
  AttemptKey([this._newKey = newClientRef]);

  final String Function() _newKey;
  ({String attempt, String key})? _pending;

  /// Call it BEFORE the first request, never from a `catch`.
  String keyFor(String attempt) {
    final pending = _pending;
    if (pending != null && pending.attempt == attempt) {
      return pending.key;
    }
    final key = _newKey();
    _pending = (attempt: attempt, key: key);
    return key;
  }

  /// The attempt behind [key] finished. A late answer of an older attempt
  /// does not drop the key of the current one.
  void release(String key) {
    if (_pending?.key == key) {
      _pending = null;
    }
  }

  /// Abandons whatever attempt is pending.
  void clear() => _pending = null;
}

/// Keys of several attempts whose outcome is unknown at the same time (the
/// desk serves other cars before one of them is retried). An attempt is
/// described by everything the server checks about it, so a changed payload is
/// another attempt.
class AttemptKeys {
  AttemptKeys({
    this._newKey = newClientRef,
    this.maxAge,
    this._clock = DateTime.now,
  });

  final String Function() _newKey;
  final DateTime Function() _clock;

  /// How long a retry is still the same attempt; null when it always is.
  final Duration? maxAge;

  final _held = <String, ({String key, DateTime since})>{};

  /// Call it BEFORE the first request, never from a `catch`.
  String keyFor(String attempt) {
    final now = _clock();
    final limit = maxAge;
    if (limit != null) {
      _held.removeWhere((_, held) => now.difference(held.since) > limit);
    }
    return _held.putIfAbsent(attempt, () => (key: _newKey(), since: now)).key;
  }

  /// The outcome of [attempt] is known: the same data is a new attempt.
  void release(String attempt) => _held.remove(attempt);
}
