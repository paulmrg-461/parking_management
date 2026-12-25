import 'package:cross_file/cross_file.dart';
import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/receipt/evidence_link.dart';
import '../../../core/receipt/feedback_link.dart';
import '../../damage_comparison/application/attach_exit_evidence.dart';
import '../../evidence/application/evidence_link_resolver.dart';
import '../../feedback/application/feedback_link_resolver.dart';
import '../../invoicing/application/issue_fiscal_document.dart';
import '../../invoicing/domain/entities/fiscal_customer.dart';
import '../../invoicing/domain/entities/fiscal_outcome.dart';
import '../../invoicing/domain/entities/fiscal_settings.dart';
import '../../loyalty/domain/entities/loyalty_status.dart';
import '../domain/entities/check_out_receipt.dart';
import 'best_effort.dart';
import 'desk_options_service.dart';

/// What happened to the optional exit photos of a paid session.
enum ExitPhotosOutcome { none, saved, failed, skippedOffline }

/// Everything the receipt of a closed session shows.
class CheckOutOutcome extends Equatable {
  const CheckOutOutcome({
    required this.receipt,
    this.exitPhotos = ExitPhotosOutcome.none,
    this.fiscal = const FiscalNotApplicable(),
    this.loyalty,
    this.evidenceUrl,
    this.feedbackUrl,
  });

  final CheckOutReceipt receipt;
  final ExitPhotosOutcome exitPhotos;
  final FiscalOutcome fiscal;
  final LoyaltyStatus? loyalty;
  final String? evidenceUrl;
  final String? feedbackUrl;

  @override
  List<Object?> get props => [
    receipt,
    exitPhotos,
    fiscal,
    loyalty,
    evidenceUrl,
    feedbackUrl,
  ];
}

/// Exit photos of one session and the reference that makes their upload
/// idempotent.
typedef ExitPhotos = ({List<XFile> files, String clientRef});

/// Optional work after the payment: exit photos, fiscal document, loyalty
/// progress and receipt links. The money is already recorded, so it NEVER
/// throws: a step that fails is just missing from the outcome, except the
/// fiscal document, whose failure the operator has to know.
class CheckOutFollowUp {
  const CheckOutFollowUp({
    this.desk,
    this.attachEvidence,
    this.issueFiscal,
    this.evidenceLinks,
    this.feedbackLinks,
    this.isOnline = _alwaysOnline,
  });

  final DeskOptionsService? desk;
  final AttachExitEvidence? attachEvidence;
  final IssueFiscalDocument? issueFiscal;
  final EvidenceLinkResolver? evidenceLinks;
  final FeedbackLinkResolver? feedbackLinks;
  final bool Function() isOnline;

  static bool _alwaysOnline() => true;

  Future<CheckOutOutcome> call(
    CheckOutReceipt receipt, {
    ExitPhotos? photos,
    FiscalConfig? fiscal,
    FiscalCustomer? customer,
    bool customerLost = false,
    UnexpectedErrorSink? onUnexpected,
  }) async {
    final exitPhotos = await _attach(receipt, photos);
    final document = customerLost && (fiscal?.enabled ?? false)
        ? _withoutCustomer(receipt.id, fiscal!)
        : await issueFiscal?.forSession(
            receipt.id,
            config: fiscal,
            customer: customer,
            online: isOnline(),
            paymentQueued: receipt.pendingSync,
            onUnexpected: onUnexpected,
          );
    return CheckOutOutcome(
      receipt: receipt,
      exitPhotos: exitPhotos,
      fiscal: document ?? const FiscalNotApplicable(),
      loyalty: await desk?.loyaltyStatus(receipt.plate),
      evidenceUrl: await bestEffort(() => _evidenceUrl(receipt)),
      feedbackUrl: await bestEffort(() => _feedbackUrl(receipt)),
    );
  }

  /// The buyer asked for an invoice and their data is gone: sending nothing
  /// leaves the operator time to type it again, while a POS document issued
  /// now could not be replaced.
  static FiscalNotIssued _withoutCustomer(int sessionId, FiscalConfig config) =>
      FiscalNotIssued.of(
        FiscalRequest(
          source: FiscalSource.session,
          sourceId: sessionId,
          config: config,
        ),
        const ValidationFailure('', FiscalNotIssued.customerLostCode),
      );

  Future<ExitPhotosOutcome> _attach(
    CheckOutReceipt receipt,
    ExitPhotos? photos,
  ) async {
    if (photos == null) {
      return ExitPhotosOutcome.none;
    }
    if (receipt.pendingSync) {
      return ExitPhotosOutcome.skippedOffline;
    }
    final attach = attachEvidence;
    if (attach == null) {
      return ExitPhotosOutcome.none;
    }
    final count = await attach(
      sessionId: receipt.id,
      photos: photos.files,
      clientRef: photos.clientRef,
    );
    return count == null ? ExitPhotosOutcome.failed : ExitPhotosOutcome.saved;
  }

  /// Token link when a resolver is wired, legacy session link otherwise.
  Future<String?> _evidenceUrl(CheckOutReceipt receipt) async {
    if (receipt.pendingSync) {
      return null;
    }
    final links = evidenceLinks;
    return links == null
        ? publicEvidenceUrl(receipt.id)
        : links.urlFor(receipt.id);
  }

  Future<String?> _feedbackUrl(CheckOutReceipt receipt) async {
    if (receipt.pendingSync) {
      return null;
    }
    final links = feedbackLinks;
    return links == null
        ? publicFeedbackUrl(receipt.id, plate: receipt.plate)
        : links.urlFor(receipt.id, plate: receipt.plate);
  }
}
