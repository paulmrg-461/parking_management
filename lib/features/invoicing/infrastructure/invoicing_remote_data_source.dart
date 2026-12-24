import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/error/failure.dart';
import '../../../core/network/supabase_error_mapper.dart';
import '../../../core/pagination/paged_result.dart';
import '../domain/entities/fiscal_customer.dart';
import '../domain/entities/fiscal_document.dart';
import '../domain/entities/fiscal_outcome.dart';
import '../domain/entities/fiscal_resolution.dart';
import '../domain/entities/fiscal_settings.dart';
import '../domain/entities/uninvoiced_payment.dart';

abstract class InvoicingRemoteDataSource {
  Future<FiscalConfig> config();
  Future<FiscalSettings> settings();
  Future<FiscalSettings> saveSettings(FiscalSettings settings);
  Future<List<FiscalResolution>> resolutions();
  Future<FiscalResolution> saveResolution(FiscalResolution resolution);
  Future<PagedResult<FiscalDocument>> documents({
    FiscalStatus? status,
    int limit,
    int offset,
  });
  Future<FiscalDocSummary> retry(int id, {FiscalCustomer? customer});
  Future<FiscalDocSummary> requestCreditNote(int id, String reason);
  Future<FiscalDocSummary> issueForSession(
    int sessionId, {
    FiscalCustomer? customer,
  });
  Future<FiscalDocSummary> issueForPassPayment(
    int paymentId, {
    FiscalCustomer? customer,
  });
  Future<FiscalDocSummary?> documentForSession(int sessionId);
  Future<KeepCustomerResult> requestInvoice(FiscalRequest request);
  Future<List<UninvoicedPassPayment>> uninvoicedPassPayments();
}

/// The database is older than the app and lacks the RPC.
class FiscalRpcMissingFailure extends ValidationFailure {
  const FiscalRpcMissingFailure() : super('FiscalRpcMissingError');
}

/// Name of a source in the RPCs and in the offline queue.
extension FiscalSourceWire on FiscalSource {
  String get wire => switch (this) {
    FiscalSource.session => 'session',
    FiscalSource.passPayment => 'pass_payment',
  };

  static FiscalSource parse(String value) =>
      FiscalSource.values.firstWhere((source) => source.wire == value);
}

class SupabaseInvoicingRemoteDataSource implements InvoicingRemoteDataSource {
  SupabaseInvoicingRemoteDataSource(this._client);

  final SupabaseClient _client;

