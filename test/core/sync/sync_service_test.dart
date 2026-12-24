import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/network/connectivity_service.dart';
import 'package:parking_management/core/network/supabase_error_mapper.dart';
import 'package:parking_management/core/sync/conflict/conflict_resolution.dart';
import 'package:parking_management/core/sync/mutation_replayer.dart';
import 'package:parking_management/core/sync/pending_mutation.dart';
import 'package:parking_management/core/sync/sync_service.dart';
import 'package:parking_management/core/sync/user_scoped_sync_outbox.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/fake_sync_outbox.dart';

class _FakeConnectivity implements ConnectivityService {
  _FakeConnectivity({this.online = true});

  bool online;
  final StreamController<bool> changes = StreamController<bool>.broadcast();

  @override
  Future<bool> isOnline() async => online;

  @override
  Stream<bool> get onConnectivityChanged => changes.stream;

  Future<void> close() => changes.close();
}

/// Scriptable replayer: pops one outcome per call (null = success).
class _FakeReplayer extends MutationReplayer {
  _FakeReplayer(this.entity, [List<Object?> outcomes = const []])
    : _outcomes = List.of(outcomes);

  @override
  final MutationEntity entity;
  final List<Object?> _outcomes;
  final List<PendingMutation> replayed = [];
  final List<PendingMutation> discarded = [];
  Completer<void>? gate;

  @override
  Future<int?> replay(PendingMutation mutation) async {
    replayed.add(mutation);
    await gate?.future;
    final outcome = _outcomes.isEmpty ? null : _outcomes.removeAt(0);
    if (outcome != null) {
      throw outcome;
    }
    return 8;
  }

  final List<Map<String, dynamic>?> adopted = [];

  @override
  Future<void> discard(PendingMutation mutation) async =>
      discarded.add(mutation);

  @override
  Future<void> adoptServer(
    PendingMutation mutation,
    Map<String, dynamic>? row,
  ) async => adopted.add(row);
}

PendingMutation _vehicleUpdate(int id) => PendingMutation(
  entityType: MutationEntity.vehicle,
  operation: MutationOperation.update,
  entityId: id,
  payloadJson: '{"color":"red"}',
  enqueuedAt: DateTime.utc(2026, 1, 1),
);

PendingMutation _versionedUpdate(
  int id, {
  int base = 7,
  Map<String, dynamic> payload = const {'color': 'blue'},
  Map<String, dynamic> baseRow = const {'color': 'red', 'brand': 'Kia'},
  MutationOperation operation = MutationOperation.update,
}) => PendingMutation(
  entityType: MutationEntity.vehicle,
  operation: operation,
  entityId: id,
  payloadJson: operation == MutationOperation.delete
      ? null
      : jsonEncode(payload),
  enqueuedAt: DateTime.utc(2026, 1, 1),
  baseVersion: base,
  baseSnapshotJson: jsonEncode(baseRow),
);

PendingMutation _checkOut({
  String payload = '{"client_exit_time":"2026-01-01T10:00:00.000"}',
}) => PendingMutation(
  entityType: MutationEntity.checkOut,
  operation: MutationOperation.close,
  entityId: 5,
  payloadJson: payload,
  enqueuedAt: DateTime.utc(2026, 1, 1),
);

class _Harness {
  _Harness({List<MutationReplayer> replayers = const [], bool online = true})
    : connectivity = _FakeConnectivity(online: online) {
    addTearDown(connectivity.close);
    service = SyncService(outbox, connectivity, replayers, clock: () => now);
  }

  final FakeSyncOutbox outbox = FakeSyncOutbox();
  final _FakeConnectivity connectivity;
  late final SyncService service;
  DateTime now = DateTime.utc(2026, 1, 1, 12);
}

