import 'package:equatable/equatable.dart';

/// A paid monthly-pass charge that can be invoiced and has no document.
class UninvoicedPassPayment extends Equatable {
  const UninvoicedPassPayment({
    required this.paymentId,
    required this.plate,
    required this.amount,
    required this.paidAt,
    this.invoiceRequested = false,
  });

  final int paymentId;
  final String plate;
  final int amount;
  final DateTime paidAt;

  /// A customer is already waiting on the server for its invoice.
  final bool invoiceRequested;

  factory UninvoicedPassPayment.fromJson(Map<String, dynamic> json) =>
      UninvoicedPassPayment(
        paymentId: (json['payment_id'] as num).toInt(),
        plate: json['plate'] as String,
        amount: (json['amount'] as num).toInt(),
        paidAt: DateTime.parse(json['paid_at'] as String),
        invoiceRequested: json['invoice_requested'] as bool? ?? false,
      );

  @override
  List<Object?> get props => [
    paymentId,
    plate,
    amount,
    paidAt,
    invoiceRequested,
  ];
}
