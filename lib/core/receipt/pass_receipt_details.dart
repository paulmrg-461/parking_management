/// What a receipt says about a monthly pass payment, besides the plate, the
/// amount and the method that every receipt has.
class PassReceiptDetails {
  const PassReceiptDetails({
    required this.paymentNumber,
    this.holder,
    this.period,
    this.dueDate,
    this.registeredBy,
    this.voided = false,
  });

  final int paymentNumber;
  final String? holder;

  /// First and last day paid for; null when nobody can tell any more.
  final ({DateTime start, DateTime end})? period;

  /// Shown in place of an unknown [period].
  final DateTime? dueDate;

  /// Null for a payment that nobody took at the desk.
  final String? registeredBy;

  /// The money went back: the receipt proves nothing.
  final bool voided;
}
