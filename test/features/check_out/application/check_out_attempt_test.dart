import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/lot/lot_session.dart';
import 'package:parking_management/core/pagination/paged_result.dart';
import 'package:parking_management/core/receipt/payment_method.dart';
import 'package:parking_management/core/sync/pending_mutation.dart';
import 'package:parking_management/features/check_out/application/check_out_cubit.dart';
import 'package:parking_management/features/check_out/application/check_out_flow_cubit.dart';
import 'package:parking_management/features/check_out/application/check_out_follow_up.dart';
import 'package:parking_management/features/check_out/application/check_out_vehicle.dart';
import 'package:parking_management/features/check_out/application/checkout_choice.dart';
import 'package:parking_management/features/check_out/application/desk_options_service.dart';
import 'package:parking_management/features/check_out/application/unresolved_charges.dart';
import 'package:parking_management/features/check_out/domain/entities/check_out_preview.dart';
import 'package:parking_management/features/check_out/domain/entities/check_out_receipt.dart';
import 'package:parking_management/features/check_out/domain/entities/open_session.dart';
import 'package:parking_management/features/check_out/infrastructure/check_out_remote_data_source.dart';
import 'package:parking_management/features/check_out/infrastructure/check_out_repository_impl.dart';
import 'package:parking_management/features/invoicing/application/fiscal_config_loader.dart';
import 'package:parking_management/features/invoicing/application/issue_fiscal_document.dart';
import 'package:parking_management/features/invoicing/domain/entities/fiscal_customer.dart';
import 'package:parking_management/features/invoicing/domain/entities/fiscal_outcome.dart';
import 'package:parking_management/features/invoicing/domain/entities/fiscal_settings.dart';

import '../../../helpers/fake_held_charge_store.dart';
import '../../../helpers/fake_invoicing_repository.dart';
import '../../../helpers/fake_sync_outbox.dart';
import '../../../helpers/gate.dart';

/// Closes a session once and answers a known key with its first receipt, like
/// `check_out`. [lostAnswer] fails a call AFTER the server committed it.
class _Server extends Fake implements CheckOutRemoteDataSource {
  final receipts = <String, CheckOutReceipt>{};
  final closed = <int>{};
  final keys = <String>[];
  final payloads = <String, Object>{};
  final gate = Gate();
  Failure? lostAnswer;
  Failure? rejection;

  /// Answers of the next calls, before the server sees them (null = goes on).
  final refusals = <Failure?>[];

  @override
  Future<PagedResult<OpenSession>> listOpenSessions({
    required int limit,
    required int offset,
    String? plate,
  }) async {
    final open = [
      for (final id in [1, 2])
        if (plate == null || !closed.contains(id)) _session(id),
    ];
    final found = [
      for (final session in open)
        if (plate == null || session.plate == plate) session,
    ];
    return PagedResult(found, total: found.length);
  }

  @override
  Future<CheckOutPreview> preview(int sessionId) async {
    previews++;
    if (offline) throw const NetworkFailure('offline');
    if (previewKnowsClosed && closed.contains(sessionId)) {
      throw const ValidationFailure('closed', 'SessionAlreadyClosedError');
    }
    return CheckOutPreview(sessionId: sessionId, amount: 5000);
  }

  /// False: the settlement was opened before the session was closed.
  bool previewKnowsClosed = false;
  bool offline = false;
  int previews = 0;

  @override
  Future<CheckOutReceipt> checkOut(
    int sessionId, {
    DateTime? clientExitTime,
    String? idempotencyKey,
    String paymentMethod = 'cash',
    int discountAmount = 0,
    String? discountReason,
    bool lostTicket = false,
    String? lostTicketReason,
    String? cardType,
    int? cashReceived,
    int? lotId,
  }) async {
    keys.add(idempotencyKey!);
    await gate.pass();
    final rejected = rejection;
    if (rejected != null) throw rejected;
    final refusal = refusals.isEmpty ? null : refusals.removeAt(0);
    if (refusal != null) throw refusal;
    final payload = (paymentMethod, cashReceived, cardType, discountAmount);
    if (payloads.putIfAbsent(idempotencyKey, () => payload) != payload) {
      throw const ValidationFailure('reused', 'IdempotencyKeyReusedError');
    }
    final receipt = _commit(sessionId, idempotencyKey, payload);
    final lost = lostAnswer;
    if (lost != null) throw lost;
    return receipt;
  }

