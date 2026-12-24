import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/state/submission.dart';
import 'package:parking_management/features/barrier/application/barrier_cubit.dart';
import 'package:parking_management/features/barrier/domain/commands/barrier_config_update.dart';
import 'package:parking_management/features/barrier/domain/commands/open_barrier_request.dart';
import 'package:parking_management/features/barrier/domain/entities/barrier.dart';
import 'package:parking_management/features/barrier/domain/entities/barrier_command.dart';

import '../../../helpers/fake_barrier_repository.dart';
import '../../../helpers/gate.dart';

const _request = OpenBarrierRequest(deviceId: 1, reason: 'Cliente sin ticket');

class _GatedRepository extends FakeBarrierRepository {
  final reads = Gate();
  final writes = Gate();
  int openCalls = 0;

  @override
  Future<List<Barrier>> list() async {
    final rows = await super.list();
    await reads.pass();
    return rows;
  }

  @override
  Future<BarrierCommand> openManually(OpenBarrierRequest request) async {
    openCalls++;
    await writes.pass();
    return super.openManually(request);
  }
}

void main() {
  late _GatedRepository repository;
  late BarrierCubit cubit;

  setUp(() async {
    repository = _GatedRepository();
    cubit = BarrierCubit(repository);
    await cubit.load();
  });

  tearDown(() => cubit.close());

  BarrierLoaded loaded() => cubit.state as BarrierLoaded;

  test('Security: a refresh never re-enables a running opening', () async {
    repository.writes.hold();
    final first = cubit.openManually(_request);
    await cubit.load();
    final second = cubit.openManually(_request);
    await pumpEventQueue();
    while (repository.writes.waiting > 0) {
      repository.writes.release();
    }
    await Future.wait([first, second]);

    expect(repository.openCalls, 1, reason: 'the barrier must open once');
  });

  test(
    'Security: the refresh after a command keeps a newer opening guarded',
    () {
      fakeAsync((async) {
        final local = _GatedRepository();
        final barrier = BarrierCubit(local);
        unawaited(barrier.load());
        async.flushMicrotasks();
        unawaited(barrier.openManually(_request));
        async.flushMicrotasks();
        local.reads.hold();
        async.elapse(const Duration(seconds: 1));
        expect(barrier.isTracking, isFalse);
        local.writes.hold();
        unawaited(barrier.openManually(_request));
        async.flushMicrotasks();
        local.reads.release();
        async.flushMicrotasks();

        final state = barrier.state as BarrierLoaded;
        expect(state.submission, isA<SubmissionInProgress>());
        unawaited(barrier.close());
      });
    },
  );

  test('Failure: a failed background refresh keeps the barriers', () {
    fakeAsync((async) {
      final local = _GatedRepository();
      final barrier = BarrierCubit(local);
      unawaited(barrier.load());
      async.flushMicrotasks();
      unawaited(barrier.openManually(_request));
      async.flushMicrotasks();
      local.listError = const NetworkFailure('offline');
      async.elapse(const Duration(seconds: 1));

      final state = barrier.state as BarrierLoaded;
      expect(state.barriers, hasLength(1));
      expect(state.tracking?.status, BarrierCommandStatus.executed);
      unawaited(barrier.close());
    });
  });

  test(
    'Failure: a failed refresh never reports the config as unsaved',
    () async {
      repository.listError = const NetworkFailure('offline');

      await cubit.saveConfig(const BarrierConfigUpdate(deviceId: 1));

      expect(repository.saved, hasLength(1));
      expect(loaded().submission, isA<SubmissionSucceeded>());
    },
  );

  test('Security: closing during an opening leaves no timer behind', () async {
    repository.writes.hold();
    final opening = cubit.openManually(_request);
    await pumpEventQueue();
    await cubit.close();
    repository.writes.release();
    await opening;

    expect(cubit.isTracking, isFalse);
  });
}
