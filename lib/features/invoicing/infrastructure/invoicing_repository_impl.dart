import 'dart:convert';

import '../../../core/error/failure.dart';
import '../../../core/pagination/paged_result.dart';
import '../../../core/sync/pending_mutation.dart';
import '../../../core/sync/sync_outbox.dart';
import '../domain/entities/fiscal_customer.dart';
import '../domain/entities/fiscal_document.dart';
import '../domain/entities/fiscal_outcome.dart';
import '../domain/entities/fiscal_resolution.dart';
import '../domain/entities/fiscal_settings.dart';
import '../domain/entities/uninvoiced_payment.dart';
import '../domain/repositories/invoicing_repository.dart';
import 'invoicing_remote_data_source.dart';

class InvoicingRepositoryImpl implements InvoicingRepository {
  InvoicingRepositoryImpl(this._remote, this._outbox);

  final InvoicingRemoteDataSource _remote;
  final SyncOutbox _outbox;

  @override
  Future<FiscalConfig> config() => _remote.config();

  @override
  Future<FiscalSettings> settings() => _remote.settings();

  @override
  Future<FiscalSettings> saveSettings(FiscalSettings settings) =>
      _remote.saveSettings(settings);

  @override
  Future<List<FiscalResolution>> resolutions() => _remote.resolutions();

  @override
  Future<FiscalResolution> saveResolution(FiscalResolution resolution) =>
      _remote.saveResolution(resolution);

  @override
  Future<PagedResult<FiscalDocument>> documents({
    FiscalStatus? status,
    int limit = 50,
    int offset = 0,
  }) => _remote.documents(status: status, limit: limit, offset: offset);

  @override
  Future<FiscalDocSummary> retry(int id, {FiscalCustomer? customer}) =>
      _remote.retry(id, customer: customer);

  @override
  Future<FiscalDocSummary> requestCreditNote(int id, String reason) =>
      _remote.requestCreditNote(id, reason);

  @override
  Future<FiscalDocSummary> issueForSession(
    int sessionId, {
    FiscalCustomer? customer,
  }) => _remote.issueForSession(sessionId, customer: customer);

  @override
  Future<FiscalDocSummary> issueForPassPayment(
    int paymentId, {
    FiscalCustomer? customer,
  }) => _remote.issueForPassPayment(paymentId, customer: customer);

  @override
  Future<FiscalDocSummary?> documentForSession(int sessionId) =>
      _remote.documentForSession(sessionId);

  @override
  Future<KeepCustomerResult> keepCustomer(
    FiscalRequest request, {
    bool isQueued = false,
  }) async {
    if (!isQueued) {
      try {
        return await _remote.requestInvoice(request);
      } on FiscalRpcMissingFailure {
        return const KeepCustomerResult(KeptCustomer.no);
      } on ValidationFailure {
        rethrow;
      } on Failure {
        // No answer or no session: the queue sends it when it can.
      }
    }
    await _enqueue(request);
    return const KeepCustomerResult(KeptCustomer.onDevice);
  }

  /// One entry per source: a retry replaces the customer that was waiting.
  Future<void> _enqueue(FiscalRequest request) async {
    final payload = jsonEncode({
      'source_kind': request.source.wire,
      'lot_id': request.lotId,
      'customer': request.customer!.toJson(),
    });
    for (final entry in await _outbox.listPending()) {
      final queued = entry.value;
      if (queued.entityType == MutationEntity.fiscalRequest &&
          queued.entityId == request.sourceId &&
          queued.decodePayload()['source_kind'] == request.source.wire) {
        await _outbox.replace(entry.key, queued.withPayload(payload));
        return;
      }
    }
    await _outbox.enqueue(
      PendingMutation(
        entityType: MutationEntity.fiscalRequest,
        operation: MutationOperation.create,
        entityId: request.sourceId,
        payloadJson: payload,
        enqueuedAt: DateTime.now().toUtc(),
      ),
    );
  }

  @override
  Future<List<UninvoicedPassPayment>> uninvoicedPassPayments() async {
    try {
      return await _remote.uninvoicedPassPayments();
    } on FiscalRpcMissingFailure {
      return const [];
    }
  }
}
