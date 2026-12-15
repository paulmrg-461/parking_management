import '../../../core/widgets/receipt_card.dart';
import '../../invoicing/domain/entities/fiscal_document.dart';
import '../../invoicing/domain/entities/fiscal_resolution.dart';
import '../../loyalty/domain/entities/loyalty_status.dart';
import '../../pricing/domain/entities/fare_pricing.dart';
import '../domain/entities/check_out_receipt.dart';

String? _pricingLabel(FarePricing? pricing) {
  if (pricing == null) {
    return null;
  }
  final percent = (pricing.multiplierBps / 100).toStringAsFixed(
    pricing.multiplierBps % 100 == 0 ? 0 : 2,
  );
  return '${pricing.ruleName} x$percent';
}

ReceiptData checkOutReceiptData(
  CheckOutReceipt receipt,
  String? evidenceUrl, {
  String? feedbackUrl,
  FiscalDocSummary? fiscal,
  LoyaltyStatus? loyalty,
}) => ReceiptData(
  kind: ReceiptKind.checkOut,
  plate: receipt.plate,
  entryTime: receipt.entryTime,
  exitTime: receipt.exitTime,
  amountCharged: receipt.amountCharged,
  ticketNumber: receipt.ticketNumber,
  paymentMethod: receipt.paymentMethod,
  cardType: receipt.cardType,
  cashReceived: receipt.cashReceived,
  cashChange: receipt.cashChange,
  discountAmount: receipt.discountAmount,
  discountReason: receipt.discountReason,
  pendingSync: receipt.pendingSync,
  onlinePaidAmount: receipt.onlinePaidAmount,
  grossAmount: receipt.grossAmount,
  adjustments: receipt.adjustments,
  pricingLabel: _pricingLabel(receipt.pricing),
  pricingDelta: receipt.pricing?.delta ?? 0,
  loyaltyVisits: loyalty?.visits,
  loyaltyRequired: loyalty?.required,
  fiscalNumber: fiscal?.fullNumber,
  fiscalType: fiscal == null
      ? null
      : (fiscal.docType == FiscalDocType.invoice ? 'invoice' : 'pos'),
  cufe: fiscal?.status.isAccepted ?? false ? fiscal?.cufe : null,
  fiscalQr: fiscal?.status.isAccepted ?? false ? fiscal?.qrData : null,
  fiscalPending: fiscal != null && !fiscal.status.isAccepted,
  evidenceUrl: evidenceUrl,
  feedbackUrl: receipt.pendingSync ? null : feedbackUrl,
);
