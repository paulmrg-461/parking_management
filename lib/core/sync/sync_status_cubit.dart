import 'dart:async';

import 'package:equatable/equatable.dart';

import 'conflict/conflict_resolution.dart';
import 'pending_mutation.dart';
import 'sync_outbox.dart';
import '../state/resilient_cubit.dart';

typedef DeadLetterDiscarder = Future<void> Function(int key);
typedef DeadLetterRetrier = Future<void> Function(int key);
typedef ConflictResolver = Future<void> Function(
  int key,
  ConflictResolution resolution,
);

class SyncStatus extends Equatable {
  const SyncStatus({
    this.pendingCount = 0,
    this.pendingCharges = 0,
    this.deadLetters = const [],
    this.conflicts = const [],
  });

  final int pendingCount;

  /// The check-outs among them: money that no shift has yet.
  final int pendingCharges;
  final List<OutboxEntry> deadLetters;

  /// Entries parked for the operator after a version conflict.
  final List<OutboxEntry> conflicts;

  bool get hasWork =>
      pendingCount > 0 || deadLetters.isNotEmpty || conflicts.isNotEmpty;

  int get total => pendingCount + deadLetters.length + conflicts.length;

  @override
  List<Object?> get props => [pendingCount, pendingCharges, deadLetters, conflicts];
}

/// Exposes the outbox size (pending + dead letters) for the `SyncBadge`
/// and lets the operator discard a dead letter.
class SyncStatusCubit extends ResilientCubit<SyncStatus> {
  SyncStatusCubit(
    this._outbox,
    this._discard, [
    this._flush,
    this._resolve,
    this._retry,
  ]) : super(const SyncStatus()) {
    _subscription = _outbox.watch().listen((_) => _reload());
  }

  final SyncOutbox _outbox;
  final DeadLetterDiscarder _discard;
  final Future<void> Function()? _flush;
  final ConflictResolver? _resolve;
  final DeadLetterRetrier? _retry;
  late final StreamSubscription<void> _subscription;
  Future<void>? _loading;
  bool _stale = false;

  /// One outbox read per call (pending, dead letters and conflicts are
  /// partitioned in a single pass).
  Future<void> load() async {
    final queue = await _outbox.snapshot();
    if (!isClosed) {
      emit(
        SyncStatus(
          pendingCount: queue.pending.length,
          pendingCharges: queue.pending
              .where((e) => e.value.entityType == MutationEntity.checkOut)
              .length,
          deadLetters: queue.deadLetters,
          conflicts: queue.conflicts,
        ),
      );
    }
  }

  /// Coalesces a burst of outbox events (a drain writes once per entry):
  /// while a read is running, further events collapse into one trailing
  /// read instead of one full read each.
  Future<void> _reload() {
    if (_loading != null) {
      _stale = true;
      return _loading!;
    }
    return _loading = _loadUntilFresh().whenComplete(() => _loading = null);
  }

  Future<void> _loadUntilFresh() async {
    do {
      _stale = false;
      await load();
    } while (_stale && !isClosed);
  }

  /// Applies the operator's choice to a parked conflict and reloads.
  Future<void> resolve(int key, ConflictResolution resolution) async {
    await _resolve?.call(key, resolution);
    await load();
  }

  Future<void> discard(int key) async {
    await _discard(key);
    await load();
  }

  /// Puts a dead letter back in the queue (stamped with the current user).
  Future<void> retry(int key) async {
    await _retry?.call(key);
    await load();
  }

  /// Manual "retry now" for a queue that is waiting on a backoff timer or a
  /// login that already happened.
  Future<void> syncNow() async {
    await _flush?.call();
    await load();
  }

  @override
  Future<void> close() async {
    await _subscription.cancel();
    return super.close();
  }
}
