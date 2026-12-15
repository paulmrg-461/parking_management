import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/check_out/domain/entities/slot_board.dart';
import 'package:parking_management/features/reservations/application/spot_holds_cubit.dart';

import '../../../helpers/fake_reservation_repository.dart';

void main() {
  final until = DateTime(2026, 12, 15, 14, 30);
  final hold = SlotHold(plate: 'HOLD01', until: until);

  test('Success: releases the active reservation matching the hold', () async {
    final repository = FakeReservationRepository([
      sampleReservation(id: 3, plate: 'other1', reservedUntil: until),
      sampleReservation(id: 5, plate: 'hold01', reservedUntil: until),
    ]);
    final cubit = SpotHoldsCubit(repository);

    final released = await cubit.release(hold);

    expect(released, isTrue);
    expect(repository.cancelledId, 5);
    expect(cubit.state, isA<SpotHoldsReleased>());
    await cubit.close();
  });

  test('Success: falls back to the plate when the expiry differs', () async {
    final repository = FakeReservationRepository([
      sampleReservation(
        id: 8,
        plate: 'HOLD01',
        reservedUntil: until.add(const Duration(minutes: 40)),
      ),
    ]);
    final cubit = SpotHoldsCubit(repository);

    expect(await cubit.release(hold), isTrue);
    expect(repository.cancelledId, 8);
    await cubit.close();
  });

  test('Success: an expired hold releases nothing', () async {
    final repository = FakeReservationRepository([]);
    final cubit = SpotHoldsCubit(repository);

    expect(await cubit.release(hold), isTrue);
    expect(repository.cancelledId, isNull);
    expect(cubit.state, isA<SpotHoldsReleased>());
    await cubit.close();
  });

  test('Failure: a list error reports the failure and cancels nothing',
      () async {
    final repository = FakeReservationRepository([
      sampleReservation(id: 5, plate: 'HOLD01', reservedUntil: until),
    ])..listError = const NetworkFailure('offline');
    final cubit = SpotHoldsCubit(repository);

    expect(await cubit.release(hold), isFalse);
    expect(repository.cancelledId, isNull);
    expect(cubit.state, isA<SpotHoldsFailed>());
    await cubit.close();
  });

  test('Failure: a cancel error reports the failure', () async {
    final repository = FakeReservationRepository([
      sampleReservation(id: 5, plate: 'HOLD01', reservedUntil: until),
    ])..writeError = const NetworkFailure('offline');
    final cubit = SpotHoldsCubit(repository);

    expect(await cubit.release(hold), isFalse);
    expect(cubit.state, isA<SpotHoldsFailed>());
    await cubit.close();
  });

  test('Security: another plate is never cancelled', () async {
    final repository = FakeReservationRepository([
      sampleReservation(id: 9, plate: 'ZZZ999', reservedUntil: until),
    ]);
    final cubit = SpotHoldsCubit(repository);

    expect(await cubit.release(hold), isTrue);
    expect(repository.cancelledId, isNull);
    await cubit.close();
  });

  test('a second release while one is in flight is ignored', () async {
    final repository = FakeReservationRepository([
      sampleReservation(id: 5, plate: 'HOLD01', reservedUntil: until),
    ]);
    final cubit = SpotHoldsCubit(repository);
    final gate = Completer<void>();
    repository.activeGate = gate.future;

    final first = cubit.release(hold);
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state, isA<SpotHoldsBusy>());
    expect(await cubit.release(hold), isFalse);

    gate.complete();
    expect(await first, isTrue);
    expect(repository.cancelledId, 5);
    await cubit.close();
  });
}
