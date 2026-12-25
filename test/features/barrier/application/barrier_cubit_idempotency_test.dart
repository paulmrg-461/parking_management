import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/state/submission.dart';
import 'package:parking_management/features/barrier/application/barrier_cubit.dart';
import 'package:parking_management/features/barrier/domain/commands/open_barrier_request.dart';
import 'package:parking_management/features/barrier/domain/entities/barrier_command.dart';

import '../../../helpers/fake_barrier_repository.dart';

const _request = OpenBarrierRequest(deviceId: 1, reason: 'Sin ticket');

/// Behaves like the RPC: a known key answers with its command as it is now.
class _KeyedRepository extends FakeBarrierRepository {
  final sentKeys = <String?>[];
  final commands = <String, BarrierCommandStatus>{};

  /// Polls of these commands wait for their gate.
  final slowPolls = <String, Completer<void>>{};

  /// The server commits, but the answer never arrives.
  bool loseAnswer = false;

  @override
  Future<BarrierCommand> openManually(OpenBarrierRequest request) async {
    if (openError case final error?) throw error;
    final key = request.idempotencyKey!;
    sentKeys.add(key);
    final replayed = commands.containsKey(key);
    commands.putIfAbsent(key, () => BarrierCommandStatus.queued);
    if (loseAnswer) throw const NetworkFailure('timeout');
    return fakeBarrierCommand(
      id: key,
      status: commands[key]!,
      replayed: replayed,
    );
  }

  @override
  Future<BarrierCommand> command(String id) async {
    if (commandError case final error?) throw error;
    commandCalls += 1;
    final status = commands[id]!;
    await slowPolls[id]?.future;
    return fakeBarrierCommand(id: id, status: status);
  }
}

void main() {
  late _KeyedRepository repository;
  late BarrierCubit cubit;

  BarrierLoaded loaded() => cubit.state as BarrierLoaded;

  void run(void Function(FakeAsync async) body) => fakeAsync((async) {
    var keys = 0;
    repository = _KeyedRepository();
    cubit = BarrierCubit(repository, newKey: () => 'key-${++keys}');
    unawaited(cubit.load());
    async.flushMicrotasks();
    body(async);
    unawaited(cubit.close());
    async.flushMicrotasks();
  });

  void open(FakeAsync async, [OpenBarrierRequest request = _request]) {
    unawaited(cubit.openManually(request));
    async.flushMicrotasks();
  }

  test('Success: a finished opening frees the same request for a new one', () {
    run((async) {
      open(async);
      repository.commands['key-1'] = BarrierCommandStatus.executed;
      async.elapse(const Duration(seconds: 1));
      open(async);

      expect(repository.sentKeys, ['key-1', 'key-2']);
      expect(loaded().tracking?.replayed, isFalse);
    });
  });

  test('Failure: a retry after a lost answer sends the same key', () {
    run((async) {
      repository.loseAnswer = true;
      open(async);
      expect(loaded().submission, isA<SubmissionFailed>());
      repository.loseAnswer = false;
      open(
        async,
        const OpenBarrierRequest(deviceId: 1, reason: ' Sin ticket '),
      );

      expect(repository.sentKeys, ['key-1', 'key-1']);
      expect(repository.commands, hasLength(1));
      expect(cubit.isTracking, isTrue);
    });
  });

  for (final status in [
    BarrierCommandStatus.executed,
    BarrierCommandStatus.expired,
    BarrierCommandStatus.rejected,
  ]) {
    test('Failure: a replayed ${status.name} command is shown, then a new '
        'request opens', () {
      run((async) {
        repository.loseAnswer = true;
        open(async);
        repository
          ..loseAnswer = false
          ..commands['key-1'] = status;
        final reads = repository.listCalls;
        open(async);

        expect(loaded().tracking?.status, status);
        expect(loaded().tracking?.replayed, isTrue);
        expect(cubit.isTracking, isFalse);
        expect(repository.listCalls, reads + 1);
        expect(cubit.unconfirmedReason(1), isNull);

        open(async);
        expect(repository.sentKeys, ['key-1', 'key-1', 'key-2']);
        expect(loaded().tracking?.status, BarrierCommandStatus.queued);
      });
    });
  }

  test('Failure: losing track of a command keeps its key for the retry', () {
    run((async) {
      open(async);
      repository.commandError = const NetworkFailure('offline');
      async.elapse(const Duration(seconds: 1));
      expect(loaded().submission, isA<SubmissionFailed>());
      repository
        ..commandError = null
        ..commands['key-1'] = BarrierCommandStatus.executed;
      open(async);

      expect(repository.commands, hasLength(1));
      expect(loaded().tracking?.status, BarrierCommandStatus.executed);
    });
  });

  test('another reason is another opening', () {
    run((async) {
      repository.loseAnswer = true;
      open(async);
      open(async, const OpenBarrierRequest(deviceId: 1, reason: 'Ambulancia'));

      expect(repository.sentKeys, ['key-1', 'key-2']);
    });
  });

  test('Security: an opening of another barrier keeps the pending key', () {
    run((async) {
      repository.loseAnswer = true;
      open(async);
      repository.loseAnswer = false;
      open(async, const OpenBarrierRequest(deviceId: 2, reason: 'Sin ticket'));
      open(async);

      expect(repository.sentKeys, ['key-1', 'key-2', 'key-1']);
    });
  });

  test('an answered opening that another barrier replaced is not held', () {
    run((async) {
      open(async);
      open(async, const OpenBarrierRequest(deviceId: 2, reason: 'Sin ticket'));
      open(async);

      expect(repository.sentKeys, ['key-1', 'key-2', 'key-3']);
    });
  });

  test('Security: a late poll of a replaced command settles nothing', () {
    run((async) {
      open(async);
      repository
        ..commands['key-1'] = BarrierCommandStatus.executed
        ..slowPolls['key-1'] = Completer<void>();
      async.elapse(const Duration(seconds: 1));
      open(async, const OpenBarrierRequest(deviceId: 2, reason: 'Ambulancia'));
      repository.slowPolls['key-1']!.complete();
      async.flushMicrotasks();

      expect(loaded().tracking?.id, 'key-2');
      expect(cubit.isTracking, isTrue);
      expect(cubit.unconfirmedReason(2), 'Ambulancia');
    });
  });

  test('Security: a double tap never replaces the key of the running one', () {
    run((async) {
      repository.loseAnswer = true;
      unawaited(cubit.openManually(_request));
      unawaited(
        cubit.openManually(
          const OpenBarrierRequest(deviceId: 1, reason: 'Ambulancia'),
        ),
      );
      async.flushMicrotasks();
      open(async);

      expect(repository.sentKeys, ['key-1', 'key-1']);
    });
  });

  test('Security: a failed opening is never sent on its own', () {
    run((async) {
      repository.loseAnswer = true;
      open(async);
      repository.loseAnswer = false;
      async.elapse(const Duration(minutes: 5));

      expect(repository.sentKeys, ['key-1']);
    });
  });

  test('the unconfirmed reason is offered per barrier until it settles', () {
    run((async) {
      expect(cubit.unconfirmedReason(1), isNull);
      repository.loseAnswer = true;
      open(async);

      expect(cubit.unconfirmedReason(1), 'Sin ticket');
      expect(cubit.unconfirmedReason(2), isNull);
    });
  });
}
