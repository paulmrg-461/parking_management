import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/receipt/payment_method.dart';
import 'package:parking_management/features/check_out/application/check_out_preferences.dart';
import 'package:parking_management/features/check_out/application/desk_options_service.dart';
import 'package:parking_management/features/invoicing/application/fiscal_config_loader.dart';
import 'package:parking_management/features/loyalty/domain/entities/loyalty_choice.dart';

import '../../../helpers/fake_invoicing_repository.dart';
import '../../../helpers/fake_key_value_store.dart';
import '../../../helpers/fake_loyalty_repository.dart';
import '../../../helpers/fake_merchant_repository.dart';

void main() {
  group('CheckOutPreferences', () {
    test('Success: remembers the payment method', () async {
      final prefs = CheckOutPreferences(FakeKeyValueStore());
      expect(prefs.readLastMethod(), isNull);
      await prefs.writeLastMethod(PaymentMethod.card);
      expect(prefs.readLastMethod(), PaymentMethod.card);
    });

    test('Failure: a broken store is tolerated', () async {
      final store = FakeKeyValueStore()..putError = Exception('disk');
      final prefs = CheckOutPreferences(store);
      await prefs.writeLastMethod(PaymentMethod.cash);
      expect(prefs.readLastMethod(), isNull);
    });
  });

  group('DeskOptionsService', () {
    test('Security: no repositories means no options', () async {
      final desk = DeskOptionsService();
      expect(await desk.activeMerchants(), isEmpty);
      expect(desk.hasLoyalty, isFalse);
      await desk.addValidation(
        merchantId: 1,
        sessionId: 2,
        idempotencyKey: 'key-1',
      );
      await desk.chooseLoyalty(sessionId: 2, choice: LoyaltyChoice.skip);
    });

    test('Success: forwards merchants, validations and loyalty', () async {
      final merchants = FakeMerchantRepository(merchants: [sampleMerchant]);
      final loyalty = FakeLoyaltyRepository();
      final desk = DeskOptionsService(merchants: merchants, loyalty: loyalty);

      expect((await desk.activeMerchants()).single.name, 'Cafe Uno');
      expect(desk.hasLoyalty, isTrue);
      await desk.addValidation(
        merchantId: 1,
        sessionId: 9,
        idempotencyKey: 'key-1',
      );
      expect(merchants.applied, [1]);
      expect(merchants.validationKeys, ['key-1']);
      await desk.revokeValidation(validationId: 3, reason: 'error');
      expect(merchants.revoked.single.id, 3);
      await desk.chooseLoyalty(sessionId: 9, choice: LoyaltyChoice.redeem);
      expect(loyalty.choices.length, 1);
    });

    test('Failure: a list error hides the merchants', () async {
      final merchants = FakeMerchantRepository()
        ..listActiveError = const NetworkFailure('offline');
      final desk = DeskOptionsService(merchants: merchants);
      expect(await desk.activeMerchants(), isEmpty);
    });
  });

  group('DeskOptionsService loyalty status', () {
    test('Success: returns the progress of the plate', () async {
      final loyalty = FakeLoyaltyRepository();
      final desk = DeskOptionsService(loyalty: loyalty);

      expect(await desk.loyaltyStatus(' abc 123'), sampleStatus);
      expect(loyalty.lastPlate, 'ABC123');
    });

    test('Failure: an error only hides the progress', () async {
      final loyalty = FakeLoyaltyRepository()
        ..statusError = const NetworkFailure('offline');

      expect(
        await DeskOptionsService(loyalty: loyalty).loyaltyStatus('ABC123'),
        isNull,
      );
    });

    test('Security: no program or no plate asks nothing', () async {
      final loyalty = FakeLoyaltyRepository();

      expect(await DeskOptionsService().loyaltyStatus('ABC123'), isNull);
      expect(
        await DeskOptionsService(loyalty: loyalty).loyaltyStatus(''),
        isNull,
      );
      expect(loyalty.statusCalls, 0);
    });
  });

  group('FiscalConfigLoader', () {
    test('Success: returns the config only when enabled', () async {
      final invoicing = FakeInvoicingRepository();
      final loader = FiscalConfigLoader(invoicing);
      expect(await loader.load(), isNotNull);
    });

    test('Failure: a config error issues nothing', () async {
      final invoicing = FakeInvoicingRepository()
        ..loadError = const NetworkFailure('offline');
      final loader = FiscalConfigLoader(invoicing);
      expect(await loader.load(), isNull);
    });
  });
}
