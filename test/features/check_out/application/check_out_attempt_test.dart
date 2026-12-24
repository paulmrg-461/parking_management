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
import 'package:parking_management/features/check_out/domain/entities/check_out_preview.dart';
import 'package:parking_management/features/check_out/domain/entities/check_out_receipt.dart';
import 'package:parking_management/features/check_out/domain/entities/open_session.dart';
import 'package:parking_management/features/check_out/infrastructure/check_out_remote_data_source.dart';
import 'package:parking_management/features/check_out/infrastructure/check_out_repository_impl.dart';

import '../../../helpers/fake_sync_outbox.dart';
import '../../../helpers/gate.dart';

/// Closes a session once and answers a known key with its first receipt, like
/// `check_out`. [lostAnswer] fails a call AFTER the server committed it.
class _Server extends Fake implements CheckOutRemoteDataSource {
  final receipts = <String, CheckOutReceipt>{};
  final closed = <int>{};
  final keys = <String>[];
  final gate = Gate();
  Failure? lostAnswer;
  Failure? rejection;

  @override
  Future<PagedResult<OpenSession>> listOpenSessions({
    required int limit,
    required int offset,
    String? plate,
  }) async => PagedResult([_session(1), _session(2)], total: 2);

  @override
  Future<CheckOutPreview> preview(int sessionId) async =>
      CheckOutPreview(sessionId: sessionId, amount: 5000);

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
    final receipt = _commit(sessionId, idempotencyKey);
    final lost = lostAnswer;
    if (lost != null) throw lost;
    return receipt;
  }

  CheckOutReceipt _commit(int sessionId, String key) {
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

OpenSession _session(int id) =>
    OpenSession(id: id, vehicleId: id, entryTime: DateTime.utc(2026));

const _cash = CheckoutChoice(method: PaymentMethod.cash);
const _transfer = CheckoutChoice(method: PaymentMethod.transfer);

void main() {
  late _Server server;
  late _Outbox outbox;
  late LotSession lots;
  late CheckOutFlowCubit flow;

  /// A new page: nothing held in memory survives it.
  CheckOutFlowCubit openPage() {
    final repository = CheckOutRepositoryImpl(server, outbox);
    final sessions = CheckOutCubit(CheckOutVehicle(repository), repository);
    final desk = DeskOptionsService();
    final page = CheckOutFlowCubit(
      sessions: sessions,
      desk: desk,
      followUp: CheckOutFollowUp(desk: desk),
      activeLot: () => lots.activeLotId,
    );
    addTearDown(sessions.close);
    addTearDown(page.close);
    return page;
  }

  setUp(() {
    server = _Server();
    outbox = _Outbox();
    lots = LotSession()..select(1);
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

      expect(server.keys.toSet(), hasLength(2));
      await charge(1);
      expect(receipt().ticketNumber, 'TCK-1');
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
