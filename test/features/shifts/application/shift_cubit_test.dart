import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/state/submission.dart';
import 'package:parking_management/features/shifts/application/shift_cubit.dart';

import '../../../helpers/fake_shift_repository.dart';

void main() {
  test('Success: opens a shift and exposes its totals', () async {
    final repository = FakeShiftRepository();
    final cubit = ShiftCubit(repository);
    addTearDown(cubit.close);
    await cubit.load();

    await cubit.open(20000);

    expect(cubit.state.current, isNotNull);
    expect(cubit.state.current?.openingFloat, 20000);
    expect(cubit.state.current?.expectedCash, 25000);
    expect(cubit.state.lastAction, ShiftAction.opened);
    expect(cubit.state.submission, isA<SubmissionSucceeded>());
  });

  test('Failure: a rejected opening reports a failed submission', () async {
    final repository = FakeShiftRepository()
      ..error = const ValidationFailure('Shift already open');
    final cubit = ShiftCubit(repository);
    addTearDown(cubit.close);

    await cubit.open(10000);

    expect(cubit.state.submission, isA<SubmissionFailed>());
    expect(cubit.state.lastAction, isNull);
    expect(cubit.state.current, isNull);
  });

  test('Success: a retried open reuses the key and opens once', () async {
    final repository = FakeShiftRepository()
      ..nextWriteError = const NetworkFailure('timeout');
    final cubit = ShiftCubit(repository);
    addTearDown(cubit.close);
    await cubit.load();

    await cubit.open(20000);
    expect(cubit.state.submission, isA<SubmissionFailed>());

    // Same logical attempt: the retry must replay, not open a second shift.
    await cubit.open(20000);
    expect(cubit.state.submission, isA<SubmissionSucceeded>());
    expect(repository.openKeys, hasLength(2));
    expect(repository.openKeys.first, isNotNull);
    expect(repository.openKeys.last, repository.openKeys.first);
  });

  test('Success: a new amount is a new attempt with a new key', () async {
    final repository = FakeShiftRepository()
      ..nextWriteError = const NetworkFailure('timeout');
    final cubit = ShiftCubit(repository);
    addTearDown(cubit.close);
    await cubit.load();

    await cubit.open(20000);
    await cubit.open(30000);

    expect(repository.openKeys, hasLength(2));
    expect(repository.openKeys.last, isNot(repository.openKeys.first));
  });

  test('Success: closing stores the lastClosed summary', () async {
    final repository = FakeShiftRepository(currentShift: sampleShift());
    final cubit = ShiftCubit(repository);
    addTearDown(cubit.close);
    await cubit.load();

    await cubit.closeShift(countedCash: 15000, notes: 'ok');

    expect(cubit.state.current, isNull);
    expect(cubit.state.lastClosed?.countedCash, 15000);
    expect(cubit.state.lastClosed?.notes, 'ok');
    expect(cubit.state.lastAction, ShiftAction.closed);
  });

  test('Failure: a backend error keeps the shift and reports it', () async {
    final repository = FakeShiftRepository(currentShift: sampleShift())
      ..error = const NetworkFailure('offline');
    final cubit = ShiftCubit(repository);
    addTearDown(cubit.close);

    await cubit.load();

    expect(cubit.state.status, ShiftStatus.failure);
    expect(cubit.state.error, isA<NetworkFailure>());
  });

  test('Success: an admin can correct a closed shift with a reason', () async {
    final repository = FakeShiftRepository(
      historyShifts: [sampleShift(closed: true, countedCash: 15000)],
    );
    final cubit = ShiftCubit(repository);
    addTearDown(cubit.close);

    await cubit.adjust(shiftId: 1, countedCash: 13900, reason: 'correccion');

    expect(cubit.state.history.single.countedCash, 13900);
    expect(cubit.state.history.single.notes, 'correccion');
  });

  test('Security: only admins load the shift history', () async {
    final repository = FakeShiftRepository(
      historyShifts: [sampleShift(closed: true)],
    );
    final cubit = ShiftCubit(repository);
    addTearDown(cubit.close);

    await cubit.load();
    expect(cubit.state.history, isEmpty);

    await cubit.load(admin: true);
    expect(cubit.state.history, hasLength(1));
  });

  test('Success: the admin history filter is sent to the repository', () async {
    final repository = FakeShiftRepository(
      historyShifts: [sampleShift(closed: true, countedCash: 15000)],
    );
    final cubit = ShiftCubit(repository);
    addTearDown(cubit.close);
    final from = DateTime(2026, 1, 1);
    final to = DateTime(2026, 1, 31);

    await cubit.load(admin: true, historyFrom: from, historyTo: to);

    expect(repository.lastHistoryFrom, from);
    expect(repository.lastHistoryTo, to);
    expect(cubit.state.historyFrom, from);

    await cubit.load(admin: true, clearHistoryRange: true);

    expect(repository.lastHistoryFrom, isNull);
    expect(cubit.state.historyFrom, isNull);
  });

  test('Success: current and history load in parallel', () async {
    final gate = Completer<void>();
    final repository = FakeShiftRepository(
      historyShifts: [sampleShift(closed: true)],
    )..currentGate = gate.future;
    final cubit = ShiftCubit(repository);
    addTearDown(cubit.close);

    final pending = cubit.load(admin: true);
    await pumpEventQueue();

    expect(repository.historyCalls, 1);
    gate.complete();
    await pending;
    expect(cubit.state.history, hasLength(1));
  });

  group('money writes are idempotent per logical attempt', () {
    Future<ShiftCubit> openCubit(FakeShiftRepository repository) async {
      final cubit = ShiftCubit(repository);
      addTearDown(cubit.close);
      await cubit.load();
      return cubit;
    }

    test('Success: a retry after a timeout reuses the same key', () async {
      final repository = FakeShiftRepository(currentShift: sampleShift())
        ..nextWriteError = const NetworkFailure('timeout');
      final cubit = await openCubit(repository);

      await cubit.addMovement(type: 'deposit', amount: 5000, reason: 'cambio');
      expect(cubit.state.submission, isA<SubmissionFailed>());
      await cubit.addMovement(type: 'deposit', amount: 5000, reason: 'cambio');

      expect(cubit.state.submission, isA<SubmissionSucceeded>());
      expect(repository.writeKeys, hasLength(2));
      expect(repository.writeKeys.first, isNotNull);
      expect(repository.writeKeys.last, repository.writeKeys.first);
    });

    test(
      'Success: the next operation after a success gets a new key',
      () async {
        final repository = FakeShiftRepository(currentShift: sampleShift());
        final cubit = await openCubit(repository);

        await cubit.addMovement(
          type: 'deposit',
          amount: 5000,
          reason: 'cambio',
        );
        await cubit.addMovement(
          type: 'deposit',
          amount: 5000,
          reason: 'cambio',
        );

        expect(repository.writeKeys.toSet(), hasLength(2));
      },
    );

    test(
      'Failure: a changed operation after an error gets a new key',
      () async {
        final repository = FakeShiftRepository(currentShift: sampleShift())
          ..nextWriteError = const NetworkFailure('timeout');
        final cubit = await openCubit(repository);

        await cubit.addMovement(
          type: 'deposit',
          amount: 5000,
          reason: 'cambio',
        );
        await cubit.addMovement(
          type: 'deposit',
          amount: 7000,
          reason: 'cambio',
        );

        expect(repository.writeKeys.toSet(), hasLength(2));
      },
    );

    test('Success: close and adjust send their attempt key', () async {
      final repository = FakeShiftRepository(currentShift: sampleShift())
        ..nextWriteError = const NetworkFailure('timeout');
      final cubit = await openCubit(repository);

      await cubit.closeShift(countedCash: 15000);
      await cubit.closeShift(countedCash: 15000);
      await cubit.adjust(shiftId: 1, countedCash: 13900, reason: 'conteo');

      final keys = repository.writeKeys;
      expect(keys, hasLength(3));
      expect(keys[1], keys[0]);
      expect(keys[2], isNot(keys[0]));
      expect(keys.every((key) => key != null && key.isNotEmpty), isTrue);
    });

    test('Security: a double submit while in progress writes once', () async {
      final gate = Completer<void>();
      final repository = FakeShiftRepository(currentShift: sampleShift());
      final cubit = await openCubit(repository);
      repository.writeGate = gate.future;

      final first = cubit.addMovement(
        type: 'withdrawal',
        amount: 2000,
        reason: 'pago',
      );
      await pumpEventQueue();
      await cubit.addMovement(type: 'withdrawal', amount: 2000, reason: 'pago');
      await cubit.closeShift(countedCash: 1);
      gate.complete();
      await first;

      expect(repository.writeKeys, hasLength(1));
      expect(cubit.state.submission, isA<SubmissionSucceeded>());
    });
  });

  group('refresh', () {
    test('Success: reads the cash added since the last load', () async {
      final repository = FakeShiftRepository(currentShift: sampleShift());
      final cubit = ShiftCubit(repository);
      addTearDown(cubit.close);
      await cubit.load();

      repository.currentShift = sampleShift(deposits: 120000);
      await cubit.refresh();

      expect(cubit.state.current?.expectedCash, 135000);
    });

    test('Failure: an offline refresh keeps the shift on screen', () async {
      final repository = FakeShiftRepository(currentShift: sampleShift());
      final cubit = ShiftCubit(repository);
      addTearDown(cubit.close);
      await cubit.load();

      repository.error = const NetworkFailure();
      await cubit.refresh();

      expect(cubit.state.status, ShiftStatus.loaded);
      expect(cubit.state.current, isNotNull);
    });

    test('Failure: the first read reports its error', () async {
      final repository = FakeShiftRepository()..error = const NetworkFailure();
      final cubit = ShiftCubit(repository);
      addTearDown(cubit.close);

      await cubit.refresh();

      expect(cubit.state.status, ShiftStatus.failure);
    });
  });

  test(
    'Failure: a withdrawal over the cash refreshes the old figure',
    () async {
      final repository = FakeShiftRepository(
        currentShift: sampleShift(),
        historyShifts: [sampleShift(closed: true)],
      );
      final cubit = ShiftCubit(repository);
      addTearDown(cubit.close);
      await cubit.load(admin: true);
      final before = cubit.state.current!.expectedCash;

      // Another device took cash out since the page was read.
      repository
        ..currentShift = sampleShift(withdrawals: 1000)
        ..nextWriteError = const WithdrawalExceedsCashFailure(1);
      await cubit.addMovement(type: 'withdrawal', amount: before, reason: 'x');

      final submission = cubit.state.submission as SubmissionFailed;
      expect(submission.failure, const WithdrawalExceedsCashFailure(1));
      expect(cubit.state.current!.expectedCash, before - 1000);
      expect(cubit.state.history, hasLength(1));
    },
  );

  test('Failure: other refusals do not read the shift again', () async {
    final repository = FakeShiftRepository(currentShift: sampleShift());
    final cubit = ShiftCubit(repository);
    addTearDown(cubit.close);
    await cubit.load();
    final before = cubit.state.current;

    repository
      ..currentShift = sampleShift(withdrawals: 1000)
      ..nextWriteError = const ValidationFailure('x', 'NoOpenShiftError');
    await cubit.addMovement(type: 'withdrawal', amount: 1, reason: 'x');

    expect(cubit.state.current, before);
  });
}
