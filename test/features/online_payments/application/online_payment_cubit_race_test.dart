import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/state/submission.dart';
import 'package:parking_management/features/evidence/domain/entities/public_evidence.dart';
import 'package:parking_management/features/online_payments/application/online_payment_cubit.dart';
import 'package:parking_management/features/online_payments/domain/entities/payment_intent.dart';
import 'package:parking_management/features/online_payments/domain/entities/payment_status.dart';

import '../../../helpers/fake_online_payment_repository.dart';
import '../../../helpers/gate.dart';

const _summary = PublicSessionSummary(
  sessionId: 7,
  status: 'open',
  durationSeconds: 3600,
  currency: 'COP',
  amount: 6000,
  onlinePaymentsEnabled: true,
  amountDue: 6000,
);

PaymentIntentStatus _status(PaymentStatus status, {int paid = 0}) =>
    PaymentIntentStatus(
      status: status,
      amount: 6000,
      sessionId: 7,
      paidTotal: paid,
    );

class _GatedRepository extends FakeOnlinePaymentRepository {
  final reads = Gate();
  final writes = Gate();

  @override
  Future<PaymentIntent> createIntent({
    required int sessionId,
    required String plate,
  }) async {
    final intent = await super.createIntent(sessionId: sessionId, plate: plate);
    await writes.pass();
    return intent;
  }

  @override
  Future<PaymentIntentStatus?> status({
    required String reference,
    required String plate,
  }) async {
    final result = await super.status(reference: reference, plate: plate);
    await reads.pass();
    return result;
  }
}

void main() {
  late _GatedRepository repository;
  late OnlinePaymentCubit cubit;

  setUp(() {
    repository = _GatedRepository();
    cubit = OnlinePaymentCubit(repository)..prepare(_summary);
  });

  tearDown(() => cubit.close());

  OnlinePaymentReady ready() => cubit.state as OnlinePaymentReady;
  Future<void> pay() => cubit.pay(sessionId: 7, plate: 'ABC123');

  test('Security: a double tap creates one intent', () async {
    repository.writes.hold();
    final first = pay();
    final second = pay();
    await pumpEventQueue();
    while (repository.writes.waiting > 0) {
      repository.writes.release();
    }
    await Future.wait([first, second]);

    expect(repository.intentCalls, 1);
    expect(ready().submission, isA<SubmissionSucceeded<PaymentIntent>>());
  });

  test('Security: an approved payment survives the intent answer', () async {
    repository
      ..statuses = [_status(PaymentStatus.approved, paid: 6000)]
      ..writes.hold();
    final paying = pay();
    await pumpEventQueue();
    cubit.track(reference: 'PM-1', plate: 'ABC123');
    await pumpEventQueue();
    repository.writes.release();
    await paying;

    expect(ready().isApproved, isTrue);
    expect(ready().paid, 6000);
  });

  test('Security: a slow poll never reverts an approved payment', () {
    fakeAsync((async) {
      final local = _GatedRepository()
        ..statuses = [
          _status(PaymentStatus.pending),
          _status(PaymentStatus.approved, paid: 6000),
        ];
      final payment = OnlinePaymentCubit(local)..prepare(_summary);
      local.reads.hold();
      payment.track(reference: 'PM-1', plate: 'ABC123');
      async.elapse(const Duration(seconds: 3));
      local.reads.release(1);
      async.flushMicrotasks();
      local.reads.release();
      async.flushMicrotasks();

      expect((payment.state as OnlinePaymentReady).isApproved, isTrue);
      unawaited(payment.close());
    });
  });
}
