import '../entities/parking_session.dart';

/// Finds the open stay that an earlier attempt from this device registered.
abstract class StoredCheckIns {
  /// The stay of [plate] in [lotId] stored under one of [heldKeys], or under
  /// the key of its check-in waiting in the offline queue. Null when this
  /// device did not register it, or when there is no way to know.
  Future<ParkingSession?> find({
    required String plate,
    required int? lotId,
    required List<String> heldKeys,
  });
}
