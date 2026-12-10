import '../entities/shift_summary.dart';

/// The money writes (close, movement, adjust) take an optional
/// [idempotencyKey]: the same key on a retry replays the first response
/// instead of writing twice.
abstract class ShiftRepository {
  Future<ShiftSummary?> current();

  Future<ShiftSummary> open(int openingFloat, {String? idempotencyKey});

  Future<ShiftSummary> close({
    required int countedCash,
    String? notes,
    String? idempotencyKey,
  });

  Future<ShiftSummary> addMovement({
    required String type,
    required int amount,
    required String reason,
    String? idempotencyKey,
  });

  Future<List<ShiftSummary>> history({
    int limit = 20,
    DateTime? from,
    DateTime? to,
  });

  Future<ShiftSummary> adjust({
    required int shiftId,
    required int countedCash,
    required String reason,
    String? idempotencyKey,
  });
}
