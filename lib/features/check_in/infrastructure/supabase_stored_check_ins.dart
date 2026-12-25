import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/network/stored_write_result.dart';
import '../../../core/sync/pending_mutation.dart';
import '../../../core/sync/queued_attempt.dart';
import '../../../core/sync/sync_outbox.dart';
import '../domain/check_in_retry.dart';
import '../domain/entities/parking_session.dart';
import '../domain/repositories/stored_check_ins.dart';
import 'models/parking_session_dto.dart';

class SupabaseStoredCheckIns implements StoredCheckIns {
  SupabaseStoredCheckIns(this._client, this._outbox);

  final SupabaseClient _client;
  final SyncOutbox _outbox;

  @override
  Future<ParkingSession?> find({
    required String plate,
    required int? lotId,
    required List<String> heldKeys,
  }) async {
    final queued = await _queuedKey(plate, lotId);
    for (final key in {...heldKeys, ?queued}) {
      final stored = await storedWriteResult(_client, key);
      if (stored != null && stored['plate'] == plate) {
        return ParkingSessionDto.fromJson(stored).toDomain();
      }
    }
    return null;
  }

  /// The server may have committed a check-in that is queued because its
  /// answer was lost.
  Future<String?> _queuedKey(String plate, int? lotId) => _outbox.queuedRefOf(
    QueuedAttemptQuery(
      entity: MutationEntity.checkIn,
      business: {'plate': plate, 'lot_id': lotId},
      maxAge: checkInRetryWindow,
    ),
  );
}
