import 'dart:convert';

import '../../../core/error/failure.dart';
import '../../../core/lot/lot_session.dart';
import '../../../core/storage/local_copy.dart';
import '../../../core/sync/pending_mutation.dart';
import '../../../core/sync/sync_outbox.dart';
import '../domain/commands/create_tariff_command.dart';
import '../domain/commands/update_tariff_command.dart';
import '../domain/entities/tariff.dart';
import '../domain/repositories/tariff_repository.dart';
import 'tariff_local_data_source.dart';
import 'tariff_remote_data_source.dart';

class TariffRepositoryImpl implements TariffRepository {
  TariffRepositoryImpl(this._remote, this._local, this._outbox, this._lots);

  final TariffRemoteDataSource _remote;
  final TariffLocalDataSource _local;
  final SyncOutbox _outbox;
  final LotSession _lots;

  @override
  Future<List<Tariff>> list() async {
    final lotId = _lots.activeLotId;
    try {
      final tariffs = await _remote.list();
      // The cache writes to the active lot, which may have changed meanwhile.
      if (_lots.activeLotId == lotId) {
        await keepCopy(() => _local.cacheAll(tariffs));
      }
      return tariffs;
    } on NetworkFailure {
      return await readCopy(_local.readAll) ?? (throw const NetworkFailure());
    }
  }

  @override
  Future<Tariff> create(CreateTariffCommand command) async {
    return _remote.create(_toCreatePayload(command));
  }

  @override
  Future<Tariff> update(UpdateTariffCommand command) async {
    final payload = _toUpdatePayload(command);
    final lotId = _lots.activeLotId;
    final cached = await _cachedById(command.id);
    await _guardPendingConflict(command.id);
    final base = command.baseVersion ?? cached?.version;
    try {
      final updated = await _remote.update(
        command.id,
        payload,
        baseVersion: (base ?? 0) > 0 ? base : null,
        lotId: lotId,
      );
      await keepCopy(() => _local.upsert(updated, lotId: lotId));
      return updated;
    } on VersionConflictFailure catch (failure) {
      await _parkConflict(command.id, payload, cached, failure, lotId);
      rethrow;
    } on NetworkFailure {
      final optimistic = await _applyUpdate(command, lotId);
      if (optimistic == null) {
        rethrow;
      }
      await _outbox.enqueue(
        PendingMutation(
          entityType: MutationEntity.tariff,
          operation: MutationOperation.update,
          entityId: command.id,
          payloadJson: jsonEncode(payload),
          enqueuedAt: DateTime.now(),
          lotId: lotId,
          baseVersion: (base ?? 0) > 0 ? base : null,
          baseSnapshotJson: cached == null ? null : jsonEncode(_toRow(cached)),
        ),
      );
      return optimistic;
    }
  }

  @override
  Future<void> delete(int id) async {
    final lotId = _lots.activeLotId;
    final cached = await _cachedById(id);
    await _guardPendingConflict(id);
    final base = cached?.version;
    try {
      await _remote.delete(
        id,
        baseVersion: (base ?? 0) > 0 ? base : null,
        lotId: lotId,
      );
      await keepCopy(() => _local.remove(id, lotId: lotId));
    } on VersionConflictFailure catch (failure) {
      await _parkConflict(id, null, cached, failure, lotId);
      rethrow;
    } on NetworkFailure {
      await keepCopy(() => _local.remove(id, lotId: lotId));
      await _outbox.enqueue(
        PendingMutation(
          entityType: MutationEntity.tariff,
          operation: MutationOperation.delete,
          entityId: id,
          payloadJson: null,
          enqueuedAt: DateTime.now(),
          lotId: lotId,
          baseVersion: (base ?? 0) > 0 ? base : null,
          baseSnapshotJson: cached == null ? null : jsonEncode(_toRow(cached)),
        ),
      );
    }
  }

  Future<void> _guardPendingConflict(int id) async {
    final conflicts = await _outbox.listConflicts();
    if (conflicts.any(
      (entry) =>
          entry.value.entityType == MutationEntity.tariff &&
          entry.value.entityId == id,
    )) {
      throw const ValidationFailure(
        'Conflict pending',
        ClientFailureCodes.conflictPending,
      );
    }
  }

  Future<void> _parkConflict(
    int id,
    Map<String, dynamic>? payload,
    Tariff? cached,
    VersionConflictFailure failure,
    int? lotId,
  ) async {
    final entry = PendingMutation(
      entityType: MutationEntity.tariff,
      operation: payload == null
          ? MutationOperation.delete
          : MutationOperation.update,
      entityId: id,
      payloadJson: payload == null ? null : jsonEncode(payload),
      enqueuedAt: DateTime.now(),
      lotId: lotId,
      baseVersion: cached?.version,
      baseSnapshotJson: cached == null ? null : jsonEncode(_toRow(cached)),
    );
    await _outbox.enqueue(
      entry.asConflict(
        kind: failure.serverRow == null ? 'deleted' : 'edited',
        serverRow: failure.serverRow,
      ),
    );
  }

  Map<String, dynamic> _toRow(Tariff tariff) => {
    'id': tariff.id,
    'category_id': tariff.categoryId,
    'type': tariff.type.name,
    'amount': tariff.amount,
    'start_time': tariff.startTime,
    'end_time': tariff.endTime,
    'active': tariff.active,
    'version': tariff.version,
  };

  /// Merges [command]'s patch fields onto the cached tariff client-side
  /// (mirroring the backend's patch-merge shape) so the caller can show an
  /// optimistic result while offline. Returns `null` when the tariff is not
  /// cached: category/type/amount are required and must never be invented.
  Future<Tariff?> _applyUpdate(UpdateTariffCommand command, int? lotId) async {
    final existing = await _cachedById(command.id);
    if (existing == null) {
      return null;
    }
    final merged = Tariff(
      id: command.id,
      categoryId: existing.categoryId,
      type: command.type ?? existing.type,
      amount: command.amount ?? existing.amount,
      startTime: command.startTime ?? existing.startTime,
      endTime: command.endTime ?? existing.endTime,
      active: command.active ?? existing.active,
      version: existing.version,
    );
    await keepCopy(() => _local.upsert(merged, lotId: lotId));
    return merged;
  }

  Future<Tariff?> _cachedById(int id) async {
    for (final tariff in await readCopy(_local.readAll) ?? const []) {
      if (tariff.id == id) {
        return tariff;
      }
    }
    return null;
  }

  Map<String, dynamic> _toCreatePayload(CreateTariffCommand command) => {
    'category_id': command.categoryId,
    'type': command.type.name,
    'amount': command.amount,
    'start_time': command.startTime,
    'end_time': command.endTime,
  };

  Map<String, dynamic> _toUpdatePayload(UpdateTariffCommand command) => {
    if (command.type != null) 'type': command.type!.name,
    if (command.amount != null) 'amount': command.amount,
    if (command.startTime != null) 'start_time': command.startTime,
    if (command.endTime != null) 'end_time': command.endTime,
    if (command.active != null) 'active': command.active,
  };
}
