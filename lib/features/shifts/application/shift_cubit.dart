import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/state/resilient_cubit.dart';
import '../../../core/state/submission.dart';
import '../../../core/sync/client_ref.dart';
import '../domain/entities/shift_summary.dart';
import '../domain/repositories/shift_repository.dart';

enum ShiftStatus { initial, loading, loaded, failure }

/// What the last successful submit did, so the page can confirm it.
enum ShiftAction { opened, closed, movement, adjusted }

class ShiftState extends Equatable {
  const ShiftState({
    this.status = ShiftStatus.initial,
    this.current,
    this.history = const [],
    this.lastClosed,
    this.submission = const SubmissionIdle(),
    this.lastAction,
    this.error,
    this.historyFrom,
    this.historyTo,
  });

  final ShiftStatus status;
  final ShiftSummary? current;
  final List<ShiftSummary> history;
  final ShiftSummary? lastClosed;
  final Submission submission;
  final ShiftAction? lastAction;
  final Failure? error;

  /// Active admin-history filter (`null` = everything).
  final DateTime? historyFrom;
  final DateTime? historyTo;

  ShiftState copyWith({
    ShiftStatus? status,
    ShiftSummary? current,
    bool clearCurrent = false,
    List<ShiftSummary>? history,
    ShiftSummary? lastClosed,
    Submission? submission,
    ShiftAction? lastAction,
    Failure? error,
    DateTime? historyFrom,
    DateTime? historyTo,
    bool clearHistoryRange = false,
  }) => ShiftState(
    status: status ?? this.status,
    current: clearCurrent ? null : (current ?? this.current),
    history: history ?? this.history,
    lastClosed: lastClosed ?? this.lastClosed,
    submission: submission ?? this.submission,
    lastAction: lastAction ?? this.lastAction,
    error: error,
    historyFrom: clearHistoryRange ? null : (historyFrom ?? this.historyFrom),
    historyTo: clearHistoryRange ? null : (historyTo ?? this.historyTo),
  );

  @override
  List<Object?> get props => [
    status,
    current,
    history,
    lastClosed,
    submission,
    lastAction,
    error,
    historyFrom,
    historyTo,
  ];
}

class ShiftCubit extends ResilientCubit<ShiftState> {
  ShiftCubit(this._repository) : super(const ShiftState());

  final ShiftRepository _repository;

  /// Latest load: older answers are dropped.
  int _loadToken = 0;

  /// Bumped by every committed write: a current shift read before is outdated.
  int _writes = 0;

  /// History range asked last; it reaches the state with its answer.
  ({DateTime? from, DateTime? to}) _range = (from: null, to: null);

  Future<void> load({
    bool admin = false,
    DateTime? historyFrom,
    DateTime? historyTo,
    bool clearHistoryRange = false,
  }) async {
    _range = clearHistoryRange
        ? (from: null, to: null)
        : (from: historyFrom ?? _range.from, to: historyTo ?? _range.to);
    emit(state.copyWith(status: ShiftStatus.loading, error: null));
    await _read(
      admin: admin,
      onFailure: (failure) =>
          emit(state.copyWith(status: ShiftStatus.failure, error: failure)),
    );
  }

  /// Re-reads a shift that is already on screen: money can reach it from other
  /// pages (a pass payment) or devices. A failed read keeps what is shown.
  Future<void> refresh({bool admin = false}) =>
      state.status == ShiftStatus.loaded
      ? _read(admin: admin, onFailure: (_) {})
      : load(admin: admin);

  Future<void> _read({
    required bool admin,
    required void Function(Failure failure) onFailure,
  }) async {
    final token = ++_loadToken;
    final writes = _writes;
    final range = _range;
    try {
      final results = await Future.wait<Object?>([
        _repository.current(),
        admin
            ? _repository.history(from: range.from, to: range.to)
            : Future.value(const <ShiftSummary>[]),
      ]);
      if (token != _loadToken) {
        return;
      }
      final shown = writes == _writes
          ? results[0] as ShiftSummary?
          : state.current;
      emit(
        state
            .copyWith(clearHistoryRange: true)
            .copyWith(
              status: ShiftStatus.loaded,
              current: shown,
              clearCurrent: shown == null,
              history: results[1] as List<ShiftSummary>,
              historyFrom: range.from,
              historyTo: range.to,
            ),
      );
    } on Failure catch (failure) {
      if (token == _loadToken) {
        onFailure(failure);
      }
    }
  }

