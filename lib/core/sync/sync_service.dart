import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../error/failure.dart';
import '../network/connectivity_service.dart';
import 'client_ref.dart';
import 'conflict/conflict_resolution.dart';
import 'conflict/three_way_merge.dart';
import 'mutation_replayer.dart';
import 'outbox_scheduler.dart';
import 'pending_mutation.dart';
import 'sync_outbox.dart';
import 'user_scoped_sync_outbox.dart' show CurrentUserKey;

/// Drains the [SyncOutbox] once connectivity is available.
///
/// Policy per entry:
/// - success → removed
/// - [ServerFailure] (5xx/429/timeout/transient SQL) → retried with
///   exponential backoff (2^n s, capped at [maxBackoff]); never dead-lettered
///   (the server is down, the mutation is fine)
/// - unknown [Failure] → same backoff, dead-lettered after [maxAttempts]
/// - [ValidationFailure] (409/422/403/…) or unexpected error → dead-lettered
///   at once (a 403 must never stall the rest of the queue)
/// - [NetworkFailure] → drain stops, entry untouched, and a retry timer is
///   armed ([stallBackoffFor]: 15s → 30s → 60s) because a flaky link may not
///   emit a connectivity event
/// - [AuthenticationFailure] → drain stops, entry untouched, no timer: the
///   next login or manual retry flushes again
///
/// Causal order: entries of one aggregate (entity type + id) replay FIFO. A
/// later entry is skipped while an earlier one of the same aggregate is
/// still queued (backing off, rebased after a merge, or parked as a
/// conflict), so it can never overtake it and be dead-lettered against a
/// row state the server has not seen yet.
///
/// A device that cannot store the result of an attempt (full disk) keeps the
/// entry as it was, goes on with the next one and tries again on the stall
/// timer. A change of user stops the drain: the rest of the snapshot belongs to
/// somebody whose token is no longer the one in use.
///
/// A dead letter never blocks the queue: the loop continues with the next
/// entry. Concurrent [flush] calls share a single in-flight drain; a call
/// that joins one asks for another pass, so entries queued after the drain
/// took its snapshot are still sent before the returned future completes.
class SyncService {
  SyncService(
    this._outbox,
    this._connectivity,
    List<MutationReplayer> replayers, {
    DateTime Function()? clock,
    this._currentUser,
  }) : _replayers = {for (final r in replayers) r.entity: r},
       _clock = clock ?? DateTime.now,
       _scheduler = OutboxScheduler(clock);

  static const maxAttempts = 5;

  /// Automatic merge rounds per entry; the next conflict is parked for the
  /// operator instead of looping.
  static const maxMergeRounds = 3;
  static const maxBackoff = OutboxScheduler.maxBackoff;
  static const stallBase = OutboxScheduler.stallBase;
  static const maxStallBackoff = OutboxScheduler.maxStallBackoff;
  static const _idempotent = {MutationEntity.checkIn, MutationEntity.checkOut};

  final SyncOutbox _outbox;
  final ConnectivityService _connectivity;
  final Map<MutationEntity, MutationReplayer> _replayers;
  final DateTime Function() _clock;

  /// Who is signed in, to stop a drain when that changes. Null skips the check.
  final CurrentUserKey? _currentUser;
  final OutboxScheduler _scheduler;
  StreamSubscription<bool>? _subscription;
  Timer? _retryTimer;
  Future<void>? _inFlight;
  bool _rerun = false;

  /// An attempt of this drain could not be written down.
  bool _unstored = false;
  Duration? _retryDelay;
  final Map<int, int> _mergeRounds = {};

  /// Delay of the armed retry timer, `null` when none is armed.
  @visibleForTesting
  Duration? get nextRetryIn => _retryDelay;

  /// Flushes now and whenever the device comes back online.
  void start() {
    _subscription ??= _connectivity.onConnectivityChanged.listen((online) {
      if (online) {
        _kick();
      }
    });
    _kick();
  }

  /// Fire-and-forget flush right after a mutation is queued, so a write that
  /// failed on a flaky link is retried without waiting for an event.
  void onEnqueued() => _kick();

  Future<void> dispose() async {
    _retryTimer?.cancel();
    _retryDelay = null;
    await _subscription?.cancel();
    _subscription = null;
  }

  /// Drains the queue; joining an in-flight drain schedules one more pass.
  Future<void> flush() {
    final running = _inFlight;
    if (running != null) {
      _rerun = true;
      return running;
    }
    return _inFlight = _drainUntilSettled().whenComplete(
      () => _inFlight = null,
    );
  }

  /// Fire-and-forget flush (connectivity events, retry timer): errors are
  /// dropped here, entries stay queued for the next trigger.
  void _kick() => flush().ignore();

