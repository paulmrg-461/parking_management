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
