import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive_ce/hive_ce.dart' show HiveError;
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/network/connectivity_service.dart';
import 'package:parking_management/core/sync/mutation_replayer.dart';
import 'package:parking_management/core/sync/outbox_scheduler.dart';
import 'package:parking_management/core/sync/pending_mutation.dart';
import 'package:parking_management/core/sync/sync_service.dart';
import 'package:parking_management/core/sync/user_scoped_sync_outbox.dart';

import '../../helpers/fake_sync_outbox.dart';

class _Online implements ConnectivityService {
  @override
  Future<bool> isOnline() async => true;

  @override
  Stream<bool> get onConnectivityChanged => const Stream.empty();
}

class _Replayer extends MutationReplayer {
  _Replayer(this.entity, {this.onReplay});

  @override
  final MutationEntity entity;
  final FutureOr<void> Function(PendingMutation mutation)? onReplay;
  final replayed = <PendingMutation>[];
  final settled = <PendingMutation>[];

  @override
  Future<int?> replay(PendingMutation mutation) async {
    replayed.add(mutation);
    await onReplay?.call(mutation);
    return null;
  }

  @override
  Future<void> afterSettled(PendingMutation mutation) async =>
      settled.add(mutation);
}

/// Refuses to write the entries of [brokenIds], like a full disk.
class _FullDiskOutbox extends FakeSyncOutbox {
  _FullDiskOutbox(this.brokenIds);

  final Set<int> brokenIds;

  @override
  Future<void> replace(int key, PendingMutation mutation) =>
      brokenIds.contains(mutation.entityId)
      ? throw HiveError('No space left on device')
      : super.replace(key, mutation);

  @override
  Future<void> settle(int key, PendingMutation expected) =>
      brokenIds.contains(expected.entityId)
      ? throw HiveError('No space left on device')
      : super.settle(key, expected);
}

PendingMutation _checkOut(int session, {DateTime? nextAttemptAt}) =>
    PendingMutation(
      entityType: MutationEntity.checkOut,
      operation: MutationOperation.close,
      entityId: session,
      payloadJson: '{"client_ref":"ref-$session"}',
      enqueuedAt: DateTime.utc(2026),
      attempts: nextAttemptAt == null ? 0 : 1,
      nextAttemptAt: nextAttemptAt,
    );

PendingMutation _settings(int lotId) => PendingMutation(
  entityType: MutationEntity.settings,
  operation: MutationOperation.update,
  entityId: null,
  payloadJson: '{"name":"Lot $lotId","lot_id":$lotId}',
  enqueuedAt: DateTime.utc(2026),
);

void main() {
  final now = DateTime.utc(2026, 1, 1, 12);

  test(
    'Success: a retry date set by a wrong clock does not hold a charge',
    () async {
      final outbox = FakeSyncOutbox();
      final replayer = _Replayer(MutationEntity.checkOut);
      // Written while the device believed it was next year.
      await outbox.enqueue(_checkOut(1, nextAttemptAt: DateTime.utc(2027)));
      final service = SyncService(outbox, _Online(), [
        replayer,
      ], clock: () => now);

      await service.flush();

      expect(replayer.replayed, hasLength(1));
      expect(outbox.all, isEmpty);
    },
  );

  test('Failure: a far retry date never arms a timer of months', () {
    final delay = OutboxScheduler(() => now).nextDelay(DrainOutcome.completed, [
      _checkOut(1, nextAttemptAt: DateTime.utc(2027)),
    ]);

    expect(delay, isNull);
  });

  group('SyncService when the disk refuses a write', () {
    test('Failure: the charges behind it are still sent', () async {
      final outbox = _FullDiskOutbox({1});
      final replayer = _Replayer(
        MutationEntity.checkOut,
        onReplay: (mutation) =>
            mutation.entityId == 1 ? throw const ServerFailure('down') : null,
      );
      await outbox.enqueue(_checkOut(1));
      await outbox.enqueue(_checkOut(2));
      final service = SyncService(outbox, _Online(), [
        replayer,
      ], clock: () => now);
      addTearDown(service.dispose);

      await service.flush();

      expect(replayer.replayed.map((m) => m.entityId), [1, 2]);
      expect(outbox.all.map((m) => m.entityId), [1], reason: 'kept, not lost');
      expect(service.nextRetryIn, isNotNull, reason: 'it is tried again');
    });

    test(
      'Failure: a sent charge that cannot be settled is not rejected',
      () async {
        final outbox = _FullDiskOutbox({1});
        final replayer = _Replayer(MutationEntity.checkOut);
        await outbox.enqueue(_checkOut(1));
        final service = SyncService(outbox, _Online(), [
          replayer,
        ], clock: () => now);
        addTearDown(service.dispose);

        await service.flush();

        expect((await outbox.listPending()).single.value.lastError, isNull);
        expect(replayer.settled, isEmpty);
        expect(service.nextRetryIn, isNotNull);
      },
    );
  });

  test('Security: a drain stops when another user signs in', () async {
    var user = 'ana';
    final outbox = UserScopedSyncOutbox(FakeSyncOutbox(), () async => user);
    final replayer = _Replayer(
      MutationEntity.checkOut,
      // The change of user happens while the first charge is on its way.
      onReplay: (_) => user = 'beto',
    );
    await outbox.enqueue(_checkOut(1));
    await outbox.enqueue(_checkOut(2));
    final service = SyncService(
      outbox,
      _Online(),
      [replayer],
      clock: () => now,
      currentUser: () async => user,
    );

    await service.flush();

    expect(replayer.replayed.map((m) => m.entityId), [1]);
    user = 'ana';
    expect((await outbox.listPending()).single.value.entityId, 2);
  });

  test(
    'Success: the settings of one lot do not wait for another lot',
    () async {
      final outbox = FakeSyncOutbox();
      final replayer = _Replayer(MutationEntity.settings);
      await outbox.enqueue(
        _settings(1).asConflict(kind: 'edited', serverRow: {'version': 9}),
      );
      await outbox.enqueue(_settings(2));
      final service = SyncService(outbox, _Online(), [
        replayer,
      ], clock: () => now);

      await service.flush();

      expect(replayer.replayed.map((m) => m.lot), [2]);
    },
  );

  test(
    'Success: side files are dropped only after the entry is gone',
    () async {
      final outbox = FakeSyncOutbox();
      final replayer = _Replayer(MutationEntity.checkOut);
      await outbox.enqueue(_checkOut(1));

      await SyncService(outbox, _Online(), [replayer]).flush();

      expect(outbox.all, isEmpty);
      expect(replayer.settled, hasLength(1));
    },
  );
}
