import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/state/action_result.dart';
import 'package:parking_management/features/monthly_passes/application/monthly_passes_cubit.dart';
import 'package:parking_management/features/monthly_passes/domain/entities/pass_receipt.dart';
import 'package:parking_management/features/vehicles/domain/entities/vehicle.dart';

import '../../../helpers/fake_monthly_pass_repository.dart';
import '../../../helpers/fake_pass_receipts.dart';
import '../../../helpers/fake_stored_pass_payments.dart';
import '../../../helpers/fake_vehicle_repository.dart';

void main() {
  late FakeMonthlyPassRepository repository;
  late FakePassReceipts receipts;
  late MonthlyPassesCubit cubit;

  Future<void> start({bool withReceipts = true}) async {
    repository = FakeMonthlyPassRepository()..pending = [samplePayment];
    receipts = FakePassReceipts();
    cubit = MonthlyPassesCubit(
      repository,
      FakeVehicleRepository(const [
        Vehicle(id: 1, plate: 'ABC123', categoryId: 1, ownerName: 'Ana Ruiz'),
      ]),
      storedPayments: FakeStoredPassPayments(),
      receipts: withReceipts ? receipts : null,
    );
    addTearDown(cubit.close);
    await cubit.load();
  }

  setUp(start);

  Future<PassReceipt?> collected() =>
      cubit.collectedReceipt(7, registeredBy: 'Eva');

  group('after collecting', () {
    test('Success: the one of the server, with the known holder', () async {
      await cubit.registerPayment(7, 'cash');

      final receipt = await collected();

      expect(receipts.asked, [1]);
      expect(receipt?.registeredBy, 'Luis Admin');
      expect(receipt?.holder, 'Ana Ruiz');
    });

    test('Failure: without the server, from what the app has', () async {
      for (final error in <Object>[
        const NetworkFailure(),
        const ValidationFailure('', 'PassReceiptUnavailableError'),
        StateError('bug'),
      ]) {
        await start();
        receipts.error = error;
        await cubit.registerPayment(7, 'cash');

        final receipt = await collected();

        expect(receipt?.paymentId, 7);
        expect(receipt?.amount, 100000);
        expect(receipt?.period, (
          start: DateTime(2026, 1, 1),
          end: DateTime(2026, 1, 31),
        ));
        expect(receipt?.registeredBy, 'Eva');
        expect(receipt?.holder, 'Ana Ruiz');
        expect(receipt?.voided, isFalse);
      }
    });

    test('Success: also what a first attempt had stored', () async {
      receipts.error = const NetworkFailure();
      repository.writeError = const ValidationFailure(
        '',
        'PaymentAlreadyProcessedError',
      );

      expect(await cubit.registerPayment(7, 'card'), isFalse);

      expect((await collected())?.paymentMethod, 'cash');
    });

    test('Security: a refused payment has no receipt', () async {
      repository.writeError = const ValidationFailure('', 'NoOpenShiftError');
      await cubit.registerPayment(7, 'cash');

      expect(await collected(), isNull);
      expect(receipts.asked, isEmpty);
    });
  });

  group('later', () {
    Future<String?> refusal() async =>
        (await cubit.paymentReceipt(1) as ActionFailed).failure.code;

    test('Success: the receipt of the pass', () async {
      final result = await cubit.paymentReceipt(1);

      expect((result as ActionOk<PassReceipt>).value.holder, 'Ana Ruiz');
    });

    test('Failure: a pass that was not paid says so', () async {
      receipts.answer = null;
      expect(await refusal(), 'PassNotPaidError');
    });

    test('Failure: without the port it is unavailable', () async {
      await start(withReceipts: false);
      expect(await cubit.paymentReceipt(1), isA<ActionUnavailable>());
    });

    test('Security: a refusal reaches the page', () async {
      receipts.error = const ValidationFailure('', 'AdminRequiredError');
      expect(await refusal(), 'AdminRequiredError');
    });
  });
}
