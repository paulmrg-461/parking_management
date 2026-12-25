import 'package:parking_management/features/check_out/domain/entities/held_charge.dart';
import 'package:parking_management/features/check_out/domain/repositories/held_charge_store.dart';

/// The box of one user on one device: pages come and go, it stays.
class FakeHeldChargeStore implements HeldChargeStore {
  final entries = <String, HeldCharge>{};

  /// Every call fails with it.
  Object? error;

  /// Every call waits for it.
  Future<void>? gate;

  Future<void> _access() async {
    await gate;
    if (error case final error?) {
      throw error;
    }
  }

  @override
  Future<List<HeldCharge>> read(int lotId) async {
    await _access();
    return [
      for (final held in entries.values)
        if (held.charge.attempt.lotId == lotId) held,
    ];
  }

  @override
  Future<void> save(HeldCharge held) async {
    await _access();
    entries[held.charge.attempt.clientRef] = held;
  }

  @override
  Future<void> remove(Iterable<String> clientRefs) async {
    await _access();
    entries.removeWhere((key, _) => clientRefs.contains(key));
  }
}