  @override
  Future<FiscalConfig> config() async {
    try {
      final result = await _client.rpc('fiscal_config');
      return FiscalConfig.fromJson(Map<String, dynamic>.from(result as Map));
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }

  @override
  Future<FiscalSettings> settings() async {
    try {
      final result = await _client.rpc('get_fiscal_settings');
      return FiscalSettings.fromJson(Map<String, dynamic>.from(result as Map));
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }

  @override
  Future<FiscalSettings> saveSettings(FiscalSettings settings) async {
    try {
      final result = await _client.rpc(
        'save_fiscal_settings',
        params: {'p_settings': settings.toJson()},
      );
      return FiscalSettings.fromJson(Map<String, dynamic>.from(result as Map));
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }

  @override
  Future<List<FiscalResolution>> resolutions() async {
    try {
      final result = await _client.rpc('list_fiscal_resolutions');
      return [
        for (final item in (result as List? ?? const []))
          if (item is Map)
            FiscalResolution.fromJson(Map<String, dynamic>.from(item)),
      ];
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }

  @override
  Future<FiscalResolution> saveResolution(FiscalResolution resolution) async {
    try {
      final result = await _client.rpc(
        'save_fiscal_resolution',
        params: {'p_resolution': resolution.toJson()},
      );
      return FiscalResolution.fromJson(
        Map<String, dynamic>.from(result as Map),
      );
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }

  @override
  Future<PagedResult<FiscalDocument>> documents({
    FiscalStatus? status,
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      final result = await _client.rpc(
        'list_fiscal_documents',
        params: {
          'p_status': status?.wire,
          'p_limit': limit,
          'p_offset': offset,
        },
      );
      final map = Map<String, dynamic>.from(result as Map);
      return PagedResult([
        for (final item in (map['items'] as List? ?? const []))
          if (item is Map)
            FiscalDocument.fromJson(Map<String, dynamic>.from(item)),
      ], total: (map['total'] as num?)?.toInt());
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }

  @override
  Future<FiscalDocSummary> retry(int id, {FiscalCustomer? customer}) async {
    try {
      final result = await _client.rpc(
        'retry_fiscal_document',
        params: {'p_document_id': id, 'p_customer': customer?.toJson()},
      );
      return FiscalDocSummary.fromJson(
        Map<String, dynamic>.from(result as Map),
      );
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }

  @override
  Future<FiscalDocSummary> requestCreditNote(int id, String reason) async {
    try {
      final result = await _client.rpc(
        'request_credit_note',
        params: {'p_document_id': id, 'p_reason': reason},
      );
      return FiscalDocSummary.fromJson(
        Map<String, dynamic>.from(result as Map),
      );
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }

  @override
  Future<FiscalDocSummary> issueForSession(
    int sessionId, {
    FiscalCustomer? customer,
  }) => _issue(FiscalSource.session, sessionId, customer);

  @override
  Future<FiscalDocSummary> issueForPassPayment(
    int paymentId, {
    FiscalCustomer? customer,
  }) => _issue(FiscalSource.passPayment, paymentId, customer);

  Future<FiscalDocSummary> _issue(
    FiscalSource source,
    int id,
    FiscalCustomer? customer,
  ) async {
    try {
      final result = await _client.rpc(
        'issue_fiscal_document',
        params: {
          'p_source_kind': source.wire,
          'p_source_id': id,
          'p_customer': customer?.toJson(),
        },
      );
      return FiscalDocSummary.fromJson(
        Map<String, dynamic>.from(result as Map),
      );
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }

  @override
  Future<FiscalDocSummary?> documentForSession(int sessionId) async {
    try {
      final result = await _client.rpc(
        'fiscal_document_for_session',
        params: {'p_session_id': sessionId},
      );
      if (result is! Map) {
        return null;
      }
      return FiscalDocSummary.fromJson(Map<String, dynamic>.from(result));
    } catch (error) {
      throw mapSupabaseError(error);
    }
  }

  @override
  Future<KeepCustomerResult> requestInvoice(FiscalRequest request) async {
    try {
      final result = await _client.rpc(
        'request_fiscal_invoice',
        params: {
          'p_source_kind': request.source.wire,
          'p_source_id': request.sourceId,
          'p_customer': request.customer?.toJson(),
          'p_lot_id': request.lotId,
        },
      );
      final map = Map<String, dynamic>.from(result as Map);
      final document = map['document'];
      return KeepCustomerResult(
        map['outcome'] == 'stored' ? KeptCustomer.onServer : KeptCustomer.no,
        document: document is Map
            ? FiscalDocSummary.fromJson(Map<String, dynamic>.from(document))
            : null,
      );
    } catch (error) {
      throw _mapOptionalRpc(error);
    }
  }

  @override
  Future<List<UninvoicedPassPayment>> uninvoicedPassPayments() async {
    try {
      final result = await _client.rpc('list_uninvoiced_pass_payments');
      return [
        for (final item in (result as List? ?? const []))
          UninvoicedPassPayment.fromJson(
            Map<String, dynamic>.from(item as Map),
          ),
      ];
    } catch (error) {
      throw _mapOptionalRpc(error);
    }
  }

  /// PGRST202: PostgREST knows no function with that name and parameters.
  static Failure _mapOptionalRpc(Object error) =>
      error is PostgrestException && error.code == 'PGRST202'
      ? const FiscalRpcMissingFailure()
      : mapSupabaseError(error);
}
