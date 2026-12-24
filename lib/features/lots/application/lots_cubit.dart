import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/lot/lot_context.dart';
import '../../../core/state/resilient_cubit.dart';
import '../../../core/state/single_flight.dart';
import '../../../core/state/submission.dart';
import '../domain/entities/lot_member.dart';
import '../domain/entities/parking_lot.dart';
import '../domain/repositories/lots_repository.dart';

sealed class LotsState extends Equatable {
  const LotsState();

  @override
  List<Object?> get props => const [];
}

final class LotsInitial extends LotsState {
  const LotsInitial();
}

final class LotsLoading extends LotsState {
  const LotsLoading();
}

final class LotsLoaded extends LotsState {
  const LotsLoaded(
    this.lots, {
    this.activeId,
    this.submission = const SubmissionIdle(),
  });

  final List<ParkingLot> lots;
  final int? activeId;
  final Submission submission;

  bool get canSwitch => lots.length > 1;

  ParkingLot? get active {
    for (final lot in lots) {
      if (lot.id == activeId) {
        return lot;
      }
    }
    return lots.isEmpty ? null : lots.first;
  }

  LotsLoaded copyWith({
    List<ParkingLot>? lots,
    int? activeId,
    Submission? submission,
  }) => LotsLoaded(
    lots ?? this.lots,
    activeId: activeId ?? this.activeId,
    submission: submission ?? this.submission,
  );

  @override
  List<Object?> get props => [lots, activeId, submission];
}

final class LotsFailure extends LotsState {
  const LotsFailure(this.message);

  final String message;

  @override
  List<Object?> get props => [message];
}

/// App-scoped: resolves the lots of the signed-in user, keeps the active lot
/// (persisted) and creates lots for platform admins.
class LotsCubit extends ResilientCubit<LotsState> with SingleFlight<LotsState> {
  LotsCubit(this._repository, this._context, {this._onSwitched})
    : super(const LotsInitial());

  final LotsRepository _repository;
  final LotContext _context;

  /// Runs once the operator works in another lot.
  final void Function()? _onSwitched;

  /// Bumped by every committed write: a list asked for before is outdated.
  int _writes = 0;

  Future<void> load() async {
    final restored = _context.restore();
    final writes = _writes;
    if (state is! LotsLoaded) {
      emit(const LotsLoading());
    }
    try {
      final lots = await _repository.myLots();
      if (writes != _writes) {
        return await load();
      }
      // The user may have switched lots while the list was loading.
      final activeId = _resolveActive(lots, _context.activeLotId ?? restored);
      await _context.select(activeId);
      emit(LotsLoaded(lots, activeId: activeId));
    } on Failure catch (failure) {
      emit(LotsFailure(failure.message));
    }
  }

  int? _resolveActive(List<ParkingLot> lots, int? restored) {
    if (lots.isEmpty) {
      return null;
    }
    final match = lots.where((lot) => lot.id == restored);
    return match.isNotEmpty ? restored : lots.first.id;
  }

  Future<void> select(int lotId) async {
    final current = state;
    if (current is! LotsLoaded) {
      return;
    }
    final previous = _context.activeLotId;
    await _context.select(lotId);
    if (previous != lotId) {
      _onSwitched?.call();
    }
    // Storing the choice takes a while: what is on screen must match the lot
    // the requests are sent for, even after another switch or a write.
    emit(latestOr(current).copyWith(activeId: _context.activeLotId ?? lotId));
  }

  Future<void> create({
    required String code,
    required String name,
    String address = '',
  }) async {
    await _submit(() async {
      final lot = await _repository.create(
        code: code,
        name: name,
        address: address,
      );
      return (List<ParkingLot> lots) => [...lots, lot];
    });
  }

  Future<List<LotMember>> members(int lotId) => _repository.members(lotId);

  Future<bool> setMember(int userId, int lotId, String role) async {
    try {
      await _repository.setMember(userId: userId, lotId: lotId, role: role);
      return true;
    } on Failure catch (failure) {
      final current = state;
      if (current is LotsLoaded) {
        emit(current.copyWith(submission: SubmissionFailed.of(failure)));
      }
      return false;
    }
  }

  Future<void> setActiveFlag(ParkingLot lot, bool active) => _submit(() async {
    final updated = await _repository.update(id: lot.id, active: active);
    return (List<ParkingLot> lots) => [
      for (final item in lots) item.id == updated.id ? updated : item,
    ];
  });

  /// Runs one write at a time; it answers how to reflect itself on the lots
  /// that are on screen by then.
  Future<void> _submit(
    Future<List<ParkingLot> Function(List<ParkingLot> lots)> Function() write,
  ) async {
    final current = state;
    if (current is! LotsLoaded) {
      return;
    }
    await singleFlight(() async {
      emit(current.copyWith(submission: const SubmissionInProgress()));
      try {
        final apply = await write();
        _writes++;
        final latest = latestOr(current);
        emit(
          latest.copyWith(
            lots: apply(latest.lots),
            submission: const SubmissionSucceeded<ParkingLot?>(null),
          ),
        );
      } on Failure catch (failure) {
        emit(
          latestOr(current).copyWith(submission: SubmissionFailed.of(failure)),
        );
      }
    });
  }
}
