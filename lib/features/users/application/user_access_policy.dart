import '../../auth/domain/entities/user.dart';
import '../../lots/domain/entities/parking_lot.dart';

/// Lots [caller] may create or move users into: every lot for a platform
/// admin, only the lots it administers for a lot admin. UI only — the
/// admin-users Edge Function enforces the same rule.
List<ParkingLot> assignableLots(List<ParkingLot> lots, User? caller) {
  if (caller == null) {
    return const [];
  }
  if (caller.isPlatformAdmin) {
    return lots;
  }
  return [
    for (final lot in lots)
      if (lot.isLotAdmin) lot,
  ];
}

/// Deleting an account is installation-wide: platform admins only.
bool canDeleteUsers(User? caller) => caller?.isPlatformAdmin ?? false;