  /// Drops a dead letter after letting its replayer clean up side files.
  Future<void> discard(int key) async {
    for (final entry in await _outbox.listDeadLetters()) {
      if (entry.key == key) {
        await _replayers[entry.value.entityType]?.discard(entry.value);
        await _outbox.remove(key);
      }
    }
  }

  /// Returns a dead letter to the pending queue (clean retry state) and
  /// flushes. A legacy entry is stamped with the current user by the
  /// user-scoped outbox.
  Future<void> retry(int key) async {
    for (final entry in await _outbox.listDeadLetters()) {
      if (entry.key == key) {
        await _outbox.replace(key, entry.value.retried());
      }
    }
    await flush();
  }

  /// 2^[attempts] seconds, capped at [maxBackoff].
  static Duration backoffFor(int attempts) {
    final seconds = pow(2, attempts).toInt();
    return Duration(seconds: min(seconds, maxBackoff.inSeconds));
  }

  /// See [OutboxScheduler.stallBackoffFor].
  static Duration stallBackoffFor(int stalls) =>
      OutboxScheduler.stallBackoffFor(stalls);

  /// Repeats the drain while [flush] calls joined it, then arms the timer.
  Future<void> _drainUntilSettled() async {
    DrainOutcome? outcome;
    do {
      _rerun = false;
      outcome = await _drain();
    } while (_rerun && outcome == DrainOutcome.completed);
    if (outcome != null) {
      await _scheduleRetry(outcome);
    }
  }

  /// `null` when offline (nothing attempted, timer left as is).
  Future<DrainOutcome?> _drain() async {
    if (!await _connectivity.isOnline()) {
      return null;
    }
    final queue = await _outbox.snapshot();
    final blocked = {
      for (final entry in queue.conflicts) ?_aggregateOf(entry.value),
    };
    _unstored = false;
    for (final entry in queue.pending) {
      if (!await _isOwnerSignedIn(entry.value)) {
        // One more pass, with the queue of whoever is signed in now.
        _rerun = true;
        return DrainOutcome.completed;
      }
      final outcome = await _visit(entry, blocked);
      if (outcome != null) {
        return outcome;
      }
    }
    return _unstored ? DrainOutcome.networkStall : DrainOutcome.completed;
  }

  /// Whether the entry may go out with the token in use right now.
  Future<bool> _isOwnerSignedIn(PendingMutation mutation) async {
    final read = _currentUser;
    if (read == null) {
      return true;
    }
    final user = await read();
    return user != null && mutation.replayableBy(user.trim().toLowerCase());
  }

  /// Attempts [entry] unless its aggregate is [blocked]; returns the outcome
  /// that stops the drain, if any.
  Future<DrainOutcome?> _visit(OutboxEntry entry, Set<String> blocked) async {
    final aggregate = _aggregateOf(entry.value);
    if (blocked.contains(aggregate)) {
      return null;
    }
    final step = _isDue(entry.value)
        ? await _attemptStored(entry)
        : _Step.retained;
    if (step == _Step.retained && aggregate != null) {
      blocked.add(aggregate);
    }
    return step.stop;
  }

  /// FIFO key of the row the mutation targets. Check-in creates have no id
  /// yet: each one is its own aggregate.
  static String? _aggregateOf(PendingMutation mutation) {
    final id = mutation.entityId;
    if (id == null && mutation.entityType != MutationEntity.settings) {
      return null;
    }
    // One settings row per lot.
    return id == null
        ? '${mutation.entityType.name}:lot:${mutation.lot}'
        : '${mutation.entityType.name}:$id';
  }

  /// No backoff is longer than [maxBackoff]: a later date was written while the
  /// device clock was wrong and would hold the entry for that long.
  bool _isDue(PendingMutation mutation) {
    final wait = mutation.nextAttemptAt?.difference(_clock());
    return wait == null || wait <= Duration.zero || wait > maxBackoff;
  }

  /// Only the storage can throw here: `_attempt` handles what the server says.
  Future<_Step> _attemptStored(OutboxEntry entry) async {
    try {
      return await _attempt(await _withKey(entry));
    } on Object {
      _unstored = true;
      return _Step.retained;
    }
  }

  Future<_Step> _attempt(OutboxEntry entry) async {
    try {
      await _replay(entry.value);
    } on Failure catch (failure) {
      return _onFailure(entry, failure);
    } catch (error) {
      await _park(entry, 'Unexpected error: ${error.runtimeType}');
      return _Step.done;
    }
    // Settle, not remove: an edit coalesced while the replay was in flight
    // must survive.
    await _outbox.settle(entry.key, entry.value);
    _mergeRounds.remove(entry.key);
    await _afterSettled(entry.value);
    return _Step.done;
  }

