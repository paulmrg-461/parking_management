import '../entities/pass_receipt.dart';

/// Finds the receipt of a pass that was paid, now or long ago.
abstract class PassReceipts {
  /// Failure code of a server older than the app.
  static const unavailableCode = 'PassReceiptUnavailableError';

  /// The payment of [monthlyPassId]; null while it has not been paid.
  Future<PassReceipt?> find(int monthlyPassId);
}
