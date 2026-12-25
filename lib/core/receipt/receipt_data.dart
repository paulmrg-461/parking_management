import '../fare/fare_adjustment.dart';
import 'pass_receipt_details.dart';

export 'pass_receipt_details.dart';

/// Whether a receipt describes a vehicle entering or leaving, or the payment
/// of a monthly pass.
enum ReceiptKind { checkIn, checkOut, passPayment }

/// Display/print data for a receipt. Pure UI-agnostic model: it is built from
/// a `CheckOutReceipt` or a `ParkingSession` at the call site and consumed by
/// both the on-screen receipt card and the print adapters.
class ReceiptData {
  const ReceiptData({
    required this.kind,
    required this.plate,
    required this.entryTime,
    this.exitTime,
    this.photoCount,
    this.amountCharged,
    this.ticketNumber,
    this.paymentMethod,
    this.cardType,
    this.cashReceived,
    this.cashChange,
    this.discountAmount = 0,
    this.discountReason,
    this.onlinePaidAmount = 0,
    this.grossAmount,
    this.adjustments = const [],
    this.pricingLabel,
    this.pricingDelta = 0,
    this.loyaltyVisits,
    this.loyaltyRequired,
    this.loyaltyRewardEarned = false,
    this.fiscalNumber,
    this.fiscalType,
    this.cufe,
    this.fiscalQr,
    this.fiscalPending = false,
    this.pendingSync = false,
    this.evidenceUrl,
    this.feedbackUrl,
    this.pass,
  });

  /// [paidAt] is the wall clock of the lot, which nothing converts again.
  const ReceiptData.passPayment({
    required String plate,
    required DateTime paidAt,
    required int amount,
    required String method,
    required PassReceiptDetails pass,
  }) : this(
         kind: ReceiptKind.passPayment,
         plate: plate,
         entryTime: paidAt,
         amountCharged: amount,
         paymentMethod: method,
         pass: pass,
       );

  final ReceiptKind kind;
  final String plate;

  /// Entry of the stay, or the moment a monthly pass was paid.
  final DateTime entryTime;
  final DateTime? exitTime;
  final int? photoCount;
  final int? amountCharged;
  final String? ticketNumber;
  final String? paymentMethod;
  final String? cardType;

  /// Cash handed over and change given (cash payments only).
  final int? cashReceived;
  final int? cashChange;
  final int discountAmount;
  final String? discountReason;

  /// Part of the charge the customer already paid online (0 = none). The
  /// session's `amount_charged` already includes it.
  final int onlinePaidAmount;

  /// Fare before the automatic lines and the manual discount.
  final int? grossAmount;

  /// Merchant (and later reward) reductions applied by the server.
  final List<FareAdjustment> adjustments;

  /// Formatted dynamic-pricing label (built by the feature, never here).
  final String? pricingLabel;

  /// Signed difference of the locked rate against the base fare.
  final int pricingDelta;

  /// Loyalty progress at the moment of the receipt (null = unknown).
  final int? loyaltyVisits;
  final int? loyaltyRequired;

  /// The visit being registered earned a reward.
  final bool loyaltyRewardEarned;

  /// Fiscal document number (`full_number`), type and CUFE once issued.
  final String? fiscalNumber;
  final String? fiscalType;
  final String? cufe;
  final String? fiscalQr;

  /// The document exists but the provider has not accepted it yet.
  final bool fiscalPending;
  final bool pendingSync;

  /// Public page (plate is the key) with the session's photos and videos.
  final String? evidenceUrl;

  /// Public survey page for this visit (check-out receipts only).
  final String? feedbackUrl;

  /// Only for [ReceiptKind.passPayment].
  final PassReceiptDetails? pass;

  bool get isCheckOut => kind == ReceiptKind.checkOut;
}
