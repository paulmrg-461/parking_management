import 'package:equatable/equatable.dart';

import '../../../../core/error/failure.dart';
import 'fiscal_customer.dart';
import 'fiscal_document.dart';
import 'fiscal_resolution.dart';
import 'fiscal_settings.dart';

enum FiscalSource { session, passPayment }

/// One document to issue. Sending it again is safe: the server keeps one live
/// document per [source] and [sourceId] and answers with it.
class FiscalRequest extends Equatable {
  const FiscalRequest({
    required this.source,
    required this.sourceId,
    this.config = const FiscalConfig(mode: FiscalMode.off),
    this.customer,
    this.lotId,
  });

  final FiscalSource source;
  final int sourceId;

  /// Lot of the payment, fixed when it was made: the customer may be sent
  /// later, with another lot selected.
  final int? lotId;
  final FiscalConfig config;

  /// What the operator typed for the invoice; null for a final consumer.
  final FiscalCustomer? customer;

  FiscalRequest copyWith({FiscalCustomer? customer, int? lotId}) =>
      FiscalRequest(
        source: source,
        sourceId: sourceId,
        config: config,
        customer: customer ?? this.customer,
        lotId: lotId ?? this.lotId,
      );

  @override
  List<Object?> get props => [source, sourceId, config, customer, lotId];
}

/// Where the typed customer waits for an invoice that is not issued yet.
enum KeptCustomer {
  /// Only on the screen.
  no,

  /// In the offline queue of this device.
  onDevice,

  /// On the server, which issues the invoice with it.
  onServer,
}

/// Answer to keeping a customer: where it is, or the [document] the source
/// already had.
class KeepCustomerResult extends Equatable {
  const KeepCustomerResult(this.kept, {this.document});

  final KeptCustomer kept;
  final FiscalDocSummary? document;

  @override
  List<Object?> get props => [kept, document];
}

/// What happened to the document of a payment that is already saved.
sealed class FiscalOutcome extends Equatable {
  const FiscalOutcome();

  /// The document to print, when there is one.
  FiscalDocSummary? get document => null;

  /// Whether the operator has to know.
  bool get needsAttention => false;

  @override
  List<Object?> get props => const [];
}

/// Nothing to issue and nothing was typed: invoicing off, offline, or a sale
/// that takes no document.
final class FiscalNotApplicable extends FiscalOutcome {
  const FiscalNotApplicable();
}

final class FiscalIssued extends FiscalOutcome {
  const FiscalIssued(this.request, this.document);

  final FiscalRequest request;

  @override
  final FiscalDocSummary document;

  /// The payment already had a POS document, so the server answered with it and
  /// ignored the customer that was typed.
  bool get customerIgnored =>
      request.customer != null && document.docType != FiscalDocType.invoice;

  @override
  bool get needsAttention => customerIgnored;

  @override
  List<Object?> get props => [request, document];
}

enum FiscalFailureKind {
  /// The payment waits in the outbox: the server cannot invoice it yet.
  paymentQueued,

  /// The request never left the device.
  offline,

  /// The server answered no.
  rejected,

  /// No usable answer: the document may exist.
  unconfirmed,
}

final class FiscalNotIssued extends FiscalOutcome {
  const FiscalNotIssued(
    this.request,
    this.failure,
    this.kind, {
    this.kept = KeptCustomer.no,
  });

  /// Reads from [failure] whether the server really refused.
  FiscalNotIssued.of(FiscalRequest request, Failure failure)
    : this(
        request,
        failure,
        _isRejection(failure)
            ? FiscalFailureKind.rejected
            : FiscalFailureKind.unconfirmed,
      );

  final FiscalRequest request;
  final Failure failure;
  final FiscalFailureKind kind;
  final KeptCustomer kept;

  FiscalNotIssued keptAt(KeptCustomer place) =>
      FiscalNotIssued(request, failure, kind, kept: place);

  /// The invoice was never requested: the customer typed for it was lost.
  static const customerLostCode = 'FiscalCustomerLostError';

  /// The customer can still be used by the server later.
  bool get canKeepCustomer =>
      (request.customer?.isValid ?? false) &&
      request.config.enabled &&
      !isFinal;

  /// No document exists for this sale and none will.
  bool get isFinal =>
      kind == FiscalFailureKind.rejected && _finalCodes.contains(failure.code);

  bool get canRetry =>
      kind != FiscalFailureKind.paymentQueued &&
      !isFinal &&
      failure.code != customerLostCode &&
      failure.code != 'InvalidFiscalCustomerError';

  /// No customer was typed and no document was due: offline, invoicing off, a
  /// free or exempt sale, or a lot that only invoices on request and has no
  /// numbering for POS documents.
  bool get nothingExpected =>
      request.customer == null &&
      switch (kind) {
        FiscalFailureKind.paymentQueued || FiscalFailureKind.offline => true,
        FiscalFailureKind.rejected =>
          isFinal ||
              (failure.code == 'FiscalResolutionMissingError' &&
                  request.config.mode == FiscalMode.onRequest),
        FiscalFailureKind.unconfirmed => false,
      };

  /// In this mode the server later issues a POS document on its own, without
  /// the customer, for a payment that still has none. Not when it has the
  /// customer, or will get it together with the queued payment.
  bool get serverWillIssuePos =>
      !isFinal &&
      kept != KeptCustomer.onServer &&
      !(kept == KeptCustomer.onDevice &&
          kind == FiscalFailureKind.paymentQueued) &&
      request.config.mode == FiscalMode.always &&
      request.config.hasPosResolution &&
      !(request.customer == null && _resolutionCodes.contains(failure.code));

  @override
  bool get needsAttention => true;

  static bool _isRejection(Failure failure) =>
      failure is! NetworkFailure &&
      failure.code != null &&
      failure.code != ClientFailureCodes.unexpected;

  static const _finalCodes = {
    'FiscalNotEnabledError',
    'FiscalUnavailableError',
    'FiscalSourceNotBillableError',
  };

  static const _resolutionCodes = {
    'FiscalResolutionMissingError',
    'FiscalResolutionExpiredError',
    'FiscalResolutionExhaustedError',
  };

  @override
  List<Object?> get props => [request, failure, kind, kept];
}
