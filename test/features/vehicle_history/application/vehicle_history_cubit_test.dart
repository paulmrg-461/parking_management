import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/vehicle_history/application/history_action_result.dart';
import 'package:parking_management/features/vehicle_history/application/vehicle_history_cubit.dart';
import 'package:parking_management/features/invoicing/application/issue_fiscal_document.dart';
import 'package:parking_management/features/invoicing/domain/entities/fiscal_outcome.dart';
import 'package:parking_management/features/invoicing/domain/entities/fiscal_settings.dart';

import '../../../helpers/fake_customer_message_repository.dart';
import '../../../helpers/fake_invoicing_repository.dart';
import '../../../helpers/fake_vehicle_history_repository.dart';

const _issue = FiscalRequest(
  source: FiscalSource.session,
  sourceId: 9,
  config: FiscalConfig(mode: FiscalMode.onRequest),
);

void main() {
  test(
    'Success: searches a normalized plate and exposes the history',
    () async {
      final repository = FakeVehicleHistoryRepository(history: sampleHistory());
      final cubit = VehicleHistoryCubit(repository);
      addTearDown(cubit.close);

      await cubit.search(' abc 123 ');

      expect(cubit.state.status, VehicleHistoryStatus.loaded);
      expect(cubit.state.history?.plate, 'ABC123');
      expect(repository.lookups, ['ABC123']);
    },
  );

  test('Failure: an unknown plate surfaces a retryable failure', () async {
    final repository = FakeVehicleHistoryRepository(
      error: const ValidationFailure(
        'VehicleNotFoundError',
        'VehicleNotFoundError',
      ),
    );
    final cubit = VehicleHistoryCubit(repository);
    addTearDown(cubit.close);

    await cubit.search('ZZZ999');

    expect(cubit.state.status, VehicleHistoryStatus.failure);
    expect(cubit.state.failure?.code, 'VehicleNotFoundError');
  });

  test('Security: an empty plate never reaches the repository', () async {
    final repository = FakeVehicleHistoryRepository(history: sampleHistory());
    final cubit = VehicleHistoryCubit(repository);
    addTearDown(cubit.close);

    await cubit.search('   ');

    expect(repository.lookups, isEmpty);
    expect(cubit.state.status, VehicleHistoryStatus.failure);
  });

  test('Success: flags update the loaded history in place', () async {
    final repository = FakeVehicleHistoryRepository(history: sampleHistory());
    final cubit = VehicleHistoryCubit(repository);
    addTearDown(cubit.close);
    await cubit.search('ABC123');

    await cubit.updateFlags(blacklisted: true, notes: 'deuda pendiente');

    expect(cubit.state.history?.isBlacklisted, isTrue);
    expect(cubit.state.history?.notes, 'deuda pendiente');
    expect(repository.lastBlacklisted, isTrue);
    expect(repository.lastNotes, 'deuda pendiente');
  });

  test('Failure: a rejected flag change keeps the history', () async {
    final repository = FakeVehicleHistoryRepository(history: sampleHistory())
      ..flagsError = const ValidationFailure(
        'AdminRequiredError',
        'AdminRequiredError',
      );
    final cubit = VehicleHistoryCubit(repository);
    addTearDown(cubit.close);
    await cubit.search('ABC123');

    await cubit.updateFlags(blacklisted: true);

    expect(cubit.state.status, VehicleHistoryStatus.loaded);
    expect(cubit.state.history?.isBlacklisted, isFalse);
    expect(cubit.state.failure?.code, 'AdminRequiredError');

    cubit.clearFailure();

    expect(cubit.state.failure, isNull);
    expect(cubit.state.history?.plate, 'ABC123');
  });

  test('Security: flags are never sent without a loaded vehicle', () async {
    final repository = FakeVehicleHistoryRepository(history: sampleHistory());
    final cubit = VehicleHistoryCubit(repository);
    addTearDown(cubit.close);

    await cubit.updateFlags(blacklisted: true);

    expect(repository.lastBlacklisted, isNull);
    expect(cubit.state.status, VehicleHistoryStatus.initial);
  });

  test('Success: the customer phone round-trips through the flags', () async {
    final repository = FakeVehicleHistoryRepository(history: sampleHistory());
    final cubit = VehicleHistoryCubit(repository);
    addTearDown(cubit.close);
    await cubit.search('ABC123');

    await cubit.updateFlags(ownerPhone: '+57 300 111 2233');

    expect(repository.lastOwnerPhone, '+57 300 111 2233');
    expect(cubit.state.history?.ownerPhone, '+57 300 111 2233');
  });

  test('Success: the owner name round-trips through the flags', () async {
    final repository = FakeVehicleHistoryRepository(history: sampleHistory());
    final cubit = VehicleHistoryCubit(repository);
    addTearDown(cubit.close);
    await cubit.search('ABC123');

    await cubit.updateFlags(ownerName: 'Paul Realpe');

    expect(repository.lastOwnerName, 'Paul Realpe');
    expect(cubit.state.history?.ownerName, 'Paul Realpe');
  });

  group('history side actions', () {
    test('Success: queues the receipt and ready messages', () async {
      final messages = FakeCustomerMessageRepository();
      final cubit = VehicleHistoryCubit(
        FakeVehicleHistoryRepository(),
        customerMessages: messages,
      );
      addTearDown(cubit.close);

      final receipt = await cubit.enqueueReceiptWhatsapp(
        phone: '+57 300 111 2233',
        plate: 'ABC123',
        amountLabel: '7.000',
        ticketNumber: 'TCK-2',
      );
      final ready = await cubit.enqueueReadyWhatsapp(
        phone: '+57 300 111 2233',
        plate: 'ABC123',
      );

      expect(receipt, isA<HistoryResultOk<void>>());
      expect(ready, isA<HistoryResultOk<void>>());
      expect(messages.sent.map((m) => m.template), [
        'receipt',
        'vehicle_ready',
      ]);
      expect(messages.sent.first.params, ['ABC123', '7.000', 'TCK-2']);
      expect(messages.sent.last.params, ['ABC123']);
    });

    test('Failure: a rejected enqueue returns the failure', () async {
      final messages = FakeCustomerMessageRepository()
        ..error = const NetworkFailure('offline');
      final cubit = VehicleHistoryCubit(
        FakeVehicleHistoryRepository(),
        customerMessages: messages,
      );
      addTearDown(cubit.close);

      final result = await cubit.enqueueReceiptWhatsapp(
        phone: '+57 300 111 2233',
        plate: 'ABC123',
        amountLabel: '7.000',
        ticketNumber: null,
      );

      expect(result, isA<HistoryResultFailure<void>>());
      expect(
        (result as HistoryResultFailure<void>).failure,
        isA<NetworkFailure>(),
      );
    });

    test(
      'Security: no messaging repository is unavailable, not an error',
      () async {
        final cubit = VehicleHistoryCubit(FakeVehicleHistoryRepository());
        addTearDown(cubit.close);

        final result = await cubit.enqueueReadyWhatsapp(
          phone: '+57 300 111 2233',
          plate: 'ABC123',
        );

        expect(result, isA<HistoryResultUnavailable<void>>());
        expect(cubit.canInvoice, isFalse);
      },
    );

    test(
      'Success: fiscal config, document lookup and issuance use the repository',
      () async {
        final invoicing = FakeInvoicingRepository();
        final cubit = VehicleHistoryCubit(
          FakeVehicleHistoryRepository(),
          invoicing: invoicing,
          issueFiscalDocument: IssueFiscalDocument(invoicing),
        );
        addTearDown(cubit.close);

        final config = await cubit.fiscalConfig();
        final document = await cubit.fiscalDocumentFor(9);
        final issued = await cubit.issueFiscal(_issue);

        expect(cubit.canInvoice, isTrue);
        expect((config as HistoryResultOk<FiscalConfig>).value.enabled, isTrue);
        expect(document?.fullNumber, sampleSummary.fullNumber);
        expect(issued.document?.fullNumber, sampleSummary.fullNumber);
        expect(invoicing.issueCalls, 1);
      },
    );

    test('Failure: fiscal errors surface as typed failures or null', () async {
      final invoicing = FakeInvoicingRepository()
        ..loadError = const NetworkFailure('offline')
        ..writeError = const ValidationFailure('FiscalError', 'FiscalError');
      final cubit = VehicleHistoryCubit(
        FakeVehicleHistoryRepository(),
        invoicing: invoicing,
        issueFiscalDocument: IssueFiscalDocument(invoicing),
      );
      addTearDown(cubit.close);

      final config = await cubit.fiscalConfig();
      final issued = await cubit.issueFiscal(_issue);
      final document = await cubit.fiscalDocumentFor(9);

      expect(config, isA<HistoryResultFailure<FiscalConfig>>());
      expect((issued as FiscalNotIssued).failure.code, 'FiscalError');
      expect(document, isNull);
    });
  });
}
