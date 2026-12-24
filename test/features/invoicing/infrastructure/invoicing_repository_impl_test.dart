import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/pagination/paged_result.dart';
import 'package:parking_management/core/sync/pending_mutation.dart';
import 'package:parking_management/features/invoicing/domain/entities/fiscal_customer.dart';
import 'package:parking_management/features/invoicing/domain/entities/fiscal_document.dart';
import 'package:parking_management/features/invoicing/domain/entities/fiscal_outcome.dart';
import 'package:parking_management/features/invoicing/domain/entities/fiscal_resolution.dart';
import 'package:parking_management/features/invoicing/domain/entities/fiscal_settings.dart';
import 'package:parking_management/features/invoicing/domain/entities/uninvoiced_payment.dart';
import 'package:parking_management/features/invoicing/infrastructure/fiscal_request_mutation_replayer.dart';
import 'package:parking_management/features/invoicing/infrastructure/invoicing_remote_data_source.dart';
import 'package:parking_management/features/invoicing/infrastructure/invoicing_repository_impl.dart';

import '../../../helpers/fake_invoicing_repository.dart';
import '../../../helpers/fake_sync_outbox.dart';

void main() {
  test('Success: every call delegates to the data source', () async {
    final repository = FakeInvoicingRepository();
    final impl = InvoicingRepositoryImpl(_Remote(repository), FakeSyncOutbox());

    final settings = await impl.settings();
    expect(settings.mode, FiscalMode.onRequest);
    expect((await impl.resolutions()).single.prefix, 'SETP');
    expect((await impl.documents()).items, isNotEmpty);
    expect((await impl.retry(7)).fullNumber, 'SETP7');
    expect((await impl.issueForSession(3)).documentId, 7);
  });

  group('keepCustomer', () {
    late FakeInvoicingRepository fake;
    late FakeSyncOutbox outbox;
    late _Remote remote;
    late InvoicingRepositoryImpl impl;

    setUp(() {
      fake = FakeInvoicingRepository()
        ..keepResult = const KeepCustomerResult(KeptCustomer.onServer);
      outbox = FakeSyncOutbox();
      remote = _Remote(fake);
      impl = InvoicingRepositoryImpl(remote, outbox);
    });

    test('Success: the server takes it, nothing stays here', () async {
      final result = await impl.keepCustomer(_request());

      expect(result.kept, KeptCustomer.onServer);
      expect(outbox.all, isEmpty);
    });

    test('Success: a queued payment never calls the server', () async {
      final result = await impl.keepCustomer(_request(), isQueued: true);

      expect(result.kept, KeptCustomer.onDevice);
      expect(fake.kept, isEmpty);
      final queued = outbox.all.single;
      expect(queued.entityType, MutationEntity.fiscalRequest);
      expect(queued.entityId, 3);
      expect(queued.decodePayload(), {
        'source_kind': 'session',
        'lot_id': 4,
        'customer': _customer.toJson(),
      });
    });

    for (final failure in const [
      NetworkFailure(),
      ServerFailure(),
      AuthenticationFailure(),
    ]) {
      test('Failure: ${failure.runtimeType} queues it', () async {
        fake.keepError = failure;

        expect(
          (await impl.keepCustomer(_request())).kept,
          KeptCustomer.onDevice,
        );
        expect(outbox.all, hasLength(1));
      });
    }

    test('Success: one entry per source, the last data wins', () async {
      await impl.keepCustomer(_request(), isQueued: true);
      await impl.keepCustomer(_request(name: 'Eva'), isQueued: true);
      await impl.keepCustomer(
        _request(source: FiscalSource.passPayment),
        isQueued: true,
      );

      expect(outbox.all, hasLength(2));
      expect(outbox.all.first.decodePayload()['customer']['name'], 'Eva');
    });

    test('Security: a refusal is not queued', () async {
      fake.keepError = const ValidationFailure('', 'FiscalSourceNotFoundError');

      await expectLater(
        impl.keepCustomer(_request()),
        throwsA(isA<ValidationFailure>()),
      );
      expect(outbox.all, isEmpty);
    });

    test('Failure: an older server keeps nothing and lists nothing', () async {
      fake.keepError = const FiscalRpcMissingFailure();

      expect((await impl.keepCustomer(_request())).kept, KeptCustomer.no);
      expect(outbox.all, isEmpty);
      expect(await impl.uninvoicedPassPayments(), isEmpty);
    });

    test('Success: the queued entry replays the same request', () async {
      await impl.keepCustomer(
        _request(source: FiscalSource.passPayment),
        isQueued: true,
      );
      // As it comes back from the disk.
      final stored = PendingMutation.fromJson(outbox.all.single.toJson());

      expect(await FiscalRequestMutationReplayer(remote).replay(stored), null);

      final (sent, _) = fake.kept.single;
      expect(sent, _request(source: FiscalSource.passPayment));
    });

    test('Failure: an older server makes the entry wait', () async {
      await impl.keepCustomer(_request(), isQueued: true);
      fake.keepError = const FiscalRpcMissingFailure();

      await expectLater(
        FiscalRequestMutationReplayer(remote).replay(outbox.all.single),
        throwsA(isA<ServerFailure>()),
      );
    });
  });
}

const _customer = FiscalCustomer(
  documentType: FiscalIdType.cc,
  documentNumber: '12345',
  name: 'Ana',
);

FiscalRequest _request({
  FiscalSource source = FiscalSource.session,
  String name = 'Ana',
}) => FiscalRequest(
  source: source,
  sourceId: 3,
  lotId: 4,
  customer: FiscalCustomer(
    documentType: _customer.documentType,
    documentNumber: _customer.documentNumber,
    name: name,
  ),
);

class _Remote implements InvoicingRemoteDataSource {
  _Remote(this.fake);
  final FakeInvoicingRepository fake;

  @override
  Future<FiscalConfig> config() => fake.config();
  @override
  Future<FiscalSettings> settings() => fake.settings();
  @override
  Future<FiscalSettings> saveSettings(FiscalSettings settings) =>
      fake.saveSettings(settings);
  @override
  Future<List<FiscalResolution>> resolutions() => fake.resolutions();
  @override
  Future<FiscalResolution> saveResolution(FiscalResolution resolution) =>
      fake.saveResolution(resolution);
  @override
  Future<PagedResult<FiscalDocument>> documents({
    FiscalStatus? status,
    int limit = 50,
    int offset = 0,
  }) => fake.documents(status: status, limit: limit, offset: offset);
  @override
  Future<FiscalDocSummary> retry(int id, {FiscalCustomer? customer}) =>
      fake.retry(id, customer: customer);
  @override
  Future<FiscalDocSummary> requestCreditNote(int id, String reason) =>
      fake.requestCreditNote(id, reason);
  @override
  Future<FiscalDocSummary> issueForSession(
    int sessionId, {
    FiscalCustomer? customer,
  }) => fake.issueForSession(sessionId, customer: customer);
  @override
  Future<FiscalDocSummary> issueForPassPayment(
    int paymentId, {
    FiscalCustomer? customer,
  }) => fake.issueForPassPayment(paymentId, customer: customer);
  @override
  Future<FiscalDocSummary?> documentForSession(int sessionId) =>
      fake.documentForSession(sessionId);
  @override
  Future<KeepCustomerResult> requestInvoice(FiscalRequest request) =>
      fake.keepCustomer(request);
  @override
  Future<List<UninvoicedPassPayment>> uninvoicedPassPayments() async =>
      fake.keepError == null
      ? fake.uninvoicedPassPayments()
      : throw fake.keepError!;
}
