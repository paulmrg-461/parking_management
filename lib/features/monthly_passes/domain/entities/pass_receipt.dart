import 'package:equatable/equatable.dart';

import 'monthly_pass.dart';
import 'monthly_pass_payment.dart';

/// First and last day a payment covers.
typedef PassPeriod = ({DateTime start, DateTime end});

/// A collected monthly pass charge, as its printed receipt tells it.
class PassReceipt extends Equatable {
  const PassReceipt({
    required this.paymentId,
    required this.plate,
    required this.amount,
    required this.paymentMethod,
    required this.paidAt,
    this.dueDate,
    this.period,
    this.registeredBy,
    this.holder,
    this.voided = false,
  });

  /// A payment just taken, with what the app knows of its [pass]. The time is
  /// the one of this device: only the server knows the zone of the lot.
  PassReceipt.ofPayment(
    MonthlyPassPayment payment, {
    MonthlyPass? pass,
    this.registeredBy,
  }) : paymentId = payment.id,
       plate = payment.plate,
       amount = payment.amount,
       paymentMethod = payment.paymentMethod,
       paidAt = (payment.paidAt ?? DateTime.now()).toLocal(),
       dueDate = null,
       period = pass == null
           ? null
           : (start: pass.startDate, end: pass.endDate),
       holder = null,
       voided = false;

  final int paymentId;
  final String plate;
  final int amount;
  final String paymentMethod;

  /// Wall clock of the lot: print it as it is.
  final DateTime paidAt;
  final DateTime? dueDate;

  /// Null when the pass changed since and the paid dates are lost.
  final PassPeriod? period;

  /// Null for a payment made online.
  final String? registeredBy;
  final String? holder;

  /// The gateway gave the money back.
  final bool voided;

  PassReceipt withHolder(String? holder) => PassReceipt(
    paymentId: paymentId,
    plate: plate,
    amount: amount,
    paymentMethod: paymentMethod,
    paidAt: paidAt,
    dueDate: dueDate,
    period: period,
    registeredBy: registeredBy,
    holder: holder,
    voided: voided,
  );

  @override
  List<Object?> get props => [
    paymentId,
    plate,
    amount,
    paymentMethod,
    paidAt,
    dueDate,
    period,
    registeredBy,
    holder,
    voided,
  ];
}
