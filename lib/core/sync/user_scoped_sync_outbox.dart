import 'pending_mutation.dart';
import 'sync_outbox.dart';

/// Resolves the key of the signed-in user (`null` when signed out).
typedef CurrentUserKey = Future<String?> Function();

/// [SyncOutbox] decorator that ties every queued mutation to the user who
/// made it, so user B's session never replays user A's offline work.
///
/// - [enqueue] stamps [PendingMutation.userKey] with the current user.
/// - Pending entries are listed only for the current user (nothing when
///   signed out): the drain, the badge count and the logout warning all see
///   the same scoped queue. Another user's entries stay on disk and replay
///   when that user signs in again.
/// - Dead letters and conflicts stay visible to whoever is signed in: they
///   are never replayed blindly, and the operator on duty must be able to
///   review them.
///
/// Legacy entries (queued before this decorator existed, `userKey == null`)
/// are replayed by whoever is signed in, which is the behaviour those entries
/// were written under. Every new entry is stamped, so the window closes as
/// soon as the old queue drains.
class UserScopedSyncOutbox implements SyncOutbox {
  UserScopedSyncOutbox(this._inner, this._currentUser);

  final SyncOutbox _inner;
  final CurrentUserKey _currentUser;

  @override
  Future<void> enqueue(PendingMutation mutation) async {
    final user = await _user();
    await _inner.enqueue(user == null ? mutation : mutation.ownedBy(user));
  }

  @override
  Future<OutboxSnapshot> snapshot() async {
    final all = await _inner.snapshot();
    return OutboxSnapshot(
      pending: await _scoped(all.pending),
      deadLetters: all.deadLetters,
      conflicts: all.conflicts,
    );
  }

  @override
  Future<List<OutboxEntry>> listPending() async =>
      _scoped(await _inner.listPending());

  @override
  Future<List<OutboxEntry>> listDeadLetters() => _inner.listDeadLetters();

  @override
  Future<List<OutboxEntry>> listConflicts() => _inner.listConflicts();

  @override
  Future<void> settle(int key, PendingMutation expected) =>
      _inner.settle(key, expected);

  @override
  Future<void> replace(int key, PendingMutation mutation) =>
      _inner.replace(key, mutation);

  @override
  Future<void> remove(int key) => _inner.remove(key);

  @override
  Stream<void> watch() => _inner.watch();

  /// Usernames map to `<username>@parking.local`, so case and padding never
  /// identify a different user.
  Future<String?> _user() async {
    final user = (await _currentUser())?.trim().toLowerCase();
    return user == null || user.isEmpty ? null : user;
  }

  Future<List<OutboxEntry>> _scoped(List<OutboxEntry> entries) async {
    final user = await _user();
    if (user == null) {
      return const [];
    }
    return entries.where((e) => e.value.replayableBy(user)).toList();
  }
}
