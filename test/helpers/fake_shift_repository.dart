import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/shifts/domain/entities/shift_summary.dart';
import 'package:parking_management/features/shifts/domain/repositories/shift_repository.dart';

class FakeShiftRepository implements ShiftRepository {
  FakeShiftRepository({this.currentShift, this.historyShifts = const []});

  ShiftSummary? currentShift;
  List<ShiftSummary> historyShifts;
  Failure? error;
  Future<void>? currentGate;
  Future<void>? historyGate;
  int historyCalls = 0;

  /// Holds every money write (close/movement/adjust) until completed.
  Future<void>? writeGate;

  /// Fails only the next money write, then behaves normally.
  Failure? nextWriteError;

  /// Idempotency keys received by the money writes, in call order.
  final List<String?> writeKeys = [];

  @override
  Future<ShiftSummary?> current() async {
    _throwIfNeeded();
    await currentGate;
    return currentShift;
  }

  /// Idempotency keys received by `open`, in call order.
  final List<String?> openKeys = [];

  @override
  Future<ShiftSummary> open(int openingFloat, {String? idempotencyKey}) async {
    openKeys.add(idempotencyKey);
    _throwIfNeeded();
    final failure = nextWriteError;
    if (failure != null) {
      nextWriteError = null;
      throw failure;
    }
    currentShift = sampleShift(openingFloat: openingFloat);
    return currentShift!;
  }

  /// Minor units sent by the last [close] call.
  int? lastCountedCash;

  @override
  Future<ShiftSummary> close({
    required int countedCash,
    String? notes,
    String? idempotencyKey,
  }) async {
    await _write(idempotencyKey);
    lastCountedCash = countedCash;
    final closed = sampleShift(
      openingFloat: currentShift?.openingFloat ?? 0,
      countedCash: countedCash,
      difference: countedCash - (currentShift?.expectedCash ?? 0),
      closed: true,
      notes: notes,
    );
    currentShift = null;
    return closed;
  }

  @override
  Future<ShiftSummary> addMovement({
    required String type,
    required int amount,
    required String reason,
    String? idempotencyKey,
  }) async {
    await _write(idempotencyKey);
    final shift = currentShift!;
    currentShift = sampleShift(
      openingFloat: shift.openingFloat,
      withdrawals: type == 'withdrawal' ? amount : 0,
      deposits: type == 'deposit' ? amount : 0,
    );
    return currentShift!;
  }

  @override
  Future<ShiftSummary> adjust({
    required int shiftId,
    required int countedCash,
    required String reason,
    String? idempotencyKey,
  }) async {
    await _write(idempotencyKey);
    final closed = sampleShift(
      id: shiftId,
      countedCash: countedCash,
      difference: countedCash - 15000,
      closed: true,
      notes: reason,
    );
    historyShifts = [closed];
    return closed;
  }

  DateTime? lastHistoryFrom;
  DateTime? lastHistoryTo;

  @override
  Future<List<ShiftSummary>> history({
    int limit = 20,
    DateTime? from,
    DateTime? to,
  }) async {
    historyCalls++;
    lastHistoryFrom = from;
    lastHistoryTo = to;
    _throwIfNeeded();
    await historyGate;
    return historyShifts;
  }

  Future<void> _write(String? idempotencyKey) async {
    writeKeys.add(idempotencyKey);
    _throwIfNeeded();
    await writeGate;
    final failure = nextWriteError;
    if (failure != null) {
      nextWriteError = null;
      throw failure;
    }
  }

  void _throwIfNeeded() {
    final failure = error;
    if (failure != null) {
      throw failure;
    }
  }
}

ShiftSummary sampleShift({
  int id = 1,
  int openingFloat = 10000,
  int countedCash = 0,
  int difference = 0,
  bool closed = false,
  String? notes,
  int withdrawals = 0,
  int deposits = 0,
  int onlineSales = 0,
}) => ShiftSummary(
  id: id,
  operatorId: 1,
  openedAt: DateTime.utc(2026, 10, 23, 8),
  closedAt: closed ? DateTime.utc(2026, 10, 23, 18) : null,
  openingFloat: openingFloat,
  countedCash: closed ? countedCash : null,
  expectedCash: openingFloat + 5000 + deposits - withdrawals,
  difference: closed ? difference : null,
  notes: notes,
  sessionCount: 1,
  revenue: 5000,
  cashSales: 5000,
  onlineSales: onlineSales,
  discounts: 1000,
  withdrawals: withdrawals,
  deposits: deposits,
);
