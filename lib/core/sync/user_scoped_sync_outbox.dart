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
/// have an unknown owner, so they are never replayed automatically: reading
/// the queue parks them as dead letters ([PendingMutation.legacyOwnerUnknown])
/// for manual review. Retrying one (a `replace` with a pending, unowned
/// mutation) stamps it with the current user so it can replay.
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
    final all = await _quarantineLegacy(await _inner.snapshot());
    return OutboxSnapshot(
      pending: await _scoped(all.pending),
      deadLetters: all.deadLetters,
      conflicts: all.conflicts,
    );
  }

  @override
  Future<List<OutboxEntry>> listPending() async => (await snapshot()).pending;

  @override
  Future<List<OutboxEntry>> listDeadLetters() async =>
      (await snapshot()).deadLetters;

  @override
  Future<List<OutboxEntry>> listConflicts() => _inner.listConflicts();

  @override
  Future<void> settle(int key, PendingMutation expected) =>
      _inner.settle(key, expected);

  @override
  Future<void> replace(int key, PendingMutation mutation) async {
    final user = await _user();
    final stamp = user != null && mutation.isLegacyPending;
    await _inner.replace(key, stamp ? mutation.ownedBy(user) : mutation);
  }

  @override
  Future<void> remove(int key) => _inner.remove(key);

  @override
  Stream<void> watch() => _inner.watch();

  /// Moves unowned pending entries to the dead letters, returning the
  /// snapshot as it stands afterwards.
  Future<OutboxSnapshot> _quarantineLegacy(OutboxSnapshot all) async {
    final legacy = all.pending.where((e) => e.value.isLegacyPending).toList();
    if (legacy.isEmpty) {
      return all;
    }
    for (final entry in legacy) {
      await _inner.replace(entry.key, entry.value.asLegacyDeadLetter());
    }
    return _inner.snapshot();
  }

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
