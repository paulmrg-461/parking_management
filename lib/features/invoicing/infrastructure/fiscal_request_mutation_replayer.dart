import '../../../core/error/failure.dart';
import '../../../core/sync/mutation_replayer.dart';
import '../../../core/sync/pending_mutation.dart';
import '../domain/entities/fiscal_customer.dart';
import '../domain/entities/fiscal_outcome.dart';
import 'invoicing_remote_data_source.dart';

/// Sends the customer of an invoice that could not be issued on the spot. The
/// server accepts it before or after the check-out, and any number of times.
class FiscalRequestMutationReplayer extends MutationReplayer {
  FiscalRequestMutationReplayer(this._remote);

  final InvoicingRemoteDataSource _remote;

  @override
  MutationEntity get entity => MutationEntity.fiscalRequest;

  @override
  Future<int?> replay(PendingMutation mutation) async {
    final payload = mutation.decodePayload();
    try {
      await _remote.requestInvoice(
        FiscalRequest(
          source: FiscalSourceWire.parse(payload['source_kind'] as String),
          sourceId: mutation.entityId!,
          lotId: (payload['lot_id'] as num?)?.toInt(),
          customer: FiscalCustomer.fromJson(
            Map<String, dynamic>.from(payload['customer'] as Map),
          ),
        ),
      );
    } on FiscalRpcMissingFailure catch (failure) {
      // The database is not upgraded yet: wait instead of giving up.
      throw ServerFailure(failure.message);
    }
    return null;
  }
}