void main() {
  group('SyncService legacy entries', () {
    test(
      'Security: legacy entry is dead-lettered unsent; retry replays it',
      () async {
        final inner = FakeSyncOutbox();
        final scoped = UserScopedSyncOutbox(inner, () async => 'beto');
        final vehicles = _FakeReplayer(MutationEntity.vehicle);
        final connectivity = _FakeConnectivity();
        addTearDown(connectivity.close);
        final service = SyncService(scoped, connectivity, [vehicles]);
        await inner.enqueue(_vehicleUpdate(1));

        await service.flush();

        expect(vehicles.replayed, isEmpty);
        final dead = (await scoped.listDeadLetters()).single;
        expect(dead.value.lastError, PendingMutation.legacyOwnerUnknown);

        await service.retry(dead.key);

        expect(vehicles.replayed.single.userKey, 'beto');
        expect(inner.all, isEmpty);
      },
    );
  });

  group('SyncService conflicts', () {
    test(
      'Success: a disjoint change auto-applies and rebases the entry',
      () async {
        final vehicles = _FakeReplayer(MutationEntity.vehicle, [
          VersionConflictFailure({
            'id': 1,
            'version': 9,
            'color': 'red',
            'brand': 'Kia',
          }),
        ]);
        final h = _Harness(replayers: [vehicles]);
        await h.outbox.enqueue(_versionedUpdate(1, payload: {'color': 'blue'}));

        await h.service.flush();

        final entry = h.outbox.all.single;
        expect(entry.baseVersion, 9);
        expect(entry.decodePayload(), {'color': 'blue'});
        expect(entry.needsResolution, isFalse);
        expect(vehicles.adopted, isEmpty);
      },
    );

    test('Failure: overlapping fields park the entry as a conflict', () async {
      final vehicles = _FakeReplayer(MutationEntity.vehicle, [
        VersionConflictFailure({'id': 1, 'version': 9, 'color': 'green'}),
      ]);
      final h = _Harness(replayers: [vehicles]);
      await h.outbox.enqueue(_versionedUpdate(1, payload: {'color': 'blue'}));

      await h.service.flush();

      final conflict = (await h.outbox.listConflicts()).single.value;
      expect(conflict.conflictKind, 'edited');
      expect(conflict.decodeServerRow()?['version'], 9);
      expect(await h.outbox.listPending(), isEmpty);
    });

    test(
      'Success: server already has mine removes it and adopts the row',
      () async {
        final vehicles = _FakeReplayer(MutationEntity.vehicle, [
          VersionConflictFailure({'id': 1, 'version': 9, 'color': 'blue'}),
        ]);
        final h = _Harness(replayers: [vehicles]);
        await h.outbox.enqueue(_versionedUpdate(1, payload: {'color': 'blue'}));

        await h.service.flush();

        expect(h.outbox.all, isEmpty);
        expect(vehicles.adopted.single?['version'], 9);
      },
    );

    test('Failure: updating a deleted row parks a deleted conflict', () async {
      final vehicles = _FakeReplayer(MutationEntity.vehicle, [
        const VersionConflictFailure(null),
      ]);
      final h = _Harness(replayers: [vehicles]);
      await h.outbox.enqueue(_versionedUpdate(1));

      await h.service.flush();

      expect(
        (await h.outbox.listConflicts()).single.value.conflictKind,
        'deleted',
      );
    });

    test('Failure: deleting an edited row parks an edited conflict', () async {
      final vehicles = _FakeReplayer(MutationEntity.vehicle, [
        VersionConflictFailure({'id': 1, 'version': 9}),
      ]);
      final h = _Harness(replayers: [vehicles]);
      await h.outbox.enqueue(
        _versionedUpdate(1, operation: MutationOperation.delete),
      );

      await h.service.flush();

      expect(
        (await h.outbox.listConflicts()).single.value.conflictKind,
        'edited',
      );
    });

    test(
      'Security: a parked conflict is never replayed by a later drain',
      () async {
        final vehicles = _FakeReplayer(MutationEntity.vehicle, [
          VersionConflictFailure({'id': 1, 'version': 9, 'color': 'green'}),
        ]);
        final h = _Harness(replayers: [vehicles]);
        await h.outbox.enqueue(_versionedUpdate(1));

        await h.service.flush();
        await h.service.flush();

        expect(vehicles.replayed, hasLength(1));
      },
    );

    test(
      'Success: keep theirs adopts the server row and clears the queue',
      () async {
        final vehicles = _FakeReplayer(MutationEntity.vehicle, [
          VersionConflictFailure({'id': 1, 'version': 9, 'color': 'green'}),
        ]);
        final h = _Harness(replayers: [vehicles]);
        await h.outbox.enqueue(_versionedUpdate(1));
        await h.service.flush();
        final key = (await h.outbox.listConflicts()).single.key;

        await h.service.resolve(key, const KeepTheirs());

        expect(h.outbox.all, isEmpty);
        expect(vehicles.adopted.single?['color'], 'green');
      },
    );

    test(
      'Success: keep mine rebases on the server version and reloads',
      () async {
        final vehicles = _FakeReplayer(MutationEntity.vehicle, [
          VersionConflictFailure({'id': 1, 'version': 9, 'color': 'green'}),
          null,
        ]);
        final h = _Harness(replayers: [vehicles]);
        await h.outbox.enqueue(_versionedUpdate(1));
        await h.service.flush();
        final key = (await h.outbox.listConflicts()).single.key;

        await h.service.resolve(key, const KeepMine());
        await h.service.flush();

        expect(vehicles.replayed.last.baseVersion, 9);
        expect(vehicles.replayed.last.decodePayload(), {'color': 'blue'});
        expect(h.outbox.all, isEmpty);
      },
    );
  });

  group('SyncService.resolve', () {
    /// Parks a vehicle edit whose color clashes, with `brand` merging cleanly.
    Future<(_Harness, _FakeReplayer, int)> parkClash({
      Map<String, dynamic> payload = const {'color': 'blue'},
      Map<String, dynamic> baseRow = const {'color': 'red', 'brand': 'Kia'},
      Map<String, dynamic> server = const {
        'id': 1,
        'version': 9,
        'color': 'green',
        'brand': 'Kia',
      },
    }) async {
      final vehicles = _FakeReplayer(MutationEntity.vehicle, [
        VersionConflictFailure(server),
      ]);
      final h = _Harness(replayers: [vehicles]);
      await h.outbox.enqueue(
        _versionedUpdate(1, payload: payload, baseRow: baseRow),
      );
      await h.service.flush();
      return (h, vehicles, (await h.outbox.listConflicts()).single.key);
    }

    test(
      'Success: merge fields sends the auto-apply plus the chosen ones',
      () async {
        final (h, vehicles, key) = await parkClash(
          payload: const {'color': 'blue', 'brand': 'Toyota'},
        );

        await h.service.resolve(key, const MergeFields({'color'}));

        final entry = h.outbox.all.single;
        expect(entry.needsResolution, isFalse);
        expect(entry.baseVersion, 9);
        expect(entry.decodePayload(), {'brand': 'Toyota', 'color': 'blue'});
        // Flushing re-sends only the patch, not the whole row.
        vehicles.replayed.clear();
        await h.service.flush();
        expect(vehicles.replayed.single.decodePayload(), {
          'brand': 'Toyota',
          'color': 'blue',
        });
      },
    );

    test(
      'Success: merge fields keeps the server value for unchosen fields',
      () async {
        final (h, vehicles, key) = await parkClash(
          payload: const {'color': 'blue', 'brand': 'Toyota'},
        );

        await h.service.resolve(key, const MergeFields({}));

        expect(h.outbox.all.single.decodePayload(), {'brand': 'Toyota'});
        vehicles.replayed.clear();
        await h.service.flush();
        expect(vehicles.replayed.single.decodePayload(), {'brand': 'Toyota'});
      },
    );

    test(
      'Success: merge fields with nothing to send behaves as keep theirs',
      () async {
        final (h, vehicles, key) = await parkClash();

        await h.service.resolve(key, const MergeFields({}));

        expect(h.outbox.all, isEmpty);
        expect(vehicles.adopted.single?['color'], 'green');
      },
    );

    test(
      'Failure: keep mine the server changed again returns to a conflict',
      () async {
        final (h, vehicles, key) = await parkClash();
        vehicles._outcomes.add(
          VersionConflictFailure({
            'id': 1,
            'version': 10,
            'color': 'black',
            'brand': 'Kia',
          }),
        );

        await h.service.resolve(key, const KeepMine());
        await h.service.flush();

        final entry = h.outbox.all.single;
        expect(entry.needsResolution, isTrue);
        expect(entry.decodeServerRow()?['version'], 10);
      },
    );

    test(
      'Success: keep delete rebases the delete on the server version',
      () async {
        final vehicles = _FakeReplayer(MutationEntity.vehicle, [
          VersionConflictFailure({'id': 1, 'version': 9, 'color': 'green'}),
        ]);
        final h = _Harness(replayers: [vehicles]);
        await h.outbox.enqueue(
          _versionedUpdate(1, operation: MutationOperation.delete),
        );
        await h.service.flush();
        final key = (await h.outbox.listConflicts()).single.key;

        await h.service.resolve(key, const KeepDelete());

        final entry = h.outbox.all.single;
        expect(entry.needsResolution, isFalse);
        expect(entry.operation, MutationOperation.delete);
        expect(entry.baseVersion, 9);
        expect(entry.payloadJson, isNull);
      },
    );

    test('Success: accept deletion drops my edit and the cache row', () async {
      final vehicles = _FakeReplayer(MutationEntity.vehicle, [
        const VersionConflictFailure(null),
      ]);
      final h = _Harness(replayers: [vehicles]);
      await h.outbox.enqueue(_versionedUpdate(1));
      await h.service.flush();
      final parked = (await h.outbox.listConflicts()).single;
      expect(parked.value.conflictKind, 'deleted');

      await h.service.resolve(parked.key, const AcceptDeletion());

      expect(h.outbox.all, isEmpty);
      expect(vehicles.adopted.single, isNull);
    });

    test('Security: an invalid resolution for the kind throws', () async {
      final vehicles = _FakeReplayer(MutationEntity.vehicle, [
        const VersionConflictFailure(null),
      ]);
      final h = _Harness(replayers: [vehicles]);
      await h.outbox.enqueue(_versionedUpdate(1));
      await h.service.flush();
      final key = (await h.outbox.listConflicts()).single.key;

      await expectLater(
        h.service.resolve(key, const KeepMine()),
        throwsA(isA<StateError>()),
      );
      expect(h.outbox.all, isNotEmpty);
    });

    test('Security: resolving an unknown key is a no-op', () async {
      final h = _Harness(replayers: [_FakeReplayer(MutationEntity.vehicle)]);

      await h.service.resolve(999, const KeepTheirs());

      expect(h.outbox.all, isEmpty);
    });
  });

  group('SyncService.flush', () {
    test('Success: replays a pending entry and removes it', () async {
      final vehicles = _FakeReplayer(MutationEntity.vehicle);
      final h = _Harness(replayers: [vehicles]);
      await h.outbox.enqueue(_vehicleUpdate(1));

      await h.service.flush();

      expect(vehicles.replayed.single.entityId, 1);
      expect(h.outbox.all, isEmpty);
    });

    test(
      'Success: concurrent flush calls share one drain (1 replay)',
      () async {
        final vehicles = _FakeReplayer(MutationEntity.vehicle)
          ..gate = Completer<void>();
        final h = _Harness(replayers: [vehicles]);
        await h.outbox.enqueue(_vehicleUpdate(1));

        final first = h.service.flush();
        final second = h.service.flush();
        await Future<void>.delayed(Duration.zero);
        vehicles.gate!.complete();
        await Future.wait([first, second]);

        expect(vehicles.replayed, hasLength(1));
        expect(h.outbox.all, isEmpty);
      },
    );

    test('Success: does nothing when offline', () async {
      final vehicles = _FakeReplayer(MutationEntity.vehicle);
      final h = _Harness(replayers: [vehicles], online: false);
      await h.outbox.enqueue(_vehicleUpdate(1));

      await h.service.flush();

      expect(vehicles.replayed, isEmpty);
      expect(h.outbox.all, hasLength(1));
    });

    test(
      'Failure: NetworkFailure stops the drain and keeps entries untouched',
      () async {
        final vehicles = _FakeReplayer(MutationEntity.vehicle, [
          const NetworkFailure('offline'),
        ]);
        final h = _Harness(replayers: [vehicles]);
        await h.outbox.enqueue(_vehicleUpdate(1));
        await h.outbox.enqueue(_vehicleUpdate(2));

        await expectLater(h.service.flush(), completes);

        expect(vehicles.replayed, hasLength(1));
        expect(h.outbox.all, [_vehicleUpdate(1), _vehicleUpdate(2)]);
      },
    );

    test(
      'Failure: 409 dead-letters immediately and the queue continues',
      () async {
        final vehicles = _FakeReplayer(MutationEntity.vehicle, [
          const ValidationFailure('Conflict'),
        ]);
        final h = _Harness(replayers: [vehicles]);
        await h.outbox.enqueue(_vehicleUpdate(1));
        await h.outbox.enqueue(_vehicleUpdate(2));

        await h.service.flush();

        expect(vehicles.replayed.map((m) => m.entityId), [1, 2]);
        final dead = await h.outbox.listDeadLetters();
        expect(dead.single.value.entityId, 1);
        expect(dead.single.value.lastError, 'Conflict');
        expect(dead.single.value.attempts, 1);
        expect(await h.outbox.listPending(), isEmpty);
      },
    );

    test(
      'Failure: 5xx backs off 2^n s, skips until due, then retries',
      () async {
        final vehicles = _FakeReplayer(MutationEntity.vehicle, [
          const ServerFailure(),
        ]);
        final h = _Harness(replayers: [vehicles]);
        await h.outbox.enqueue(_vehicleUpdate(1));

        await h.service.flush();
        final retry = (await h.outbox.listPending()).single.value;
        expect(retry.attempts, 1);
        expect(retry.nextAttemptAt, h.now.add(const Duration(seconds: 2)));

        h.now = h.now.add(const Duration(seconds: 1));
        await h.service.flush();
        expect(vehicles.replayed, hasLength(1));

        h.now = h.now.add(const Duration(seconds: 1));
        await h.service.flush();
        expect(vehicles.replayed, hasLength(2));
        expect(h.outbox.all, isEmpty);
        await h.service.dispose();
      },
    );

    test('Failure: dead-letters after 5 unknown failures', () async {
      final vehicles = _FakeReplayer(
        MutationEntity.vehicle,
        List.filled(5, const StorageFailure()),
      );
      final h = _Harness(replayers: [vehicles]);
      await h.outbox.enqueue(_vehicleUpdate(1));

      for (var i = 0; i < 5; i++) {
        await h.service.flush();
        h.now = h.now.add(SyncService.maxBackoff);
      }

      expect(vehicles.replayed, hasLength(5));
      final dead = (await h.outbox.listDeadLetters()).single.value;
      expect(dead.attempts, 5);
      await h.service.dispose();
    });

    test(
      'Failure: ServerFailure never dead-letters, it keeps backing off',
      () async {
        final vehicles = _FakeReplayer(
          MutationEntity.vehicle,
          List.filled(7, const ServerFailure()),
        );
        final h = _Harness(replayers: [vehicles]);
        await h.outbox.enqueue(_vehicleUpdate(1));

        for (var i = 0; i < 7; i++) {
          await h.service.flush();
          h.now = h.now.add(SyncService.maxBackoff);
        }

        expect(vehicles.replayed, hasLength(7));
        expect(await h.outbox.listDeadLetters(), isEmpty);
        final pending = (await h.outbox.listPending()).single.value;
        expect(pending.attempts, 7);
        expect(h.service.nextRetryIn, isNotNull);
        await h.service.dispose();
      },
    );

    test('Failure: NetworkFailure arms a 15s → 30s → 60s retry without burning attempts', () async {
      final vehicles = _FakeReplayer(
        MutationEntity.vehicle,
        List.filled(4, const NetworkFailure('flaky')),
      );
      final h = _Harness(replayers: [vehicles]);
      await h.outbox.enqueue(_vehicleUpdate(1));

      final delays = <Duration?>[];
      for (var i = 0; i < 4; i++) {
        await h.service.flush();
        delays.add(h.service.nextRetryIn);
      }

      expect(delays, const [
        Duration(seconds: 15),
        Duration(seconds: 30),
        Duration(seconds: 60),
        Duration(seconds: 60),
      ]);
      expect((await h.outbox.listPending()).single.value.attempts, 0);
      await h.service.dispose();
    });

    test(
      'Success: a clean drain after a stall resets the network backoff',
      () async {
        final vehicles = _FakeReplayer(MutationEntity.vehicle, [
          const NetworkFailure('flaky'),
        ]);
        final h = _Harness(replayers: [vehicles]);
        await h.outbox.enqueue(_vehicleUpdate(1));

        await h.service.flush();
        await h.service.flush();

        expect(h.outbox.all, isEmpty);
        expect(h.service.nextRetryIn, isNull);
        await h.service.dispose();
      },
    );

    test(
      'Failure: AuthenticationFailure stops the drain without burning attempts',
      () async {
        final vehicles = _FakeReplayer(MutationEntity.vehicle, [
          const AuthenticationFailure('Invalid credentials'),
        ]);
        final h = _Harness(replayers: [vehicles]);
        await h.outbox.enqueue(_vehicleUpdate(1));

        await h.service.flush();

        expect((await h.outbox.listPending()).single.value.attempts, 0);
        expect(await h.outbox.listDeadLetters(), isEmpty);
      },
    );

    test('Security: a poison entry (unexpected error) is parked, not retried forever', () async {
      final vehicles = _FakeReplayer(MutationEntity.vehicle, [
        const FormatException('bad payload'),
      ]);
      final h = _Harness(replayers: [vehicles]);
      await h.outbox.enqueue(_vehicleUpdate(1));
      await h.outbox.enqueue(_vehicleUpdate(2));

      await h.service.flush();

      expect((await h.outbox.listDeadLetters()).single.value.entityId, 1);
      expect(vehicles.replayed, hasLength(2));
    });

    test(
      'Security: a key reused with another payload is parked, not retried',
      () async {
        final checkOuts = _FakeReplayer(MutationEntity.checkOut, [
          mapSupabaseError(
            const PostgrestException(
              message: 'IdempotencyKeyReusedError',
              code: 'P0001',
            ),
          ),
        ]);
        final h = _Harness(replayers: [checkOuts]);
        await h.outbox.enqueue(_checkOut());

        await h.service.flush();
        h.now = h.now.add(SyncService.maxBackoff);
        await h.service.flush();

        expect(checkOuts.replayed, hasLength(1));
        expect(
          (await h.outbox.listDeadLetters()).single.value.lastError,
          'IdempotencyKeyReusedError',
        );
        await h.service.dispose();
      },
    );

    test('Security: legacy check-out without client_ref gets one persisted, reused on retry', () async {
      final checkOuts = _FakeReplayer(MutationEntity.checkOut, [
        const ServerFailure(),
      ]);
      final h = _Harness(replayers: [checkOuts]);
      await h.outbox.enqueue(_checkOut());

      await h.service.flush();
      h.now = h.now.add(SyncService.maxBackoff);
      await h.service.flush();

      final keys = checkOuts.replayed
          .map((m) => m.decodePayload()['client_ref'] as String?)
          .toList();
      expect(keys, hasLength(2));
      expect(keys.first, isNotEmpty);
      expect(keys.first, keys.last);
      await h.service.dispose();
    });
  });

  group('SyncService lifecycle & dead letters', () {
    test(
      'Success: discard removes a dead letter and lets the replayer clean up',
      () async {
        final vehicles = _FakeReplayer(MutationEntity.vehicle, [
          const ValidationFailure('Not found'),
        ]);
        final h = _Harness(replayers: [vehicles]);
        await h.outbox.enqueue(_vehicleUpdate(1));
        await h.service.flush();
        final key = (await h.outbox.listDeadLetters()).single.key;

        await h.service.discard(key);

        expect(h.outbox.all, isEmpty);
        expect(vehicles.discarded.single.entityId, 1);
      },
    );

    test('Success: coming back online triggers a flush', () async {
      final vehicles = _FakeReplayer(MutationEntity.vehicle);
      final h = _Harness(replayers: [vehicles], online: false);
      await h.outbox.enqueue(_vehicleUpdate(1));
      h.service.start();
      await Future<void>.delayed(Duration.zero);

      h.connectivity.online = true;
      h.connectivity.changes.add(true);
      await Future<void>.delayed(Duration.zero);
      await h.service.flush();

      expect(vehicles.replayed, hasLength(1));
      await h.service.dispose();
    });

    test('Security: dispose cancels the connectivity subscription', () async {
      final h = _Harness(online: false);
      h.service.start();
      expect(h.connectivity.changes.hasListener, isTrue);

      await h.service.dispose();

      expect(h.connectivity.changes.hasListener, isFalse);
    });
  });

  group('SyncService scheduling', () {
    test(
      'Failure: an overdue entry failing on the network arms the stall delay, '
      'never a hot retry loop',
      () async {
        final vehicles = _FakeReplayer(MutationEntity.vehicle, [
          const NetworkFailure('flaky'),
        ]);
        final h = _Harness(replayers: [vehicles]);
        await h.outbox.enqueue(
          _vehicleUpdate(1).recordFailure(
            'down',
            nextAttemptAt: h.now.subtract(const Duration(minutes: 3)),
          ),
        );

        await h.service.flush();

        expect(h.service.nextRetryIn, const Duration(seconds: 15));
        await h.service.dispose();
      },
    );

    test('Security: a 401 arms no timer; only a login flushes again', () async {
      final vehicles = _FakeReplayer(MutationEntity.vehicle, [
        const AuthenticationFailure('expired'),
      ]);
      final h = _Harness(replayers: [vehicles]);
      await h.outbox.enqueue(
        _vehicleUpdate(2).recordFailure(
          'down',
          nextAttemptAt: h.now.add(const Duration(seconds: 30)),
        ),
      );
      await h.outbox.enqueue(_vehicleUpdate(1));

      await h.service.flush();

      expect(h.service.nextRetryIn, isNull);
      await h.service.dispose();
    });

    test(
      'Success: a flush joining an in-flight drain also sends entries queued '
      'after the drain started',
      () async {
        final vehicles = _FakeReplayer(MutationEntity.vehicle)
          ..gate = Completer<void>();
        final h = _Harness(replayers: [vehicles]);
        await h.outbox.enqueue(_vehicleUpdate(1));

        final first = h.service.flush();
        await Future<void>.delayed(Duration.zero);
        await h.outbox.enqueue(_vehicleUpdate(2));
        final second = h.service.flush();
        vehicles.gate!.complete();
        await Future.wait([first, second]);

        expect(vehicles.replayed.map((m) => m.entityId), [1, 2]);
        expect(h.outbox.all, isEmpty);
      },
    );
  });

  group('SyncService causal order', () {
    test('Failure: a backing-off entry holds later entries of its aggregate; '
        'other aggregates continue', () async {
      final vehicles = _FakeReplayer(MutationEntity.vehicle, [
        const ServerFailure(),
      ]);
      final h = _Harness(replayers: [vehicles]);
      await h.outbox.enqueue(_vehicleUpdate(1));
      await h.outbox.enqueue(_vehicleUpdate(1).withPayload('{"km":2}'));
      await h.outbox.enqueue(_vehicleUpdate(2));

      await h.service.flush();

      expect(vehicles.replayed.map((m) => m.entityId), [1, 2]);
      expect(await h.outbox.listDeadLetters(), isEmpty);
      expect(await h.outbox.listPending(), hasLength(2));

      h.now = h.now.add(SyncService.maxBackoff);
      await h.service.flush();

      expect(vehicles.replayed.map((m) => m.payloadJson).skip(2), [
        '{"color":"red"}',
        '{"km":2}',
      ]);
      expect(h.outbox.all, isEmpty);
      await h.service.dispose();
    });

    test(
      'Security: an entry parked as a conflict holds later edits of the row',
      () async {
        final vehicles = _FakeReplayer(MutationEntity.vehicle);
        final h = _Harness(replayers: [vehicles]);
        await h.outbox.enqueue(
          _versionedUpdate(1).asConflict(kind: 'edited', serverRow: {'id': 1}),
        );
        await h.outbox.enqueue(_vehicleUpdate(1));

        await h.service.flush();

        expect(vehicles.replayed, isEmpty);
        expect(await h.outbox.listPending(), hasLength(1));
      },
    );

    test(
      'Success: queued check-ins (no id yet) never block each other',
      () async {
        final checkIns = _FakeReplayer(MutationEntity.checkIn, [
          const ServerFailure(),
        ]);
        final h = _Harness(replayers: [checkIns]);
        PendingMutation checkIn(String ref) => PendingMutation(
          entityType: MutationEntity.checkIn,
          operation: MutationOperation.create,
          entityId: null,
          payloadJson: '{"client_ref":"$ref"}',
          enqueuedAt: DateTime.utc(2026),
        );
        await h.outbox.enqueue(checkIn('a'));
        await h.outbox.enqueue(checkIn('b'));

        await h.service.flush();

        expect(checkIns.replayed, hasLength(2));
        expect(h.outbox.all, hasLength(1));
        await h.service.dispose();
      },
    );
  });
}
