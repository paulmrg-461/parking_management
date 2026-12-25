import 'package:parking_management/features/monthly_passes/domain/entities/monthly_pass_payment.dart';
import 'package:parking_management/features/monthly_passes/domain/repositories/stored_pass_payments.dart';

import 'fake_monthly_pass_repository.dart';

/// Answers that the first attempt collected [samplePayment] in cash.
class FakeStoredPassPayments implements StoredPassPayments {
  final asked = <({int id, List<String> keys})>[];
  MonthlyPassPayment? answer = samplePayment;
  Object? error;

  @override
  Future<MonthlyPassPayment?> find(int id, List<String> heldKeys) async {
    asked.add((id: id, keys: heldKeys));
    if (error case final error?) throw error;
    return answer;
  }
}
