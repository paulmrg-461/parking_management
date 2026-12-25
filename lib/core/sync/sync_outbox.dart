import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:hive_ce/hive_ce.dart';

import '../storage/hive_encryption.dart';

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
///
/// A box that cannot be read (its key is gone) is never deleted: the queue goes
/// on in the next one of [_boxNames], and what is there moves back when an
/// earlier box opens again.
///
/// Two tabs of a browser share the box and each one counts its keys alone, so a
/// plain `add` in both gives the same key and one write replaces the other. With
/// [sharedByTabs] the keys leave random gaps; they still grow (FIFO).
class HiveSyncOutbox implements SyncOutbox {
  HiveSyncOutbox({
    this.sharedByTabs = kIsWeb,
    this.onUnreadable,
    Random? random,
  })
    : _random = random ?? Random();

  static const _boxNames = [
    'sync_outbox',
    'sync_outbox_recovery',
    'sync_outbox_recovery_2',
  ];
  static const _maxGap = 1 << 16;
  static const _maxKey = 0xFFFFFFFF;

  final bool sharedByTabs;

  /// Told once about each entry that cannot be read, without its content. The
  /// entry stays in the box and never blocks the others.
  final void Function(Object error)? onUnreadable;
  final Random _random;
  final _changes = StreamController<void>.broadcast();

  Box<String>? _cached;
  Future<Box<String>>? _opening;
  int _lastKey = -1;
  final Map<int, (String, PendingMutation?)> _decoded = {};

  Future<Box<String>> _box() async {
    final cached = _cached;
    if (cached != null && cached.isOpen) {
      return cached;
    }
    return _opening ??= _open().whenComplete(() => _opening = null);
  }

  Future<Box<String>> _open() async {
    for (final (index, name) in _boxNames.indexed) {
      try {
        final box = await openEncryptedBox<String>(name);
        _decoded.clear();
        for (final later in _boxNames.skip(index + 1)) {
          await _bringBack(later, box);
        }
        return _cached = box;
      } on HiveEncryptionError {
        if (name == _boxNames.last) {
          rethrow;
        }
      }
    }
    throw StateError('unreachable');
  }

  /// Moves the entries of [name] to [target]. Stopping half way repeats an entry
  /// at worst, which its `client_ref` or version makes harmless.
  Future<void> _bringBack(String name, Box<String> target) async {
    try {
      if (!kIsWeb && !await Hive.boxExists(name)) {
        return;
      }
      final box = await openEncryptedBox<String>(name);
      for (final key in box.keys.toList()) {
        await target.put(_nextKey(target), box.get(key)!);
        await box.delete(key);
      }
      await box.close();
    } on Object catch (_) {
      // It stays where it is until the next start; the main queue goes on.
    }
  }

  int _nextKey(Box<String> box) {
    final stored = box.isEmpty ? -1 : box.keys.last as int;
    final last = max(_lastKey, stored);
    final gap = sharedByTabs && last < _maxKey - _maxGap
        ? 1 + _random.nextInt(_maxGap)
        : 1;
    return _lastKey = last + gap;
  }

  /// A write that fails half way (full disk) leaves a torn record, and the next
  /// start would drop everything written after it. Closing the box makes the
  /// next use open it again, which cuts the torn record off first.
  Future<void> _write(Future<void> Function(Box<String> box) action) async {
    final box = await _box();
    try {
      await action(box);
    } on Object {
      await box.close().catchError((Object _) {});
      rethrow;
    }
    _changes.add(null);
  }

  @override
  Future<void> enqueue(PendingMutation mutation) =>
      _write((box) => box.put(_nextKey(box), jsonEncode(mutation.toJson())));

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
    if (_decode(box.get(key)) == expected) {
      await remove(key);
    }
  }

  @override
  Future<void> replace(int key, PendingMutation mutation) =>
      _write((box) => box.put(key, jsonEncode(mutation.toJson())));

  @override
  Future<void> remove(int key) => _write((box) => box.delete(key));

  /// Its own stream: the one of a box ends when the box is closed.
  @override
  Stream<void> watch() => _changes.stream;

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
      if (mutation == null) {
        onUnreadable?.call(StateError('Queued entry $key cannot be read'));
      }
    }
    return mutation;
  }

  /// Null for a corrupt or unknown entry (see [onUnreadable]).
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
