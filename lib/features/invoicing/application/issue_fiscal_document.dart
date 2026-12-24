import '../../../core/error/failure.dart';
import '../domain/entities/fiscal_customer.dart';
import '../domain/entities/fiscal_document.dart';
import '../domain/entities/fiscal_outcome.dart';
import '../domain/entities/fiscal_settings.dart';
import '../domain/repositories/invoicing_repository.dart';

typedef UnexpectedErrorSink = void Function(Object error, StackTrace stack);

/// Issues the fiscal document after a check-out or pass charge. The money is
/// already saved, so it NEVER throws: the outcome says whether there is a
/// document, there is nothing to issue, or it failed and why.
///
/// Offline and with invoicing off nothing is sent. That is silent, unless the
/// operator typed customer data: then it is a failure, so it is not lost.
class IssueFiscalDocument {
  const IssueFiscalDocument(this._repository);

  final InvoicingRepository _repository;

  /// [paymentQueued]: the check-out waits in the outbox, so the server does not
  /// have it yet.
  Future<FiscalOutcome> forSession(
    int sessionId, {
    FiscalConfig? config,
    FiscalCustomer? customer,
    bool online = true,
    bool paymentQueued = false,
    UnexpectedErrorSink? onUnexpected,
  }) => _first(
    FiscalRequest(
      source: FiscalSource.session,
      sourceId: sessionId,
      config: config ?? _off,
      customer: customer,
    ),
    blocked: switch ((paymentQueued, online)) {
      (true, _) => FiscalFailureKind.paymentQueued,
      (_, false) => FiscalFailureKind.offline,
      _ => null,
    },
    onUnexpected: onUnexpected,
  );

  Future<FiscalOutcome> forPassPayment(
    int paymentId, {
    FiscalConfig? config,
    FiscalCustomer? customer,
    bool online = true,
    UnexpectedErrorSink? onUnexpected,
  }) => _first(
    FiscalRequest(
      source: FiscalSource.passPayment,
      sourceId: paymentId,
      config: config ?? _off,
      customer: customer,
    ),
    blocked: online ? null : FiscalFailureKind.offline,
    onUnexpected: onUnexpected,
  );

  /// Sends [request] again and always says how it went. It cannot create a
  /// second document: the server answers a repeated request with the one it
  /// already has.
  Future<FiscalOutcome> retry(
    FiscalRequest request, {
    UnexpectedErrorSink? onUnexpected,
  }) async {
    if (!request.config.enabled) {
      return FiscalNotIssued.of(request, _notEnabled);
    }
    if (!(request.customer?.isValid ?? true)) {
      return FiscalNotIssued.of(request, _badCustomer);
    }
    try {
      return FiscalIssued(request, await _send(request));
    } on Failure catch (failure) {
      return FiscalNotIssued.of(request, failure);
    } catch (error, stack) {
      onUnexpected?.call(error, stack);
      return FiscalNotIssued.of(request, _unexpected);
    }
  }

  Future<FiscalOutcome> _first(
    FiscalRequest request, {
    FiscalFailureKind? blocked,
    UnexpectedErrorSink? onUnexpected,
  }) async {
    final outcome = blocked == null
        ? await retry(request, onUnexpected: onUnexpected)
        : FiscalNotIssued(request, const NetworkFailure(), blocked);
    return outcome is FiscalNotIssued && outcome.nothingExpected
        ? const FiscalNotApplicable()
        : outcome;
  }

  Future<FiscalDocSummary> _send(FiscalRequest request) =>
      switch (request.source) {
        FiscalSource.session => _repository.issueForSession(
          request.sourceId,
          customer: request.customer,
        ),
        FiscalSource.passPayment => _repository.issueForPassPayment(
          request.sourceId,
          customer: request.customer,
        ),
      };

  static const _off = FiscalConfig(mode: FiscalMode.off);
  static const _notEnabled = ValidationFailure('', 'FiscalNotEnabledError');
  static const _badCustomer = ValidationFailure(
    '',
    'InvalidFiscalCustomerError',
  );
  static const _unexpected = ValidationFailure(
    '',
    ClientFailureCodes.unexpected,
  );
}
