import 'package:parking_management/features/monthly_passes/domain/entities/pass_receipt.dart';
import 'package:parking_management/features/monthly_passes/domain/repositories/pass_receipts.dart';

/// The receipt of `samplePayment`, as the server tells it.
final samplePassReceipt = PassReceipt(
  paymentId: 7,
  plate: 'ABC123',
  amount: 100000,
  paymentMethod: 'cash',
  paidAt: DateTime.utc(2026, 1, 2, 22, 30),
  dueDate: DateTime(2026, 1, 1),
  period: (start: DateTime(2026, 1, 1), end: DateTime(2026, 1, 31)),
  registeredBy: 'Luis Admin',
);

class FakePassReceipts implements PassReceipts {
  final asked = <int>[];
  PassReceipt? answer = samplePassReceipt;
  Object? error;

  @override
  Future<PassReceipt?> find(int monthlyPassId) async {
    asked.add(monthlyPassId);
    if (error case final error?) throw error;
    return answer;
  }
}
