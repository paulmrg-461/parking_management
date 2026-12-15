import '../../../core/error/failure.dart';
import '../../../core/state/resilient_cubit.dart';
import '../../check_out/domain/entities/slot_board.dart';
import '../domain/entities/reservation.dart';
import '../domain/repositories/reservation_repository.dart';

sealed class SpotHoldsState {
  const SpotHoldsState();
}

final class SpotHoldsIdle extends SpotHoldsState {
  const SpotHoldsIdle();
}

final class SpotHoldsBusy extends SpotHoldsState {
  const SpotHoldsBusy();
}

final class SpotHoldsReleased extends SpotHoldsState {
  const SpotHoldsReleased();
}

final class SpotHoldsFailed extends SpotHoldsState {
  const SpotHoldsFailed(this.failure);
  final Failure failure;
}

/// The board payload has no reservation id, so the plate + expiry identify
/// the hold in the active list (expiry to the minute, server clock).
Reservation? matchHold(List<Reservation> active, SlotHold hold) {
  final plate = hold.plate.toUpperCase();
  for (final reservation in active) {
    if (reservation.plate.toUpperCase() != plate) {
      continue;
    }
    final delta = reservation.reservedUntil.difference(hold.until);
    if (delta.inSeconds.abs() <= 60) {
      return reservation;
    }
  }
  for (final reservation in active) {
    if (reservation.plate.toUpperCase() == plate) {
      return reservation;
    }
  }
  return null;
}

/// Board-side hold actions: an admin releases the active reservation that
/// matches a hold painted on the space board. Presentation never touches the
/// repository directly.
class SpotHoldsCubit extends ResilientCubit<SpotHoldsState> {
  SpotHoldsCubit(this._repository) : super(const SpotHoldsIdle());

  final ReservationRepository _repository;

  /// Cancels the active reservation behind [hold]. Emits [SpotHoldsReleased]
  /// on success (even when the hold already expired and nothing matched) and
  /// [SpotHoldsFailed] on a request failure.
  Future<bool> release(SlotHold hold) async {
    if (state is SpotHoldsBusy) {
      return false;
    }
    emit(const SpotHoldsBusy());
    try {
      final active = await _repository.listActive();
      final match = matchHold(active, hold);
      if (match != null) {
        await _repository.cancel(match.id);
      }
      emit(const SpotHoldsReleased());
      return true;
    } on Failure catch (failure) {
      emit(SpotHoldsFailed(failure));
      return false;
    }
  }
}
