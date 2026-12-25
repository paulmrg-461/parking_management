import '../entities/monthly_pass_payment.dart';

/// Finds the collection of a pass charge that an earlier attempt from this
/// device registered.
abstract class StoredPassPayments {
  /// The payment [id] stored under one of [heldKeys]; null when this device
  /// did not register it, or when there is no way to know.
  Future<MonthlyPassPayment?> find(int id, List<String> heldKeys);
}
