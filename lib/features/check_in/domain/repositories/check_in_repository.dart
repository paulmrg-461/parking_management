import 'package:cross_file/cross_file.dart';

import '../../../../core/sync/write_attempt.dart';
import '../entities/new_vehicle_info.dart';
import '../entities/parking_session.dart';

abstract class CheckInRepository {
  /// Opens a session for [plate]. [newVehicle] registers the vehicle when the
  /// plate is unknown to the backend; it is ignored for existing plates.
  ///
  /// [attempt] belongs to the caller: a retry of the same check-in must pass
  /// the same one, so an entry whose answer was lost returns its session.
  Future<ParkingSession> createCheckIn({
    required WriteAttempt attempt,
    required String plate,
    required List<XFile> photos,
    NewVehicleInfo? newVehicle,
    bool leftKeys = false,
    int? spotId,
    XFile? video,
  });

  Future<List<ParkingSession>> listOpenSessions();
}
