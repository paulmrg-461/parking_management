import '../../../core/storage/local_copy.dart';
import '../../../core/error/failure.dart';
import '../../../core/sync/mutation_replayer.dart';
import '../../../core/sync/pending_mutation.dart';
import 'models/vehicle_dto.dart';
import 'vehicle_local_data_source.dart';
import 'vehicle_remote_data_source.dart';

/// Replays queued vehicle updates directly against the API, in the
/// lot where the change was made.
class VehicleMutationReplayer extends MutationReplayer {
  VehicleMutationReplayer(this._remote, this._local);

  final VehicleRemoteDataSource _remote;
  final VehicleLocalDataSource _local;

  @override
  MutationEntity get entity => MutationEntity.vehicle;

  @override
  Future<int?> replay(PendingMutation mutation) async {
    final id = mutation.entityId!;
    if (mutation.operation == MutationOperation.delete) {
      // Only an older build queued one: the server has no such permission.
      throw const ValidationFailure(
        ClientFailureCodes.vehicleDeleteUnsupported,
        ClientFailureCodes.vehicleDeleteUnsupported,
      );
    }
    final updated = await _remote.update(
      id,
      mutation.decodePayload(),
      baseVersion: mutation.baseVersion,
      lotId: mutation.lotId,
    );
    await keepCopy(() => _local.upsert(updated, lotId: mutation.lotId));
    return updated.version;
  }

  @override
  Future<void> adoptServer(
    PendingMutation mutation,
    Map<String, dynamic>? row,
  ) async {
    if (row == null) {
      return _local.remove(mutation.entityId!, lotId: mutation.lotId);
    }
    await _local.upsert(
      VehicleDto.fromJson(row).toDomain(),
      lotId: mutation.lotId,
    );
  }
}
