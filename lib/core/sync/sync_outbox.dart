import 'dart:convert';
import '../storage/hive_encryption.dart';

import 'package:hive_ce/hive_ce.dart';

import 'pending_mutation.dart';

typedef OutboxEntry = MapEntry<int, PendingMutation>;

/// The whole queue split by state in a single pass (one decode per entry).
class OutboxSnapshot {
  const OutboxSnapshot({
    this.pending = const [],
    this.deadLetters = const [],
    this.conflicts = const [],
  });

  /// Partitions [entries] (oldest first) into the three queue states.
  factory OutboxSnapshot.partition(Iterable<OutboxEntry> entries) {
    final byState = <String, List<OutboxEntry>>{
      'pending': [],
      'deadLetter': [],
      'conflict': [],
    };
    for (final entry in entries) {
      byState[entry.value.state]!.add(entry);
    }
    return OutboxSnapshot(
      pending: byState['pending']!,
      deadLetters: byState['deadLetter']!,
      conflicts: byState['conflict']!,
    );
  }

  final List<OutboxEntry> pending;
  final List<OutboxEntry> deadLetters;
  final List<OutboxEntry> conflicts;
}

/// Persists mutations that could not reach the backend so `SyncService` can
/// replay them later. Entries that keep failing are parked as dead letters
/// (see [PendingMutation.deadLettered]) for the operator to resolve.
abstract class SyncOutbox {
  Future<void> enqueue(PendingMutation mutation);

  /// Pending, dead letters and conflicts read in one pass: prefer it over
  /// calling the three `list*` methods back to back.
  Future<OutboxSnapshot> snapshot();

  /// Entries still eligible for replay, oldest first, keyed by storage key.
  Future<List<OutboxEntry>> listPending();

  /// Entries parked after exhausting retries or a non-retryable rejection.
  Future<List<OutboxEntry>> listDeadLetters();

  /// Entries waiting for the operator to resolve a version conflict.
  Future<List<OutboxEntry>> listConflicts();

  /// Removes the entry at [key] only if it still holds [expected]: a coalesced
  /// edit written while the replay was in flight must survive.
  Future<void> settle(int key, PendingMutation expected);

  /// Overwrites the entry at [key] (retry metadata, dead-letter flag...).
  Future<void> replace(int key, PendingMutation mutation);

  Future<void> remove(int key);

  /// Emits whenever the queue changes (for badges / counters).
  Stream<void> watch();
}

/// JSON-in-a-`Box<String>` implementation keyed by auto-incrementing int.
/// The box is opened once and cached; decoded entries are memoized by their
/// raw JSON so a read only decodes what changed since the previous one.
class HiveSyncOutbox implements SyncOutbox {
  static const _boxName = 'sync_outbox';

  Box<String>? _cached;
  final Map<int, (String, PendingMutation?)> _decoded = {};

  Future<Box<String>> _box() async {
    final cached = _cached;
    if (cached != null && cached.isOpen) {
      return cached;
    }
    return _cached = await openEncryptedBox<String>(_boxName);
  }

  @override
  Future<void> enqueue(PendingMutation mutation) async {
    await (await _box()).add(jsonEncode(mutation.toJson()));
  }

  @override
  Future<OutboxSnapshot> snapshot() async =>
      OutboxSnapshot.partition(await _readAll());

  @override
  Future<List<OutboxEntry>> listPending() async => (await snapshot()).pending;

  @override
  Future<List<OutboxEntry>> listDeadLetters() async =>
      (await snapshot()).deadLetters;

  @override
  Future<List<OutboxEntry>> listConflicts() async =>
      (await snapshot()).conflicts;

  @override
  Future<void> settle(int key, PendingMutation expected) async {
    final box = await _box();
    final current = _decode(box.get(key));
    if (current == expected) {
      await box.delete(key);
    }
  }

  @override
  Future<void> replace(int key, PendingMutation mutation) async {
    await (await _box()).put(key, jsonEncode(mutation.toJson()));
  }

  @override
  Future<void> remove(int key) async {
    await (await _box()).delete(key);
  }

  @override
  Stream<void> watch() async* {
    final box = await _box();
    yield* box.watch().map((_) {});
  }

  Future<List<OutboxEntry>> _readAll() async {
    final box = await _box();
    final keys = box.keys.cast<int>().toList();
    _decoded.removeWhere((key, _) => !box.containsKey(key));
    final entries = <OutboxEntry>[];
    for (final key in keys) {
      final mutation = _memoized(key, box.get(key));
      if (mutation != null) {
        entries.add(MapEntry(key, mutation));
      }
    }
    return entries;
  }

  PendingMutation? _memoized(int key, String? raw) {
    final hit = _decoded[key];
    if (hit != null && hit.$1 == raw) {
      return hit.$2;
    }
    final mutation = _decode(raw);
    if (raw != null) {
      _decoded[key] = (raw, mutation);
    }
    return mutation;
  }

  /// Corrupt / unknown entries are skipped so they never block the queue.
  PendingMutation? _decode(String? raw) {
    if (raw == null) {
      return null;
    }
    try {
      return PendingMutation.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on Object {
      return null;
    }
  }
}