  CheckOutReceipt _commit(
    int sessionId,
    String key,
    (String, int?, String?, int) payload,
  ) {
    final replay = receipts[key];
    if (replay != null) return replay;
    if (!closed.add(sessionId)) {
      throw const ValidationFailure('closed', 'SessionAlreadyClosedError');
    }
    return receipts[key] = CheckOutReceipt(
      id: sessionId,
      plate: 'ABC123',
      entryTime: DateTime.utc(2026),
      exitTime: DateTime.utc(2026, 1, 1, 2),
      amountCharged: 5000,
      ticketNumber: 'TCK-$sessionId',
      paymentMethod: payload.$1,
      cashReceived: payload.$2,
    );
  }
}

class _Outbox extends FakeSyncOutbox {
  bool full = false;

  @override
  Future<void> enqueue(PendingMutation mutation) async {
    if (full) throw StateError('disk full');
    await super.enqueue(mutation);
  }
}

OpenSession _session(int id) => OpenSession(
  id: id,
  vehicleId: id,
  plate: id == 1 ? 'ABC123' : 'XYZ789',
  entryTime: DateTime.utc(2026),
);

const _cash = CheckoutChoice(method: PaymentMethod.cash);
const _typedCash = CheckoutChoice(
  method: PaymentMethod.cash,
  cashReceived: 10000,
);
const _transfer = CheckoutChoice(method: PaymentMethod.transfer);