  Future<void> _afterSettled(PendingMutation mutation) async {
    try {
      await _replayers[mutation.entityType]?.afterSettled(mutation);
    } on Object {
      // The write is done: a file left behind is not a reason to send it again.
    }
  }

  Future<int?> _replay(PendingMutation mutation) {
    final replayer = _replayers[mutation.entityType];
    if (replayer == null) {
      throw StateError('No replayer for ${mutation.entityType.name}');
    }
    return replayer.replay(mutation);
  }

  Future<_Step> _onFailure(OutboxEntry entry, Failure failure) async {
    switch (failure) {
      case ServerFailure():
        await _backOff(entry, failure.message);
        return _Step.retained;
      case NetworkFailure():
        return _Step.networkStall;
      case AuthenticationFailure():
        return _Step.unauthenticated;
      case VersionConflictFailure():
        return _onConflict(entry, failure);
      case ValidationFailure():
        await _park(entry, failure.message);
        return _Step.done;
      default:
        return _retryLater(entry, failure.message);
    }
  }

  /// A settled entry is done; a rebased or parked one still holds its
  /// aggregate.
  Future<_Step> _onConflict(
    OutboxEntry entry,
    VersionConflictFailure failure,
  ) async {
    final mutation = entry.value;
    final server = failure.serverRow;

    if (mutation.operation == MutationOperation.delete) {
      if (server == null) {
        // Already gone: the intent holds.
        await _outbox.settle(entry.key, mutation);
        return _Step.done;
      }
      return _parkConflict(entry, 'edited', server);
    }

    if (server == null) {
      return _parkConflict(entry, 'deleted', null);
    }

    final plan = planMerge(
      base: mutation.decodeBaseSnapshot(),
      mine: mutation.decodePayload(),
      theirs: server,
    );
    if (plan.serverAlreadyHasMine) {
      await _adopt(mutation, server);
      await _outbox.settle(entry.key, mutation);
      return _Step.done;
    }

    final rounds = _mergeRounds[entry.key] ?? 0;
    if (plan.conflicts.isEmpty && plan.autoApply.isNotEmpty) {
      if (rounds < maxMergeRounds) {
        _mergeRounds[entry.key] = rounds + 1;
        await _outbox.replace(
          entry.key,
          mutation.rebased(
            baseVersion: (server['version'] as num?)?.toInt() ?? 0,
            payloadJson: jsonEncode(plan.autoApply),
            baseSnapshotJson: jsonEncode(server),
          ),
        );
        return _Step.retained;
      }
    }
    return _parkConflict(entry, 'edited', server);
  }

  Future<_Step> _parkConflict(
    OutboxEntry entry,
    String kind,
    Map<String, dynamic>? server,
  ) async {
    await _outbox.replace(
      entry.key,
      entry.value.asConflict(kind: kind, serverRow: server),
    );
    return _Step.retained;
  }

  Future<void> _adopt(
    PendingMutation mutation,
    Map<String, dynamic>? row,
  ) async {
    final replayer = _replayers[mutation.entityType];
    try {
      await replayer?.adoptServer(mutation, row);
    } on Object {
      // The queue is already in a good state; a cache refresh is best effort.
    }
  }

  /// Applies the operator's decision to a parked conflict.
  ///
  /// Every path either re-sends what the operator chose (rebased on the row
  /// the server has now) or adopts the server row, so nothing is dropped
  /// without an explicit choice.
  Future<void> resolve(int key, ConflictResolution resolution) async {
    final entries = await _outbox.listConflicts();
    final entry = entries
        .where((candidate) => candidate.key == key)
        .firstOrNull;
    if (entry == null) {
      return;
    }
    _mergeRounds.remove(key);
    await _applyResolution(entry, resolution);
    // Later entries of the same aggregate were waiting on this one.
    _kick();
  }

  Future<void> _applyResolution(
    OutboxEntry entry,
    ConflictResolution resolution,
  ) {
    final mutation = entry.value;
    if (mutation.conflictKind == 'deleted') {
      return _resolveDeletion(entry, resolution);
    }
    if (mutation.operation == MutationOperation.delete) {
      return _resolveDelete(entry, resolution);
    }
    return _resolveEdit(entry, resolution, mutation.decodeServerRow());
  }

  /// Mine: edit. Theirs: deleted. Only accepting the deletion is valid.
  Future<void> _resolveDeletion(
    OutboxEntry entry,
    ConflictResolution resolution,
  ) async {
    if (resolution is! AcceptDeletion) {
      throw StateError('A deleted row can only be accepted as deleted');
    }
    await _adopt(entry.value, null);
    await _outbox.remove(entry.key);
  }

