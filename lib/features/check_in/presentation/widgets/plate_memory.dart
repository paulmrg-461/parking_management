import '../../../reservations/domain/entities/reservation.dart';

String _normalize(String plate) =>
    plate.replaceAll(RegExp(r'\s'), '').toUpperCase();

/// The active hold of [plate], if any.
Reservation? holdForPlate(List<Reservation> holds, String plate) {
  final normalized = _normalize(plate);
  if (normalized.isEmpty) {
    return null;
  }
  for (final hold in holds) {
    if (hold.plate.toUpperCase() == normalized) {
      return hold;
    }
  }
  return null;
}
