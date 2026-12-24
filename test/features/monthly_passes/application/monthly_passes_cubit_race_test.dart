import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/state/submission.dart';
import 'package:parking_management/features/monthly_passes/application/monthly_passes_cubit.dart';
import 'package:parking_management/features/monthly_passes/domain/entities/monthly_pass.dart';

import '../../../helpers/fake_monthly_pass_repository.dart';
import '../../../helpers/fake_vehicle_repository.dart';

final _renewed = MonthlyPass(
  id: 1,
  vehicleId: 1,
  startDate: DateTime(2026, 2, 1),
  endDate: DateTime(2026, 3, 2),
  amount: 100000,
);

void main() {
  late FakeMonthlyPassRepository repository;
  late MonthlyPassesCubit cubit;

  setUp(() async {
    repository = FakeMonthlyPassRepository()..pending = [samplePayment];
    cubit = MonthlyPassesCubit(repository, FakeVehicleRepository());
    await cubit.load();
  });

  tearDown(() => cubit.close());

  MonthlyPassesLoaded loaded() => cubit.state as MonthlyPassesLoaded;

  test(
    'Security: a pull to refresh does not re-enable a running renewal',
    () async {
      final gate = Completer<void>();
      repository.writeGate = gate.future;
      final first = cubit.renew(samplePass);
      await cubit.load();
      final second = cubit.renew(samplePass);
      await pumpEventQueue();
      gate.complete();
      await Future.wait([first, second]);

      expect(repository.updateCalls, 1);
      expect(loaded().submission, isA<SubmissionSucceeded<Object?>>());
    },
  );

  test(
    'Security: a running collection keeps its key across a refresh',
    () async {
      final gate = Completer<void>();
      repository
        ..paymentGate = gate.future
        ..writeError = null;
      final first = cubit.registerPayment(samplePayment.id, 'cash');
      await cubit.load();
      await cubit.registerPayment(samplePayment.id, 'card');
      repository.writeError = const NetworkFailure('timeout');
      gate.complete();
      await first;
      repository.writeError = null;
      await cubit.registerPayment(samplePayment.id, 'cash');

      expect(repository.paymentKeys, hasLength(2));
      expect(repository.paymentKeys.toSet(), hasLength(1));
    },
  );

  test(
    'Failure: a write never undoes the list that was refreshed meanwhile',
    () async {
      final gate = Completer<void>();
      repository.writeGate = gate.future;
      final updating = cubit.renew(samplePass);
      repository.passes = [_renewed];
      await cubit.load();
      repository.listError = const NetworkFailure('offline');
      gate.complete();
      await updating;

      expect(loaded().monthlyPasses, [_renewed]);
    },
  );

  test('Failure: committed changes are shown without the refresh', () async {
    repository.listError = const NetworkFailure('offline');

    await cubit.registerPayment(samplePayment.id, 'cash');
    expect(loaded().pendingPayments, isEmpty);

    await cubit.delete(1);
    expect(loaded().monthlyPasses, isEmpty);
  });
}
