import 'package:cross_file/cross_file.dart';

import '../../../core/receipt/payment_method.dart';
import '../../invoicing/domain/entities/fiscal_customer.dart';

/// What the operator confirmed in the settlement dialog.
class CheckoutChoice {
  const CheckoutChoice({
    required this.method,
    this.discountAmount = 0,
    this.discountReason,
    this.lostTicket = false,
    this.lostTicketReason,
    this.cardType,
    this.cashReceived,
    this.fiscalCustomer,
    this.exitPhotos = const [],
  });

  final PaymentMethod method;
  final int discountAmount;
  final String? discountReason;
  final bool lostTicket;
  final String? lostTicketReason;

  /// Card type when the customer pays with card.
  final CardType? cardType;

  /// Cash handed over (null = exact/unknown); only used to show the change.
  final int? cashReceived;

  /// Optional buyer data for the electronic invoice (null = POS document).
  final FiscalCustomer? fiscalCustomer;

  /// Optional exit photos for the damage comparison.
  final List<XFile> exitPhotos;
}
