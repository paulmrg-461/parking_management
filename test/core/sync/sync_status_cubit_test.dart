import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/sync/pending_mutation.dart';
import 'package:parking_management/core/sync/sync_outbox.dart';
import 'package:parking_management/core/sync/sync_status_cubit.dart';

import '../../helpers/fake_sync_outbox.dart';

PendingMutation _mutation({bool dead = false}) => PendingMutation(
  entityType: MutationEntity.checkOut,
  operation: MutationOperation.close,
  entityId: 5,
  payloadJson: '{}',
  enqueuedAt: DateTime.utc(2026, 1, 1),
  lastError: dead ? 'Session already closed' : null,
  deadLettered: dead,
);

void main() {
  _coalescingTests();
  test(
    'Success: reports pending count and dead letters, refreshing on changes',
    () async {
      final outbox = FakeSyncOutbox();
      await outbox.enqueue(_mutation(dead: true));
      final cubit = SyncStatusCubit(outbox, outbox.remove);
      await cubit.load();
      expect(cubit.state.pendingCount, 0);
      expect(
        cubit.state.deadLetters.single.value.lastError,
        'Session already closed',
      );

      await outbox.enqueue(_mutation());
      await Future<void>.delayed(Duration.zero);

      expect(cubit.state.pendingCount, 1);
      expect(cubit.state.hasWork, isTrue);
      await cubit.close();
    },
  );

  test('Failure: discard delegates to the discarder and reloads', () async {
    final outbox = FakeSyncOutbox();
    await outbox.enqueue(_mutation(dead: true));
    final discarded = <int>[];
    final cubit = SyncStatusCubit(outbox, (key) async {
      discarded.add(key);
      await outbox.remove(key);
    });
    await cubit.load();

    await cubit.discard(cubit.state.deadLetters.single.key);

    expect(discarded, [0]);
    expect(cubit.state.deadLetters, isEmpty);
    expect(cubit.state.hasWork, isFalse);
    await cubit.close();
  });

  test('Success: syncNow drains the queue and refreshes the count', () async {
    final outbox = FakeSyncOutbox();
    await outbox.enqueue(_mutation());
    var flushed = 0;
    final cubit = SyncStatusCubit(outbox, outbox.remove, () async {
      flushed++;
      await outbox.remove(0);
    });
    await cubit.load();

    await cubit.syncNow();

    expect(flushed, 1);
    expect(cubit.state.pendingCount, 0);
    await cubit.close();
  });

  test('Security: close cancels the outbox subscription', () async {
    final outbox = FakeSyncOutbox();
    final cubit = SyncStatusCubit(outbox, outbox.remove);
    expect(outbox.hasWatchers, isTrue);

    await cubit.close();

    expect(outbox.hasWatchers, isFalse);
  });
}

/// Counts full reads so the coalescing can be asserted.
class _CountingOutbox extends FakeSyncOutbox {
  int reads = 0;

  /// Like Hive, a read yields to the event loop (disk I/O).
  @override
  Future<OutboxSnapshot> snapshot() async {
    reads++;
    await Future<void>.delayed(Duration.zero);
    return super.snapshot();
  }
}

void _coalescingTests() {
  test('Success: load reads the outbox once for all three lists', () async {
    final outbox = _CountingOutbox();
    final cubit = SyncStatusCubit(outbox, outbox.remove);
    addTearDown(cubit.close);

    await cubit.load();

    expect(outbox.reads, 1);
  });

  test(
    'Failure: a burst of outbox events collapses into one trailing read',
    () async {
      final outbox = _CountingOutbox();
      final cubit = SyncStatusCubit(outbox, outbox.remove);
      addTearDown(cubit.close);

      // A drain writes back to back, without yielding between entries.
      await Future.wait([
        for (var i = 0; i < 10; i++) outbox.enqueue(_mutation()),
      ]);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(outbox.reads, lessThanOrEqualTo(2));
      expect(cubit.state.pendingCount, 10);
    },
  );
}
