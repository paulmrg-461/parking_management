import 'dart:convert';

import 'package:cross_file/cross_file.dart';

import '../../../core/error/failure.dart';
import '../../../core/sync/pending_mutation.dart';
import '../../../core/sync/pending_photo_storage.dart';
import '../../../core/sync/queued_attempt.dart';
import '../../../core/sync/sync_outbox.dart';
import '../../../core/sync/write_attempt.dart';
import '../domain/entities/new_vehicle_info.dart';
import '../domain/entities/parking_session.dart';
import '../domain/check_in_retry.dart';
import '../domain/repositories/check_in_repository.dart';
import 'check_in_remote_data_source.dart';

/// Check-in tries remote first, same as before. On `NetworkFailure` it now
/// persists the evidence photos to app-storage, queues a `checkIn`/`create`
/// mutation, and returns an optimistic session instead of rethrowing (see
/// `design.md` for why the synthetic id needs no reconciliation).
class CheckInRepositoryImpl implements CheckInRepository {
  CheckInRepositoryImpl(this._remote, this._outbox, this._photos);

  final CheckInRemoteDataSource _remote;
  final SyncOutbox _outbox;
  final PendingPhotoStorage _photos;

  @override
  Future<ParkingSession> createCheckIn({
    required WriteAttempt attempt,
    required String plate,
    required List<XFile> photos,
    NewVehicleInfo? newVehicle,
    bool leftKeys = false,
    int? spotId,
    XFile? video,
  }) async {
    final entryTime = DateTime.now().toUtc();
    final business = <String, Object?>{
      'plate': plate,
      'left_keys': leftKeys,
      'spot_id': ?spotId,
      'lot_id': ?attempt.lotId,
      ..._newVehiclePayload(newVehicle),
    };
    final hasEvidence = photos.isNotEmpty || video != null;
    final queuedRef = hasEvidence ? null : await _queuedRef(business);
    // The key exists BEFORE the first attempt: if the server commits but the
    // response is lost, the queued replay sends the same key and gets the
    // original session back instead of a 409 that dead-letters the entry.
    final clientRef = queuedRef ?? attempt.clientRef;
    try {
      return await _remote.createCheckIn(
        plate: plate,
        photos: photos,
        newVehicle: newVehicle,
        leftKeys: leftKeys,
        spotId: spotId,
        video: video,
        idempotencyKey: clientRef,
        lotId: attempt.lotId,
      );
    } on NetworkFailure {
      if (queuedRef == null) {
        await _enqueue(
          business,
          photos: photos,
          video: video,
          clientRef: clientRef,
          entryTime: entryTime,
        );
      }
    }
    return ParkingSession(
      id: -DateTime.now().microsecondsSinceEpoch,
      plate: plate,
      status: ParkingSessionStatus.pendingSync,
      entryTime: entryTime.toLocal(),
      photoCount: photos.length,
      leftKeys: leftKeys,
    );
  }

  @override
  Future<List<ParkingSession>> listOpenSessions() => _remote.listOpenSessions();

  /// Key of the same check-in when it is already queued. Not asked for one
  /// with new evidence: under the old key those photos would be dropped.
  Future<String?> _queuedRef(Map<String, Object?> business) =>
      _outbox.queuedRefOf(
        QueuedAttemptQuery(
          entity: MutationEntity.checkIn,
          business: {
            for (final field in _comparedFields) field: business[field],
          },
          maxAge: checkInRetryWindow,
        ),
      );

  static const _comparedFields = [
    'plate',
    'left_keys',
    'spot_id',
    'lot_id',
    'category_id',
    'color',
    'brand',
  ];

  Future<void> _enqueue(
    Map<String, Object?> business, {
    required List<XFile> photos,
    required XFile? video,
    required String clientRef,
    required DateTime entryTime,
  }) async {
    final persistedPaths = await _photos.persist(
      clientRef: clientRef,
      photos: photos,
    );
    await _outbox.enqueue(
      PendingMutation(
        entityType: MutationEntity.checkIn,
        operation: MutationOperation.create,
        entityId: null,
        payloadJson: jsonEncode({
          ...business,
          'photo_paths': persistedPaths,
          'client_entry_time': entryTime.toIso8601String(),
          'client_ref': clientRef,
          'video_ref': video == null
              ? null
              : await _photos.persistVideo(clientRef: clientRef, video: video),
        }),
        enqueuedAt: DateTime.now(),
      ),
    );
  }

  /// Keys mirror the multipart field names so `SyncService` can replay them.
  Map<String, Object?> _newVehiclePayload(NewVehicleInfo? info) {
    if (info == null) {
      return const {};
    }
    return {
      'category_id': info.categoryId,
      'color': info.color,
      'brand': info.brand,
    };
  }
}
