import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/state/submission.dart';
import 'package:parking_management/features/monthly_passes/application/monthly_passes_cubit.dart';
import 'package:parking_management/features/monthly_passes/domain/entities/monthly_pass_payment.dart';

import '../../../helpers/fake_monthly_pass_repository.dart';
import '../../../helpers/fake_stored_pass_payments.dart';
import '../../../helpers/fake_vehicle_repository.dart';

const _processed = ValidationFailure('paid', 'PaymentAlreadyProcessedError');

void main() {
  late FakeMonthlyPassRepository repository;
  late FakeStoredPassPayments stored;
  late MonthlyPassesCubit cubit;

  setUp(() async {
    repository = FakeMonthlyPassRepository()..pending = [samplePayment];
    stored = FakeStoredPassPayments();
    cubit = MonthlyPassesCubit(
      repository,
      FakeVehicleRepository(const []),
      storedPayments: stored,
    );
    addTearDown(cubit.close);
    await cubit.load();
  });

  MonthlyPassesLoaded loaded() => cubit.state as MonthlyPassesLoaded;

  Future<bool> retryWith(String method, {Failure refusal = _processed}) async {
    repository.writeError = const ValidationFailure('<html>');
    await cubit.registerPayment(7, 'cash');
    repository.writeError = refusal;
    return cubit.registerPayment(7, method);
  }

  test('Success: tells the method and amount that were stored', () async {
    expect(await retryWith('card'), isFalse, reason: 'nothing new to invoice');

    expect(loaded().lastAction, MonthlyPassAction.paymentAlreadyStored);
    final result = (loaded().submission as SubmissionSucceeded).result;
    expect(result, isA<MonthlyPassPayment>());
    expect((result as MonthlyPassPayment).paymentMethod, 'cash');
    expect(loaded().pendingPayments, isEmpty);
    expect(stored.asked.single.id, 7);
    expect(stored.asked.single.keys, contains(repository.paymentKeys.first));
  });

  test("Failure: another desk's payment keeps the usual message", () async {
    stored.answer = null;

    expect(await retryWith('card'), isFalse);

    final failed = loaded().submission as SubmissionFailed;
    expect(failed.failure?.code, 'PaymentAlreadyProcessedError');
    expect(loaded().pendingPayments, [samplePayment]);
  });

  test('Failure: a server without the function keeps it too', () async {
    stored.error = const ValidationFailure('no function');

    await retryWith('card');

    final failed = loaded().submission as SubmissionFailed;
    expect(failed.failure?.code, 'PaymentAlreadyProcessedError');
  });

  test('Security: other refusals ask nothing', () async {
    await retryWith(
      'card',
      refusal: const ValidationFailure('shift', 'NoOpenShiftError'),
    );

    expect(stored.asked, isEmpty);
  });
}
