import '../domain/entities/public_booking.dart';
import '../domain/repositories/public_booking_repository.dart';
import 'public_booking_remote_data_source.dart';

class PublicBookingRepositoryImpl implements PublicBookingRepository {
  PublicBookingRepositoryImpl(this._remote);

  final PublicBookingRemoteDataSource _remote;

  @override
  Future<PublicBookingAvailability?> availability(int lotId) =>
      _remote.availability(lotId);

  @override
  Future<BookingEstimate?> estimate({
    required int lotId,
    required int categoryId,
    required int minutes,
  }) =>
      _remote.estimate(lotId: lotId, categoryId: categoryId, minutes: minutes);

  @override
  Future<PublicReservation?> lookup({
    required int lotId,
    required int reservationId,
    required String phone,
  }) =>
      _remote.lookup(lotId: lotId, reservationId: reservationId, phone: phone);

  @override
  Future<void> cancel({
    required int lotId,
    required int reservationId,
    required String plate,
    required String phone,
  }) => _remote.cancel(
    lotId: lotId,
    reservationId: reservationId,
    plate: plate,
    phone: phone,
  );

  @override
  Future<PublicReservation> reserve({
    required int lotId,
    required String plate,
    required int categoryId,
    required DateTime until,
    required String phone,
    required String name,
    String? captchaToken,
  }) => _remote.reserve(
    lotId: lotId,
    plate: plate,
    categoryId: categoryId,
    until: until,
    phone: phone,
    name: name,
    captchaToken: captchaToken,
  );
}