void main() {
  late _Server server;
  late _Outbox outbox;
  late LotSession lots;
  late CheckOutFlowCubit flow;
  late FakeHeldChargeStore held;
  late FakeInvoicingRepository invoicing;

  /// A new page, with nothing in memory: only [held] survives it.
  CheckOutFlowCubit openPage() {
    final repository = CheckOutRepositoryImpl(server, outbox);
    final sessions = CheckOutCubit(CheckOutVehicle(repository), repository);
    final desk = DeskOptionsService();
    final page = CheckOutFlowCubit(
      sessions: sessions,
      desk: desk,
      followUp: CheckOutFollowUp(
        desk: desk,
        issueFiscal: IssueFiscalDocument(invoicing),
      ),
      activeLot: () => lots.activeLotId,
      fiscalConfig: FiscalConfigLoader(invoicing),
      heldCharges: held,
    );
    addTearDown(sessions.close);
    addTearDown(page.close);
    return page;
  }

  setUp(() {
    server = _Server();
    outbox = _Outbox();
    lots = LotSession()..select(1);
    held = FakeHeldChargeStore();
    invoicing = FakeInvoicingRepository();
    flow = openPage();
  });

  Future<void> charge(int id, [CheckoutChoice choice = _cash]) async {
    await flow.open(_session(id));
    await flow.pay(choice);
  }

  CheckOutReceipt receipt() => (flow.state as CheckOutFlowDone).outcome.receipt;

  /// The server charged, the answer was lost and the queue could not be
  /// written: the operator only sees an error.
  Future<void> loseAnswer(int id, [CheckoutChoice choice = _cash]) async {
    server.lostAnswer = const ServerFailure('gateway');
    outbox.full = true;
    await charge(id, choice);
    expect(flow.state, isA<CheckOutFlowFailed>());
    server.lostAnswer = null;
    outbox.full = false;
  }

  group('an attempt with an unknown outcome', () {
    test('Success: the retry shows the original receipt', () async {
      await loseAnswer(1);

      await charge(1);

      expect(receipt().ticketNumber, 'TCK-1');
      expect(server.keys.toSet(), hasLength(1));
    });

    test('Success: an untyped gateway error is not a rejection', () async {
      server.lostAnswer = const ValidationFailure('Request Timeout');
      await charge(1);
      server.lostAnswer = null;

      await charge(1);

      expect(receipt().ticketNumber, 'TCK-1');
    });

    test('Success: charging another car in between keeps it', () async {
      await loseAnswer(1);
      await charge(2);

      await charge(1);

      expect(receipt().ticketNumber, 'TCK-1');
      expect(server.keys.toSet(), hasLength(2));
    });

    test('Success: a retry that is queued carries the first key', () async {
      await loseAnswer(1);
      server.lostAnswer = const NetworkFailure('offline');

      await charge(1);

      final payload = outbox.enqueued.single.decodePayload();
      expect(payload['client_ref'], server.keys.first);
    });

    test('Failure: a session closed meanwhile keeps the key', () async {
      await loseAnswer(1);
      // The retry overlapped the first call, before its key was stored.
      server.rejection = const ValidationFailure(
        'closed',
        'SessionAlreadyClosedError',
      );
      await charge(1);
      server.rejection = null;

      await charge(1);

      expect(receipt().ticketNumber, 'TCK-1');
    });

    test('Security: another payload gets another key', () async {
      await loseAnswer(1);

      await charge(1, _transfer);

      expect(server.keys[1], isNot(server.keys.first));
      expect(server.receipts, hasLength(1));
    });
  });

  group('a retry with other choices', () {
    String? refusal() => (flow.state as CheckOutFlowFailed).failure?.code;

    test('Success: it shows the receipt that was really stored', () async {
      await loseAnswer(1, _typedCash);

      await charge(1);

      expect(receipt().ticketNumber, 'TCK-1');
      expect(receipt().cashReceived, 10000);
      expect(server.receipts, hasLength(1));
      expect(server.keys, hasLength(3));
      expect(server.keys.last, server.keys.first);
    });

    test('Success: the stored method wins over the one of the retry', () async {
      await loseAnswer(1, _typedCash);

      await charge(1, _transfer);

      expect(receipt().paymentMethod, 'cash');
    });

    test(
      'Success: of several unknown attempts, it finds the paid one',
      () async {
        await loseAnswer(1, _typedCash);
        server.refusals.add(const ServerFailure('gateway'));
        outbox.full = true;
        await charge(1, _transfer);
        outbox.full = false;

        await charge(1);

        expect(receipt().cashReceived, 10000);
      },
    );

    test('Success: a closed session gives its receipt when opened', () async {
      await loseAnswer(1, _typedCash);
      server.previewKnowsClosed = true;

      await flow.open(_session(1));

      expect(receipt().cashReceived, 10000);
      expect(server.keys.toSet(), hasLength(1));
    });

    test('Failure: another booth closed it, so it stays refused', () async {
      server.refusals.add(const ServerFailure('gateway'));
      outbox.full = true;
      await charge(1, _typedCash);
      outbox.full = false;
      server.closed.add(1);

      await charge(1);

      expect(refusal(), 'SessionAlreadyClosedError');
      expect(server.receipts, isEmpty);
      server.previewKnowsClosed = true;
      await flow.open(_session(1));
      expect(refusal(), 'SessionAlreadyClosedError');
    });

    test('Failure: without another attempt nothing is asked again', () async {
      server.closed.add(1);

      await charge(1);

      expect(refusal(), 'SessionAlreadyClosedError');
      expect(server.keys, hasLength(1));
    });

    test('Failure: a lost recovery is not queued and can be retried', () async {
      await loseAnswer(1, _typedCash);
      server.refusals.addAll([null, const NetworkFailure('offline')]);

      await charge(1);

      expect((flow.state as CheckOutFlowFailed).failure, isA<NetworkFailure>());
      expect(outbox.enqueued, isEmpty);
      await charge(1);
      expect(receipt().cashReceived, 10000);
    });

    test('Security: any other refusal never sends the first one', () async {
      await loseAnswer(1, _typedCash);
      server.refusals.add(const ValidationFailure('', 'NoOpenShiftError'));

      await charge(1);

      expect(refusal(), 'NoOpenShiftError');
      expect(server.keys, hasLength(2));
    });

    test('Security: the attempt of another car is never sent', () async {
      await loseAnswer(1, _typedCash);
      server.closed.add(2);

      await charge(2);

      expect(refusal(), 'SessionAlreadyClosedError');
      expect(server.keys, hasLength(2));
    });
  });

  group('a queued attempt', () {
    setUp(() => server.lostAnswer = const ServerFailure('gateway'));

    test('Success: a 5xx is queued with the key of the attempt', () async {
      await charge(1);

      expect(receipt().pendingSync, isTrue);
      final payload = outbox.enqueued.single.decodePayload();
      expect(payload['client_ref'], server.keys.single);
    });

    test('Success: charged again, it shows the original receipt', () async {
      await charge(1);
      server.lostAnswer = null;

      await charge(1);

      expect(receipt().ticketNumber, 'TCK-1');
      expect(server.keys.toSet(), hasLength(1));
    });

    test('Success: the queue remembers it after leaving the page', () async {
      await charge(1);
      server.lostAnswer = null;
      flow = openPage();

      await charge(1);

      expect(receipt().ticketNumber, 'TCK-1');
    });

    test('Failure: still offline, it is not queued twice', () async {
      await charge(1);
      await charge(1);

      expect(receipt().pendingSync, isTrue);
      expect(outbox.enqueued, hasLength(1));
    });

    test('Security: another method never takes its key', () async {
      await charge(1);
      await charge(1, _transfer);

      expect(server.keys.toSet(), hasLength(2));
    });
  });

  group('after leaving the page or restarting', () {
    String? refusal() => (flow.state as CheckOutFlowFailed).failure?.code;

    /// The server charged; the page is gone.
    Future<void> loseAnswerAndLeave([
      CheckoutChoice choice = _typedCash,
    ]) async {
      await loseAnswer(1, choice);
      server.previewKnowsClosed = true;
      await flow.close();
      flow = openPage();
    }

    test('Success: the closed stay is offered and gives its receipt', () async {
      await loseAnswerAndLeave();

      final lost = await flow.lostReceipts();
      expect(lost.single.plate, 'ABC123');
      expect(server.keys, hasLength(1), reason: 'looking sends nothing');
      await flow.recover(lost.single);

      expect(receipt().cashReceived, 10000);
      expect(server.keys.toSet(), hasLength(1));
      expect(held.entries, isEmpty);
      expect(await flow.lostReceipts(), isEmpty);
    });

    test('Success: a scanned ticket gives the receipt', () async {
      await loseAnswerAndLeave();

      await flow.openPlate('abc 123');

      expect(receipt().cashReceived, 10000);
    });

    test(
      'Success: retried with other choices, it shows what was paid',
      () async {
        await loseAnswerAndLeave();
        server.previewKnowsClosed = false;

        await charge(1, _transfer);

        expect(receipt().paymentMethod, 'cash');
        expect(server.receipts, hasLength(1));
        expect(held.entries, isEmpty);
      },
    );

    test('Success: the same choice on an open stay keeps its key', () async {
      server.refusals.add(const ServerFailure('gateway'));
      outbox.full = true;
      await charge(1);
      outbox.full = false;
      flow = openPage();

      await charge(1);

      expect(receipt().ticketNumber, 'TCK-1');
      expect(server.keys.toSet(), hasLength(1));
    });

    test('Success: an answer nobody saw is offered later', () async {
      server.gate.hold();
      await flow.open(_session(1));
      final paying = flow.pay(_typedCash);
      await Future<void>.delayed(Duration.zero);
      await flow.close();
      server.gate
        ..open()
        ..release();
      await paying;
      server.previewKnowsClosed = true;
      flow = openPage();

      await flow.recover((await flow.lostReceipts()).single);

      expect(receipt().cashReceived, 10000);
    });

    test('Success: a settled or queued charge leaves nothing behind', () async {
      await charge(1);
      server.lostAnswer = const NetworkFailure('offline');
      await charge(2);

      expect(receipt().pendingSync, isTrue);
      expect(held.entries, isEmpty);
    });

    test(
      'Failure: another booth closed it, so it is not offered again',
      () async {
        server.refusals.add(const ServerFailure('gateway'));
        outbox.full = true;
        await charge(1);
        outbox.full = false;
        server
          ..closed.add(1)
          ..previewKnowsClosed = true;
        flow = openPage();

        await flow.recover((await flow.lostReceipts()).single);

        expect(refusal(), 'SessionAlreadyClosedError');
        expect(server.receipts, isEmpty);
        expect(held.entries, isEmpty);
      },
    );

    test('Failure: offline it is not sent, queued nor forgotten', () async {
      await loseAnswerAndLeave();
      server.offline = true;

      expect(await flow.lostReceipts(), isEmpty);
      await flow.openPlate('ABC123');

      expect(flow.state, const CheckOutFlowNotFound('ABC123'));
      expect(server.keys, hasLength(1));
      expect(outbox.enqueued, isEmpty);
      expect(held.entries, hasLength(1));
    });

    test('Failure: a link lost while recovering can be retried', () async {
      await loseAnswerAndLeave();
      final lost = (await flow.lostReceipts()).single;
      server.refusals.add(const NetworkFailure('offline'));

      await flow.recover(lost);
      expect((flow.state as CheckOutFlowFailed).failure, isA<NetworkFailure>());
      expect(outbox.enqueued, isEmpty);

      await flow.recover((await flow.lostReceipts()).single);
      expect(receipt().cashReceived, 10000);
    });

    test('Failure: a store that fails never stops a charge', () async {
      held.error = StateError('disk full');

      await charge(1);
      expect(receipt().ticketNumber, 'TCK-1');

      await loseAnswer(2);
      server.previewKnowsClosed = true;
      expect((await flow.lostReceipts()).single.plate, 'XYZ789');
    });

    test('Failure: a store that hangs only delays it a little', () {
      fakeAsync((async) {
        held.gate = Completer<void>().future;
        unawaited(charge(1));
        async.elapse(UnresolvedCharges.storePatience * 3);

        expect(receipt().ticketNumber, 'TCK-1');
      });
    });

    test('Security: a stay that is still open is never resent', () async {
      server.refusals.add(const ServerFailure('gateway'));
      outbox.full = true;
      await charge(1);
      outbox.full = false;
      server.previewKnowsClosed = true;
      flow = openPage();

      expect(await flow.lostReceipts(), isEmpty);
      await flow.open(_session(1));

      expect(flow.state, isA<CheckOutFlowReady>());
      expect(server.keys, hasLength(1));
      expect(server.receipts, isEmpty);
    });

    test('Security: with another lot active it is not sent', () async {
      await loseAnswerAndLeave();
      lots.select(2);
      final asked = server.previews;

      expect(await flow.lostReceipts(), isEmpty);
      await flow.openPlate('ABC123');

      expect(server.keys, hasLength(1));
      expect(server.previews, asked);
    });

    test('Security: the invoice data is not kept, and nothing is issued '
        'without it', () async {
      invoicing.configResult = const FiscalConfig(mode: FiscalMode.always);
      await loseAnswerAndLeave(
        const CheckoutChoice(
          method: PaymentMethod.cash,
          fiscalCustomer: FiscalCustomer(
            documentType: FiscalIdType.nit,
            documentNumber: '900123456',
            name: 'Acme',
          ),
        ),
      );
      expect(held.entries.values.single.hadCustomer, isTrue);

      await flow.recover((await flow.lostReceipts()).single);

      final fiscal =
          (flow.state as CheckOutFlowDone).outcome.fiscal as FiscalNotIssued;
      expect(fiscal.failure.code, FiscalNotIssued.customerLostCode);
      expect(fiscal.canRetry, isFalse);
      expect(invoicing.issueCalls, 0);
    });
  });

  test('Security: a lot switch during the request keeps the lot', () async {
    server.lostAnswer = const NetworkFailure('offline');
    server.gate.hold();
    await flow.open(_session(1));
    final paying = flow.pay(_cash);
    await Future<void>.delayed(Duration.zero);

    lots.select(2);
    server.gate.release();
    await paying;

    expect(outbox.enqueued.single.decodePayload()['lot_id'], 1);
  });
}
