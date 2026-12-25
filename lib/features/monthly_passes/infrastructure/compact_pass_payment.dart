import '../domain/entities/monthly_pass_payment.dart';

/// `register_pass_payment` answers a compact row; `pending_pass_payments` has
/// the full pass/vehicle context, so the missing dates are a synthetic today.
MonthlyPassPayment compactPassPayment(Map<String, dynamic> row) {
  final now = DateTime.now();
  return MonthlyPassPayment(
    id: (row['id'] as num).toInt(),
    monthlyPassId: (row['monthly_pass_id'] as num).toInt(),
    vehicleId: 0,
    plate: row['plate'] as String? ?? '',
    startDate: now,
    endDate: now,
    amount: (row['amount'] as num).toInt(),
    paymentMethod: row['payment_method'] as String,
    status: row['status'] as String,
    dueDate: now,
    paidAt: DateTime.tryParse('${row['paid_at']}'),
  );
}
