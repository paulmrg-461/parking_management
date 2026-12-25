import 'dart:async';
import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/sync/write_attempt.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/pagination/paged_result.dart';
import 'package:parking_management/core/receipt/payment_method.dart';
import 'package:parking_management/features/check_out/application/check_out_cubit.dart';
import 'package:parking_management/features/check_out/application/check_out_flow_cubit.dart';
import 'package:parking_management/features/check_out/application/check_out_follow_up.dart';
import 'package:parking_management/features/check_out/application/check_out_preferences.dart';
import 'package:parking_management/features/check_out/application/check_out_vehicle.dart';
import 'package:parking_management/features/check_out/application/checkout_choice.dart';
import 'package:parking_management/features/check_out/application/desk_options_service.dart';
import 'package:parking_management/features/check_out/domain/entities/check_out_preview.dart';
import 'package:parking_management/features/check_out/domain/entities/check_out_receipt.dart';
import 'package:parking_management/features/check_out/domain/entities/open_session.dart';
import 'package:parking_management/features/damage_comparison/application/attach_exit_evidence.dart';
import 'package:parking_management/features/damage_comparison/domain/repositories/exit_evidence_repository.dart';
import 'package:parking_management/features/invoicing/application/fiscal_config_loader.dart';
import 'package:parking_management/features/invoicing/application/issue_fiscal_document.dart';
import 'package:parking_management/features/invoicing/domain/entities/fiscal_customer.dart';
import 'package:parking_management/features/invoicing/domain/entities/fiscal_outcome.dart';
import 'package:parking_management/features/loyalty/domain/entities/loyalty_choice.dart';

import '../../../helpers/cubit_errors.dart';
import '../../../helpers/fake_check_out_repository.dart';
import '../../../helpers/fake_invoicing_repository.dart';
import '../../../helpers/fake_key_value_store.dart';
import '../../../helpers/fake_loyalty_repository.dart';
import '../../../helpers/fake_merchant_repository.dart';

class _Repository extends FakeCheckOutRepository {
  _Repository() : super(sessions: [_session(1), _session(2)]);

  Object? previewError;
  Object? checkOutError;
  bool hasPass = false;
  bool pendingSync = false;
  int previewCalls = 0;
  final List<int> paid = [];
  Completer<void>? checkOutGate;

  @override
  Future<PagedResult<OpenSession>> listOpenSessions({
    int offset = 0,
    int limit = defaultPageSize,
    String? plate,
  }) async {
    final rows = [
      for (final session in sessions)
        if (plate == null || session.plate.contains(plate)) session,
    ];
    return PagedResult(rows, total: rows.length);
  }

  @override
  Future<CheckOutPreview> preview(int sessionId) async {
    previewCalls++;
    final error = previewError;
    if (error != null) throw error;
    return CheckOutPreview(
      sessionId: sessionId,
      amount: 5000,
      hasPass: hasPass,
      elapsedSeconds: previewCalls,
    );
  }

  @override
  Future<CheckOutReceipt> checkOut(
    int sessionId, {
    required WriteAttempt attempt,
    String paymentMethod = 'cash',
    int discountAmount = 0,
    String? discountReason,
    bool lostTicket = false,
    String? lostTicketReason,
    String? cardType,
    int? cashReceived,
    String? plate,
    DateTime? entryTime,
  }) async {
    paid.add(sessionId);
    await checkOutGate?.future;
    final error = checkOutError;
    if (error != null) throw error;
    return CheckOutReceipt(
      id: sessionId,
      plate: plate ?? '',
      entryTime: DateTime.utc(2026),
      exitTime: DateTime.utc(2026, 1, 1, 2),
      amountCharged: 5000,
      ticketNumber: 'TCK-$sessionId',
      paymentMethod: paymentMethod,
      pendingSync: pendingSync,
    );
  }
}

class _Evidence implements ExitEvidenceRepository {
  final List<({int sessionId, String clientRef})> uploads = [];
  Object? error;
  Completer<void>? gate;

  @override
  Future<int> attach({
    required int sessionId,
    required List<XFile> photos,
    required String clientRef,
  }) async {
    uploads.add((sessionId: sessionId, clientRef: clientRef));
    await gate?.future;
    final failure = error;
    if (failure != null) throw failure;
    return photos.length;
  }
}

OpenSession _session(int id) => OpenSession(
  id: id,
  vehicleId: id,
  entryTime: DateTime.utc(2026),
  plate: 'ABC00$id',
);

