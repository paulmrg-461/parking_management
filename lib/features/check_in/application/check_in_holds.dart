import '../../reservations/domain/entities/reservation.dart';
import '../../reservations/domain/repositories/reservation_repository.dart';

/// Check-in side of the active holds: list them by code and cancel one when
/// the customer does not arrive.
class CheckInHolds {
  CheckInHolds(this._repository);

  final ReservationRepository _repository;

  Future<List<Reservation>> active() => _repository.listActive();

  Future<void> cancel(int id) => _repository.cancel(id);
}
