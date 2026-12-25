import '../entities/held_charge.dart';

/// Keeps the charges without a known outcome on this device, so their receipt
/// can be recovered after leaving the page or restarting the app. Only the
/// signed-in user's: nothing is kept or answered for anybody else.
abstract class HeldChargeStore {
  /// Charges of the signed-in user in [lotId], oldest first.
  Future<List<HeldCharge>> read(int lotId);

  Future<void> save(HeldCharge held);

  /// Forgets the charges sent with [clientRefs].
  Future<void> remove(Iterable<String> clientRefs);
}