const _cash = CheckoutChoice(method: PaymentMethod.cash);

const _customer = FiscalCustomer(
  documentType: FiscalIdType.cc,
  documentNumber: '12345',
  name: 'Ana',
);

CheckoutChoice _withPhoto() => CheckoutChoice(
  method: PaymentMethod.cash,
  exitPhotos: [XFile.fromData(Uint8List(3), name: 'exit.jpg')],
);

void main() {
  late _Repository repository;
  late _Evidence evidence;
  late FakeInvoicingRepository invoicing;
  late FakeMerchantRepository merchants;
  late FakeLoyaltyRepository loyalty;
  late FakeKeyValueStore store;
  late CheckOutCubit sessions;
  late CheckOutFlowCubit flow;
  late List<CheckOutFlowState> seen;
  late bool online;
  late bool admin;
  late int keys;

  setUp(() async {
    repository = _Repository();
    evidence = _Evidence();
    invoicing = FakeInvoicingRepository();
    merchants = FakeMerchantRepository();
    loyalty = FakeLoyaltyRepository();
    store = FakeKeyValueStore();
    online = true;
    admin = false;
    keys = 0;
    sessions = CheckOutCubit(CheckOutVehicle(repository), repository);
    final desk = DeskOptionsService(merchants: merchants, loyalty: loyalty);
    flow = CheckOutFlowCubit(
      sessions: sessions,
      desk: desk,
      activeLot: () => 1,
      followUp: CheckOutFollowUp(
        desk: desk,
        attachEvidence: AttachExitEvidence(evidence),
        issueFiscal: IssueFiscalDocument(invoicing),
        isOnline: () => online,
      ),
      fiscalConfig: FiscalConfigLoader(invoicing),
      preferences: CheckOutPreferences(store),
      isOnline: () => online,
      isLotAdmin: () => admin,
      newKey: () => 'key-${++keys}',
    );
    seen = [];
    final subscription = flow.stream.listen(seen.add);
    addTearDown(() async {
      await subscription.cancel();
      await flow.close();
      await sessions.close();
    });
    await sessions.loadOpenSessions();
  });

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  CheckOutFlowReady ready() => flow.state as CheckOutFlowReady;
  CheckOutOutcome outcome() => (flow.state as CheckOutFlowDone).outcome;

  group('preparing the settlement', () {
    test('Success: loads the fare, agreements and fiscal mode', () async {
      await flow.open(_session(1));
      await settle();

      expect(seen.first, const CheckOutFlowLoading(sessionId: 1));
      expect(ready().session.id, 1);
      expect(ready().preview?.amount, 5000);
      expect(ready().merchants, [sampleMerchant]);
      expect(ready().fiscal, isNotNull);
      expect(ready().online, isTrue);
      expect(ready().initialMethod, PaymentMethod.cash);
    });

    test('Failure: without a preview the desk can still charge', () async {
      repository.previewError = const NetworkFailure('offline');

      await flow.open(_session(1));

      expect(ready().preview, isNull);
    });

    test('Failure: an unexpected error does not block the desk', () async {
      repository.previewError = StateError('malformed');
      merchants.listActiveError = const NetworkFailure('offline');
      invoicing.loadError = const NetworkFailure('offline');

      await flow.open(_session(1));

      expect(ready().preview, isNull);
      expect(ready().merchants, isEmpty);
      expect(ready().fiscal, isNull);
    });

    test(
      'Security: a second charge does not start while one is open',
      () async {
        unawaited(flow.open(_session(1)));
        await flow.open(_session(2));
        await settle();
        expect(ready().session.id, 1);

        await flow.openPlate('ABC002');
        expect(ready().session.id, 1);
        expect(repository.previewCalls, 1);
      },
    );

    test('Success: the last method is preselected, a pass wins', () async {
      store.values['preferences/last_payment_method'] = 'card';

      await flow.open(_session(1));
      expect(ready().initialMethod, PaymentMethod.card);

      flow.cancel();
      expect(flow.state, const CheckOutFlowIdle());
      repository.hasPass = true;
      await flow.open(_session(1));
      expect(ready().initialMethod, PaymentMethod.monthlyPass);
    });

    test('Security: a remembered pass is not reused without one', () async {
      store.values['preferences/last_payment_method'] = 'monthly_pass';

      await flow.open(_session(1));

      expect(ready().initialMethod, PaymentMethod.cash);
    });

    test('Security: an operator does not inherit an exempt choice', () async {
      store.values['preferences/last_payment_method'] = 'exempt';

      await flow.open(_session(1));
      expect(ready().initialMethod, PaymentMethod.cash);
      expect(ready().adminOnly, {
        PaymentMethod.exempt,
        PaymentMethod.monthlyPass,
      });

      flow.cancel();
      admin = true;
      await flow.open(_session(1));
      expect(ready().initialMethod, PaymentMethod.exempt);
      expect(ready().adminOnly, isEmpty);
    });

    test('Success: a valid pass is open to an operator', () async {
      repository.hasPass = true;

      await flow.open(_session(1));

      expect(ready().adminOnly, {PaymentMethod.exempt});
    });

    test('Security: offline, the pass is the one the list knew', () async {
      repository.previewError = const NetworkFailure('offline');
      OpenSession listed({required bool hasPass}) => OpenSession(
        id: 1,
        vehicleId: 1,
        entryTime: DateTime.utc(2026),
        hasPass: hasPass,
      );

      await flow.open(listed(hasPass: true));
      expect(ready().adminOnly, {PaymentMethod.exempt});

      flow.cancel();
      await flow.open(listed(hasPass: false));
      expect(ready().adminOnly, contains(PaymentMethod.monthlyPass));
    });

    test('Success: a scanned plate opens its session', () async {
      await flow.openPlate('ABC002');

      expect(ready().session.id, 2);
    });

    test('Failure: a plate without a session is reported', () async {
      await flow.openPlate('NOPE01');

      expect(flow.state, const CheckOutFlowNotFound('NOPE01'));
      expect(flow.state.isBusy, isFalse);
    });
  });

  group('paying', () {
    test('Success: pays, then delivers the receipt', () async {
      await flow.open(_session(1));
      await settle();
      seen.clear();

      await flow.pay(const CheckoutChoice(method: PaymentMethod.transfer));
      await settle();

      expect(seen.map((s) => s.runtimeType), [
        CheckOutFlowPaying,
        CheckOutFlowFinishing,
        CheckOutFlowDone,
      ]);
      expect(outcome().receipt.ticketNumber, 'TCK-1');
      expect(outcome().fiscal.document?.fullNumber, 'SETP7');
      expect(outcome().loyalty, sampleStatus);
      expect(outcome().exitPhotos, ExitPhotosOutcome.none);
      expect(store.values['preferences/last_payment_method'], 'transfer');
    });

    test('Security: a double tap charges once', () async {
      await flow.open(_session(1));
      repository.checkOutGate = Completer<void>();

      final first = flow.pay(_cash);
      final second = flow.pay(_cash);
      expect(flow.state.openingSessionId, 1);
      repository.checkOutGate!.complete();
      await Future.wait([first, second]);

      expect(repository.paid, [1]);
    });

    test('Security: nothing is charged without an open settlement', () async {
      await flow.pay(_cash);

      await flow.open(_session(1));
      flow.cancel();
      await flow.pay(_cash);

      expect(repository.paid, isEmpty);
    });

    test('Success: a scanned car is charged without a loaded list', () async {
      final unloaded = CheckOutCubit(CheckOutVehicle(repository), repository);
      final desk = DeskOptionsService();
      final scanned = CheckOutFlowCubit(
        sessions: unloaded,
        desk: desk,
        activeLot: () => 1,
        followUp: CheckOutFollowUp(desk: desk),
      );
      addTearDown(unloaded.close);
      addTearDown(scanned.close);
      await scanned.openPlate('ABC002');

      await scanned.pay(_cash);

      final done = scanned.state as CheckOutFlowDone;
      expect(done.outcome.receipt.plate, 'ABC002');
      expect(repository.paid, [2]);
    });

    test('Failure: a rejected charge can be retried', () async {
      const failure = ValidationFailure('rejected');
      await flow.open(_session(1));
      repository.checkOutError = failure;

      await flow.pay(const CheckoutChoice(method: PaymentMethod.card));

      expect(flow.state, CheckOutFlowFailed.of(failure));
      expect(store.values, isEmpty);
      expect(invoicing.issueCalls, 0);

      repository.checkOutError = null;
      await flow.open(_session(1));
      await flow.pay(_cash);
      expect(flow.state, isA<CheckOutFlowDone>());
    });

    test('Success: offline the charge is queued and nothing is sent', () async {
      online = false;
      repository.pendingSync = true;
      await flow.open(_session(1));
      expect(ready().online, isFalse);

      await flow.pay(_withPhoto());

      expect(outcome().receipt.pendingSync, isTrue);
      expect(outcome().exitPhotos, ExitPhotosOutcome.skippedOffline);
      expect(outcome().evidenceUrl, isNull);
      expect(outcome().feedbackUrl, isNull);
      expect(evidence.uploads, isEmpty);
      expect(invoicing.issueCalls, 0);
    });

    test('Failure: a failed photo upload keeps the paid receipt', () async {
      evidence.error = StateError('disk');
      await flow.open(_session(1));

      await flow.pay(_withPhoto());

      expect(outcome().receipt.id, 1);
      expect(outcome().exitPhotos, ExitPhotosOutcome.failed);
      expect(outcome().fiscal, isA<FiscalIssued>());
    });

    test('Failure: a fiscal or loyalty error keeps the receipt', () async {
      invoicing.writeError = const ServerFailure('dian');
      loyalty.statusError = const NetworkFailure('offline');
      await flow.open(_session(1));

      await flow.pay(_cash);

      expect(outcome().receipt.id, 1);
      final fiscal = outcome().fiscal as FiscalNotIssued;
      expect(fiscal.failure, const ServerFailure('dian'));
      expect(fiscal.request.sourceId, 1);
      expect(outcome().loyalty, isNull);
    });

    test('Success: the invoice can be sent again with the same data', () async {
      invoicing.writeError = const NetworkFailure('timeout');
      await flow.open(_session(1));
      await flow.pay(
        const CheckoutChoice(
          method: PaymentMethod.cash,
          fiscalCustomer: _customer,
        ),
      );
      final failed = outcome().fiscal as FiscalNotIssued;
      invoicing.writeError = null;

      final retried = await flow.retryFiscal(failed.request);

      expect(retried.document?.fullNumber, 'SETP7');
      expect(invoicing.lastCustomer, _customer);
      expect(repository.paid, [1]);
    });

    test('Failure: a queued charge keeps the typed customer data', () async {
      await flow.open(_session(1));
      repository.pendingSync = true;

      await flow.pay(
        const CheckoutChoice(
          method: PaymentMethod.cash,
          fiscalCustomer: _customer,
        ),
      );

      final fiscal = outcome().fiscal as FiscalNotIssued;
      expect(fiscal.kind, FiscalFailureKind.paymentQueued);
      expect(fiscal.canRetry, isFalse);
      expect(fiscal.request.customer, _customer);
      expect(invoicing.issueCalls, 0);
    });

    test('Failure: a malformed fiscal answer is reported', () async {
      final errors = recordCubitErrors();
      final flow = CheckOutFlowCubit(
        sessions: sessions,
        desk: DeskOptionsService(),
        activeLot: () => 1,
        followUp: CheckOutFollowUp(issueFiscal: IssueFiscalDocument(invoicing)),
        fiscalConfig: FiscalConfigLoader(invoicing),
      );
      addTearDown(flow.close);
      invoicing.writeError = StateError('malformed answer');
      await flow.open(_session(1));

      await flow.pay(_cash);

      final done = flow.state as CheckOutFlowDone;
      expect(done.outcome.receipt.id, 1);
      expect(done.outcome.fiscal, isA<FiscalNotIssued>());
      expect(errors, [isStateError]);
    });

    test('Security: leaving the page still finishes a paid session', () async {
      await flow.open(_session(1));
      repository.checkOutGate = Completer<void>();
      final paying = flow.pay(_withPhoto());
      await flow.close();
      await sessions.close();

      repository.checkOutGate!.complete();
      await paying;

      expect(evidence.uploads.single.sessionId, 1);
      expect(invoicing.issueCalls, 1);
    });
  });

  group('exit photo reference', () {
    test('Success: a retry of the same session reuses it', () async {
      await flow.open(_session(1));
      repository.checkOutError = const ValidationFailure('rejected');
      await flow.pay(_withPhoto());
      expect(keys, 1);

      repository.checkOutError = null;
      await flow.open(_session(1));
      await flow.pay(_withPhoto());

      expect(evidence.uploads.single, (sessionId: 1, clientRef: 'key-1'));
      expect(outcome().exitPhotos, ExitPhotosOutcome.saved);
    });

    test('Security: another session gets its own', () async {
      await flow.open(_session(1));
      repository.checkOutError = const ValidationFailure('rejected');
      await flow.pay(_withPhoto());

      repository.checkOutError = null;
      await flow.open(_session(2));
      await flow.pay(_withPhoto());

      expect(evidence.uploads.single, (sessionId: 2, clientRef: 'key-2'));
    });
  });

  group('charging the next car while photos upload', () {
    late Future<void> first;

    setUp(() async {
      evidence.gate = Completer<void>();
      await flow.open(_session(1));
      first = flow.pay(_withPhoto());
      await settle();
    });

    test('Success: the desk is free and the settlement stays open', () async {
      expect(flow.state, isA<CheckOutFlowFinishing>());
      expect(flow.state.openingSessionId, isNull);
      await flow.open(_session(2));

      evidence.gate!.complete();
      await first;

      expect(ready().session.id, 2);
      flow.cancel();
      expect(outcome().receipt.id, 1);
    });

    test('Success: both receipts are delivered', () async {
      await flow.open(_session(2));
      evidence.gate!.complete();
      await first;
      seen.clear();

      await flow.pay(_cash);
      await settle();

      expect(
        seen.whereType<CheckOutFlowDone>().map((s) => s.outcome.receipt.id),
        [1, 2],
      );
    });

    test(
      'Failure: a rejected charge does not lose the first receipt',
      () async {
        await flow.open(_session(2));
        evidence.gate!.complete();
        await first;
        repository.checkOutError = const ValidationFailure('rejected');

        await flow.pay(_cash);

        expect(outcome().receipt.id, 1);
      },
    );
  });

  group('desk options', () {
    test('Success: agreements and rewards refresh the preview', () async {
      await flow.open(_session(1));

      final applied = await flow.applyMerchant(1);
      expect(merchants.applied, [1]);
      expect(ready().preview, applied);

      await flow.revokeMerchant(7, 'mistake');
      expect(merchants.revoked.single, (id: 7, reason: 'mistake'));

      await flow.chooseLoyalty(LoyaltyChoice.skip);
      expect(loyalty.choices, [LoyaltyChoice.skip]);
      expect(repository.previewCalls, 4);
    });

    test('Failure: a preview that cannot be refreshed is reported', () async {
      await flow.open(_session(1));
      repository.previewError = const NetworkFailure('offline');

      await expectLater(flow.applyMerchant(1), throwsA(isA<NetworkFailure>()));
      expect(ready().preview?.amount, 5000);
    });

    test('Security: nothing changes without an open settlement', () async {
      await expectLater(flow.applyMerchant(1), throwsA(isA<Failure>()));

      expect(merchants.applied, isEmpty);
    });
  });

  group('agreement idempotency key', () {
    const timeout = NetworkFailure('timeout');

    Future<void> timeOut(int merchantId) async {
      merchants.validationError = timeout;
      await expectLater(flow.applyMerchant(merchantId), throwsA(timeout));
      merchants.validationError = null;
    }

    test('Success: a retry of the same pair reuses the key', () async {
      await flow.open(_session(1));
      await timeOut(1);

      await flow.applyMerchant(1);

      expect(merchants.validationKeys, ['key-1', 'key-1']);
    });

    test('Failure: another merchant or session is a new attempt', () async {
      await flow.open(_session(1));
      await timeOut(1);
      await timeOut(2);
      flow.cancel();
      await flow.open(_session(2));
      await flow.applyMerchant(2);

      expect(merchants.validationKeys.toSet(), hasLength(3));
    });

    test('Success: a success ends the attempt', () async {
      await flow.open(_session(1));
      await flow.applyMerchant(1);
      await flow.applyMerchant(1);

      expect(merchants.validationKeys, ['key-1', 'key-2']);
    });

    test('Security: a revoke or a cancel never replays an old key', () async {
      await flow.open(_session(1));
      await timeOut(1);
      await flow.revokeMerchant(5, 'error');
      await timeOut(1);
      flow.cancel();
      await flow.open(_session(1));
      await flow.applyMerchant(1);

      expect(merchants.validationKeys, ['key-1', 'key-2', 'key-3']);
    });

    test('Security: a late answer does not drop the current key', () async {
      final late = Completer<void>();
      await flow.open(_session(1));
      merchants.validationGate = late.future;
      final slow = flow.applyMerchant(1);
      merchants.validationGate = null;
      flow.cancel();
      await flow.open(_session(2));
      await timeOut(1);

      late.complete();
      await slow;
      await flow.applyMerchant(1);

      expect(merchants.validationKeys, ['key-1', 'key-2', 'key-2']);
      expect(ready().session.id, 2);
    });
  });
}
