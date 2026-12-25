import 'dart:typed_data';

import '../entities/parking_settings.dart';
import '../entities/region_status.dart';

/// Offline-first access to the singleton parking-settings record and logo.
abstract class ParkingSettingsRepository {
  /// Remote → cache → defaults (usable when fully offline).
  Future<ParkingSettings> load();

  /// Hive only: startup seed with no network round-trip.
  Future<ParkingSettings?> loadCached();

  /// Optimistic local save + outbox queue when the backend is unreachable.
  ///
  /// [base] is the record the operator was editing: only what differs from it
  /// is written, on top of its version. Without it the cached record is used,
  /// which may already hold the newer change of someone else.
  Future<ParkingSettings> save(
    ParkingSettings settings, {
    ParkingSettings? base,
  });

  /// Logo bytes for [version]; fetches and caches them when missing.
  /// `null` when there is no logo or it cannot be fetched offline.
  Future<Uint8List?> loadLogo(int version);

  /// Online only by design: bytes are never queued. Throws `NetworkFailure`
  /// offline with the cached logo untouched.
  Future<ParkingSettings> uploadLogo(Uint8List bytes);

  /// Uploads the wide cover for the public page and stores its path.
  Future<ParkingSettings> uploadCover(Uint8List bytes);

  /// Server-side default contract template (admin; online only).
  Future<String> resetLegalPolicy();

  /// Currency lock and invoicing state of the active lot (admin; online
  /// only, throws a `Failure` otherwise).
  Future<RegionStatus> regionStatus();
}