  Future<void> open(int openingFloat) => _submit(
    (key) => _repository.open(openingFloat, idempotencyKey: key),
    action: ShiftAction.opened,
    attempt: 'open|$openingFloat',
  );

  Future<void> closeShift({required int countedCash, String? notes}) async {
    await _submit(
      (key) => _repository.close(
        countedCash: countedCash,
        notes: notes,
        idempotencyKey: key,
      ),
      action: ShiftAction.closed,
      attempt: 'close|$countedCash|$notes',
      onSuccess: (shift) => emit(
        state.copyWith(current: null, clearCurrent: true, lastClosed: shift),
      ),
    );
  }

  Future<void> adjust({
    required int shiftId,
    required int countedCash,
    required String reason,
  }) async {
    final committed = await _submit(
      (key) => _repository.adjust(
        shiftId: shiftId,
        countedCash: countedCash,
        reason: reason,
        idempotencyKey: key,
      ),
      action: ShiftAction.adjusted,
      attempt: 'adjust|$shiftId|$countedCash|$reason',
    );
    if (committed) {
      // Best effort: the adjusted shift is already on the list.
      await _read(
        admin: true,
        onFailure: (_) => emit(state.copyWith(status: ShiftStatus.loaded)),
      );
    }
  }

  Future<void> addMovement({
    required String type,
    required int amount,
    required String reason,
  }) => _submit(
    (key) => _repository.addMovement(
      type: type,
      amount: amount,
      reason: reason,
      idempotencyKey: key,
    ),
    action: ShiftAction.movement,
    attempt: 'movement|$type|$amount|$reason',
  );

  /// The pending money write: its key is reused while the same operation is
  /// retried (error, timeout), replaced when the operation changes and
  /// dropped after a success, so a lost response never writes twice.
  ({String attempt, String key})? _pending;

  String? _keyFor(String? attempt) {
    if (attempt == null) {
      return null;
    }
    final pending = _pending;
    if (pending != null && pending.attempt == attempt) {
      return pending.key;
    }
    final key = newClientRef();
    _pending = (attempt: attempt, key: key);
    return key;
  }

  /// Answers whether the write was committed.
  Future<bool> _submit(
    Future<ShiftSummary> Function(String? idempotencyKey) perform, {
    required ShiftAction action,
    String? attempt,
    void Function(ShiftSummary)? onSuccess,
  }) async {
    if (state.submission.isInProgress) {
      return false; // A double tap must not start a second write.
    }
    final key = _keyFor(attempt);
    emit(state.copyWith(submission: const SubmissionInProgress(), error: null));
    try {
      final shift = await perform(key);
      if (attempt != null) _pending = null;
      _writes++;
      _emitSuccess(shift, action);
      onSuccess?.call(shift);
      return true;
    } on Failure catch (failure) {
      emit(
        state.copyWith(
          submission: SubmissionFailed.of(failure),
          error: failure,
        ),
      );
      if (failure is WithdrawalExceedsCashFailure) {
        await _refreshCurrent();
      }
      return false;
    }
  }

  /// The expected cash on screen was old. Best effort: the refusal, with the
  /// right amount, is already reported. The history stays as it is.
  Future<void> _refreshCurrent() async {
    final writes = _writes;
    try {
      final shift = await _repository.current();
      if (writes == _writes) {
        emit(
          state.copyWith(
            current: shift,
            clearCurrent: shift == null,
            error: state.error,
          ),
        );
      }
    } on Failure {
      return;
    }
  }

  void _emitSuccess(ShiftSummary shift, ShiftAction action) {
    final succeeded = state.copyWith(
      submission: SubmissionSucceeded(shift),
      lastAction: action,
    );
    if (action == ShiftAction.adjusted) {
      // It corrects a shift of the history, not the one that is open now.
      emit(
        succeeded.copyWith(
          history: [
            for (final item in state.history)
              item.id == shift.id ? shift : item,
          ],
        ),
      );
      return;
    }
    emit(
      succeeded.copyWith(
        current: shift.isOpen ? shift : null,
        clearCurrent: !shift.isOpen,
      ),
    );
  }
}