  /// Mine: delete. Theirs: edited. Either keep their row or delete anyway.
  Future<void> _resolveDelete(
    OutboxEntry entry,
    ConflictResolution resolution,
  ) async {
    final mutation = entry.value;
    final server = mutation.decodeServerRow()!;
    switch (resolution) {
      case KeepTheirs():
        await _adopt(mutation, server);
        await _outbox.remove(entry.key);
      case KeepDelete():
        await _rebased(entry, mutation, server, null);
      default:
        throw StateError('A conflict on a delete cannot merge fields');
    }
  }

  /// Mine: edit. Theirs: edited (or the row is gone).
  Future<void> _resolveEdit(
    OutboxEntry entry,
    ConflictResolution resolution,
    Map<String, dynamic>? server,
  ) async {
    final mutation = entry.value;
    if (server == null) {
      return _resolveDeletion(entry, resolution);
    }
    final mine = mutation.decodePayload();
    final plan = planMerge(
      base: mutation.decodeBaseSnapshot(),
      mine: mine,
      theirs: server,
    );
    switch (resolution) {
      case KeepTheirs():
        await _adopt(mutation, server);
        await _outbox.remove(entry.key);
      case KeepMine():
        await _rebased(entry, mutation, server, {
          ...plan.autoApply,
          for (final conflict in plan.conflicts)
            conflict.field: mine[conflict.field],
        });
      case MergeFields(:final mineFields):
        final patch = {
          ...plan.autoApply,
          for (final conflict in plan.conflicts)
            if (mineFields.contains(conflict.field))
              conflict.field: mine[conflict.field],
        };
        if (patch.isEmpty) {
          await _adopt(mutation, server);
          await _outbox.remove(entry.key);
          return;
        }
        await _rebased(entry, mutation, server, patch);
      default:
        throw StateError('An edited row cannot be removed silently');
    }
  }

  /// Turns the parked entry back into a pending one on top of [server].
  Future<void> _rebased(
    OutboxEntry entry,
    PendingMutation mutation,
    Map<String, dynamic> server,
    Map<String, dynamic>? patch,
  ) async {
    await _outbox.replace(
      entry.key,
      mutation.rebased(
        baseVersion: (server['version'] as num?)?.toInt() ?? 0,
        payloadJson: patch == null ? null : jsonEncode(patch),
        baseSnapshotJson: jsonEncode(server),
      ),
    );
  }

  Future<_Step> _retryLater(OutboxEntry entry, String message) async {
    if (entry.value.attempts + 1 >= maxAttempts) {
      await _park(entry, message);
      return _Step.done;
    }
    await _backOff(entry, message);
    return _Step.retained;
  }

  Future<void> _backOff(OutboxEntry entry, String message) async {
    final next = _clock().add(backoffFor(entry.value.attempts + 1));
    await _outbox.replace(
      entry.key,
      entry.value.recordFailure(message, nextAttemptAt: next),
    );
  }

  Future<void> _park(OutboxEntry entry, String message) => _outbox.replace(
    entry.key,
    entry.value.recordFailure(message, deadLettered: true),
  );

  /// Legacy check-in/check-out entries may lack a `client_ref`; one is
  /// generated and persisted BEFORE the first replay so every retry sends
  /// the same `Idempotency-Key`.
  Future<OutboxEntry> _withKey(OutboxEntry entry) async {
    final mutation = entry.value;
    final payload = mutation.decodePayload();
    if (!_idempotent.contains(mutation.entityType) ||
        payload['client_ref'] is String) {
      return entry;
    }
    payload['client_ref'] = newClientRef();
    final keyed = mutation.withPayload(jsonEncode(payload));
    await _outbox.replace(entry.key, keyed);
    return MapEntry(entry.key, keyed);
  }

  Future<void> _scheduleRetry(DrainOutcome outcome) async {
    _retryTimer?.cancel();
    final pending = outcome == DrainOutcome.completed
        ? (await _outbox.listPending()).map((entry) => entry.value)
        : const <PendingMutation>[];
    final delay = _scheduler.nextDelay(outcome, pending);
    _retryDelay = delay;
    if (delay != null) {
      _retryTimer = Timer(delay, _kick);
    }
  }
}

/// Result of one replay attempt, from the drain's point of view.
enum _Step {
  /// Gone from the pending queue (sent, settled or dead-lettered).
  done,

  /// Still pending for its aggregate (backing off, rebased or parked).
  retained,
  networkStall,
  unauthenticated;

  /// The drain outcome when this step stops the loop.
  DrainOutcome? get stop => switch (this) {
    networkStall => DrainOutcome.networkStall,
    unauthenticated => DrainOutcome.unauthenticated,
    _ => null,
  };
}
