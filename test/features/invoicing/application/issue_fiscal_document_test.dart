import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/invoicing/application/issue_fiscal_document.dart';
import 'package:parking_management/features/invoicing/domain/entities/fiscal_customer.dart';
import 'package:parking_management/features/invoicing/domain/entities/fiscal_outcome.dart';
import 'package:parking_management/features/invoicing/domain/entities/fiscal_settings.dart';

import '../../../helpers/fake_invoicing_repository.dart';

const _onRequest = FiscalConfig(mode: FiscalMode.onRequest);
const _always = FiscalConfig(mode: FiscalMode.always, hasPosResolution: true);
const _off = FiscalConfig(mode: FiscalMode.off);
const _customer = FiscalCustomer(
  documentType: FiscalIdType.cc,
  documentNumber: '12345',
  name: 'Ana',
);

ValidationFailure _code(String code) => ValidationFailure(code, code);

void main() {
  late FakeInvoicingRepository repository;
  late IssueFiscalDocument useCase;

  setUp(() {
    repository = FakeInvoicingRepository();
    useCase = IssueFiscalDocument(repository);
  });

  Future<FiscalNotIssued> failWith(
    Object error, {
    FiscalConfig config = _onRequest,
    FiscalCustomer? customer = _customer,
  }) async {
    repository.writeError = error;
    return await useCase.forSession(3, config: config, customer: customer)
        as FiscalNotIssued;
  }

  test('Success: answers with the document', () async {
    final outcome = await useCase.forSession(3, config: _onRequest);

    expect(outcome.document?.fullNumber, 'SETP7');
    expect(outcome.needsAttention, isFalse);
    expect(repository.issueCalls, 1);
  });

  test('Success: a pass payment issues through the same guard', () async {
    final outcome = await useCase.forPassPayment(9, config: _onRequest);

    expect(outcome, isA<FiscalIssued>());
    expect(repository.issueCalls, 1);
  });

  group('nothing to issue is silent', () {
    test('Success: the mode is off', () async {
      expect(
        await useCase.forSession(3, config: _off),
        const FiscalNotApplicable(),
      );
      expect(repository.issueCalls, 0);
    });

    test('Success: offline or with the payment queued', () async {
      expect(
        await useCase.forSession(3, config: _onRequest, online: false),
        const FiscalNotApplicable(),
      );
      expect(
        await useCase.forSession(3, config: _onRequest, paymentQueued: true),
        const FiscalNotApplicable(),
      );
      expect(repository.issueCalls, 0);
    });

    for (final code in [
      'FiscalNotEnabledError',
      'FiscalSourceNotBillableError',
      'FiscalResolutionMissingError',
    ]) {
      test('Success: the sale takes no document ($code)', () async {
        repository.writeError = _code(code);

        expect(
          await useCase.forSession(3, config: _onRequest),
          const FiscalNotApplicable(),
        );
      });
    }
  });

  group('typed customer data never vanishes', () {
    test('Failure: the mode is off', () async {
      final outcome = await useCase.forSession(
        3,
        config: _off,
        customer: _customer,
      );

      expect(outcome, isA<FiscalNotIssued>());
      expect(repository.issueCalls, 0);
    });

    test('Failure: offline, nothing was sent', () async {
      final outcome = await useCase.forSession(
        3,
        config: _onRequest,
        customer: _customer,
        online: false,
      ) as FiscalNotIssued;

      expect(outcome.kind, FiscalFailureKind.offline);
      expect(outcome.request.customer, _customer);
      expect(outcome.canRetry, isTrue);
      expect(repository.issueCalls, 0);
    });

    test('Failure: a queued payment has no retry yet', () async {
      final outcome = await useCase.forSession(
        3,
        config: _always,
        customer: _customer,
        paymentQueued: true,
      ) as FiscalNotIssued;

      expect(outcome.kind, FiscalFailureKind.paymentQueued);
      expect(outcome.canRetry, isFalse);
      expect(outcome.serverWillIssuePos, isTrue);
      expect(repository.issueCalls, 0);
    });

    test('Failure: a sale that takes no document says so', () async {
      final outcome = await failWith(
        _code('FiscalSourceNotBillableError'),
        config: _always,
      );

      expect(outcome.canRetry, isFalse);
      expect(outcome.serverWillIssuePos, isFalse);
    });

    test('Failure: the server answered with an earlier POS document', () async {
      final outcome = await useCase.forSession(
        3,
        config: _always,
        customer: _customer,
      ) as FiscalIssued;

      expect(outcome.customerIgnored, isTrue);
      expect(outcome.needsAttention, isTrue);
    });

    test('Success: an invoice carries them', () async {
      repository.issued = sampleInvoice;

      final outcome = await useCase.forSession(
        3,
        config: _always,
        customer: _customer,
      );

      expect(outcome.needsAttention, isFalse);
    });

    test('Failure: an invalid customer is not sent', () async {
      final outcome = await useCase.forSession(
        3,
        config: _onRequest,
        customer: const FiscalCustomer(
          documentType: FiscalIdType.cc,
          documentNumber: '1',
          name: 'A',
        ),
      );

      expect(
        (outcome as FiscalNotIssued).failure.code,
        'InvalidFiscalCustomerError',
      );
      expect(repository.issueCalls, 0);
    });
  });

  group('failures', () {
    test('Failure: a typed code is a refusal', () async {
      final outcome = await failWith(
        _code('FiscalResolutionExpiredError'),
        customer: null,
      );

      expect(outcome.kind, FiscalFailureKind.rejected);
      expect(outcome.failure.code, 'FiscalResolutionExpiredError');
      expect(outcome.canRetry, isTrue);
    });

    for (final error in [
      const NetworkFailure('timeout'),
      const ServerFailure('gateway'),
      const ValidationFailure('bad gateway'),
      StateError('malformed response'),
    ]) {
      test('Failure: no usable answer is unconfirmed ($error)', () async {
        final outcome = await failWith(error, customer: null);

        expect(outcome.kind, FiscalFailureKind.unconfirmed);
        expect(outcome.canRetry, isTrue);
      });
    }

    test('Failure: an unexpected error is handed over', () async {
      final errors = <Object>[];
      repository.writeError = StateError('malformed response');

      await useCase.forSession(
        3,
        config: _onRequest,
        onUnexpected: (error, _) => errors.add(error),
      );

      expect(errors, [isStateError]);
    });

    test('Success: "always" announces the later POS document', () async {
      const lost = NetworkFailure('timeout');

      expect((await failWith(lost, config: _always)).serverWillIssuePos, true);
      expect((await failWith(lost)).serverWillIssuePos, false);
      expect(
        (await failWith(
          _code('FiscalResolutionExhaustedError'),
          config: _always,
          customer: null,
        )).serverWillIssuePos,
        false,
      );
    });
  });

  group('retry', () {
    test('Success: sends the same request', () async {
      final failed = await failWith(const NetworkFailure('timeout'));
      repository
        ..writeError = null
        ..issued = sampleInvoice;

      final outcome = await useCase.retry(failed.request);

      expect(outcome.document?.fullNumber, 'FE8');
      expect(repository.lastCustomer, _customer);
      expect(repository.issueCalls, 2);
    });

    test('Security: a refusal is told, never silent', () async {
      final failed = await failWith(
        const NetworkFailure('timeout'),
        customer: null,
      );
      repository.writeError = _code('FiscalSourceNotBillableError');

      expect(await useCase.retry(failed.request), isA<FiscalNotIssued>());
    });
  });

  group('the customer is left for the server', () {
    const onServer = KeepCustomerResult(KeptCustomer.onServer);
    const onDevice = KeepCustomerResult(KeptCustomer.onDevice);

    test('Success: a refused invoice keeps it, with the lot of the '
        'payment', () async {
      repository.keepResult = onServer;
      useCase = IssueFiscalDocument(repository, activeLot: () => 4);

      final outcome = await failWith(
        _code('FiscalResolutionMissingError'),
        config: _always,
      );

      final (request, isQueued) = repository.kept.single;
      expect((request.sourceId, request.lotId, isQueued), (3, 4, false));
      expect(request.customer, _customer);
      expect(outcome.kept, KeptCustomer.onServer);
      expect(outcome.serverWillIssuePos, isFalse);
      expect(outcome.canRetry, isTrue);
    });

    test('Success: a queued payment queues it too', () async {
      repository.keepResult = onDevice;

      final outcome = await useCase.forSession(
        3,
        config: _always,
        customer: _customer,
        paymentQueued: true,
      ) as FiscalNotIssued;

      expect(repository.kept.single.$2, isTrue);
      expect(outcome.kept, KeptCustomer.onDevice);
      // Both reach the server together.
      expect(outcome.serverWillIssuePos, isFalse);
    });

    test('Failure: kept only here, the server may still go first', () async {
      repository.keepResult = onDevice;

      final outcome = await failWith(
        const NetworkFailure('timeout'),
        config: _always,
      );

      expect(outcome.serverWillIssuePos, isTrue);
    });

    test('Success: a lost answer shows the document that exists', () async {
      repository.keepResult = KeepCustomerResult(
        KeptCustomer.no,
        document: sampleInvoice,
      );
      repository.writeError = const NetworkFailure('timeout');

      final outcome = await useCase.forSession(
        3,
        config: _onRequest,
        customer: _customer,
      );

      expect(outcome.document?.fullNumber, 'FE8');
      expect(outcome.needsAttention, isFalse);
    });

    test('Failure: not being able to keep it changes nothing else', () async {
      for (final error in [_code('InvalidDataError'), StateError('broken')]) {
        repository.keepError = error;

        final outcome = await failWith(_code('FiscalResolutionMissingError'));

        expect(outcome.kept, KeptCustomer.no);
        expect(outcome.failure.code, 'FiscalResolutionMissingError');
      }
    });

    test('Security: nothing is kept without need', () async {
      await failWith(const NetworkFailure('timeout'), customer: null);
      await failWith(_code('FiscalSourceNotBillableError'));
      await failWith(const NetworkFailure('timeout'), config: _off);
      await failWith(
        const NetworkFailure('timeout'),
        customer: const FiscalCustomer(
          documentType: FiscalIdType.cc,
          documentNumber: '1',
          name: 'A',
        ),
      );
      repository.writeError = null;
      await useCase.forSession(3, config: _onRequest, customer: _customer);

      expect(repository.kept, isEmpty);
    });
  });
}
