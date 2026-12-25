import '../../../core/storage/local_copy.dart';
import '../../../core/sync/mutation_replayer.dart';
import '../../../core/sync/pending_mutation.dart';
import 'category_local_data_source.dart';
import 'category_remote_data_source.dart';
import 'models/category_dto.dart';

/// Replays queued category `update`/`delete` directly against the API, in the
/// lot where the change was made.
class CategoryMutationReplayer extends MutationReplayer {
  CategoryMutationReplayer(this._remote, this._local);

  final CategoryRemoteDataSource _remote;
  final CategoryLocalDataSource _local;

  @override
  MutationEntity get entity => MutationEntity.category;

  @override
  Future<int?> replay(PendingMutation mutation) async {
    final id = mutation.entityId!;
    if (mutation.operation == MutationOperation.delete) {
      await _remote.delete(
        id,
        baseVersion: mutation.baseVersion,
        lotId: mutation.lotId,
      );
      return null;
    }
    // The repository queues the whole row (name + capacity) so replaying a
    // rename never drops a queued capacity change, and vice versa.
    final updated = await _remote.patch(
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
      CategoryDto.fromJson(row).toDomain(),
      lotId: mutation.lotId,
    );
  }
}
