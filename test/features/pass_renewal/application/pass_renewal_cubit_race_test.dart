import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/state/submission.dart';
import 'package:parking_management/features/pass_renewal/application/pass_renewal_cubit.dart';
import 'package:parking_management/features/pass_renewal/domain/entities/pass_renewal_checkout.dart';
import 'package:parking_management/features/pass_renewal/domain/entities/pass_renewal_offer.dart';

import '../../../helpers/fake_pass_renewal_repository.dart';
import '../../../helpers/gate.dart';

class _GatedRepository extends FakePassRenewalRepository {
  _GatedRepository() : super(offer: sampleOffer());

  final reads = Gate();
  final writes = Gate();

  @override
  Future<PassRenewalOffer?> load(String token) async {
    final result = await super.load(token);
    await reads.pass();
    return result;
  }

  @override
  Future<PassRenewalCheckout> startPayment(String token) async {
    final checkout = await super.startPayment(token);
    await writes.pass();
    return checkout;
  }
}

void main() {
  late _GatedRepository repository;
  late PassRenewalCubit cubit;

  setUp(() async {
    repository = _GatedRepository();
    cubit = PassRenewalCubit(repository);
    await cubit.load('token');
  });

  tearDown(() => cubit.close());

  PassRenewalReady ready() => cubit.state as PassRenewalReady;

  test('Security: a double tap starts one payment', () async {
    repository.writes.hold();
    final first = cubit.pay('token');
    final second = cubit.pay('token');
    await pumpEventQueue();
    while (repository.writes.waiting > 0) {
      repository.writes.release();
    }
    await Future.wait([first, second]);

    expect(repository.paymentCalls, 1);
    expect(ready().submission, isA<SubmissionSucceeded<PassRenewalCheckout>>());
  });

  test('Security: a paid offer is never shown as open again', () async {
    repository.writes.hold();
    final paying = cubit.pay('token');
    await pumpEventQueue();
    repository.offer = sampleOffer(status: PassRenewalStatus.paid);
    cubit.track('token');
    await pumpEventQueue();
    repository.writes.release();
    await paying;

    expect(ready().offer.status.isPaid, isTrue);
  });

  test('Security: a slow poll never reverts a paid offer', () {
    fakeAsync((async) {
      final local = _GatedRepository();
      final renewal = PassRenewalCubit(local);
      unawaited(renewal.load('token'));
      async.flushMicrotasks();
      local.reads.hold();
      renewal.track('token');
      async.flushMicrotasks();
      local.offer = sampleOffer(status: PassRenewalStatus.paid);
      async.elapse(const Duration(seconds: 3));
      local.reads.release(1);
      async.flushMicrotasks();
      local.reads.release();
      async.flushMicrotasks();

      expect((renewal.state as PassRenewalReady).offer.status.isPaid, isTrue);
      unawaited(renewal.close());
    });
  });
}
