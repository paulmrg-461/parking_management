import '../domain/entities/shift_summary.dart';
import '../domain/repositories/shift_repository.dart';
import 'shift_remote_data_source.dart';

class ShiftRepositoryImpl implements ShiftRepository {
  ShiftRepositoryImpl(this._remote);

  final ShiftRemoteDataSource _remote;

  @override
  Future<ShiftSummary?> current() => _remote.current();

  @override
  Future<ShiftSummary> open(int openingFloat, {String? idempotencyKey}) =>
      _remote.open(openingFloat, idempotencyKey: idempotencyKey);

  @override
  Future<ShiftSummary> close({
    required int countedCash,
    String? notes,
    String? idempotencyKey,
  }) => _remote.close(
    countedCash: countedCash,
    notes: notes,
    idempotencyKey: idempotencyKey,
  );

  @override
  Future<ShiftSummary> addMovement({
    required String type,
    required int amount,
    required String reason,
    String? idempotencyKey,
  }) => _remote.addMovement(
    type: type,
    amount: amount,
    reason: reason,
    idempotencyKey: idempotencyKey,
  );

  @override
  Future<List<ShiftSummary>> history({
    int limit = 20,
    DateTime? from,
    DateTime? to,
  }) => _remote.history(limit: limit, from: from, to: to);

  @override
  Future<ShiftSummary> adjust({
    required int shiftId,
    required int countedCash,
    required String reason,
    String? idempotencyKey,
  }) => _remote.adjust(
    shiftId: shiftId,
    countedCash: countedCash,
    reason: reason,
    idempotencyKey: idempotencyKey,
  );
}
