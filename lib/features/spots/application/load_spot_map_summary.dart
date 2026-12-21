import '../../check_out/domain/entities/slot_board.dart';
import '../domain/entities/parking_spot.dart';
import '../domain/repositories/spot_repository.dart';

/// Bay counts of the drawn map for the settings form: out-of-service is per
/// bay once a map exists, so the form hides its global counters.
class SpotMapSummary {
  const SpotMapSummary({
    required this.carBays,
    required this.carOutOfService,
    required this.motoBays,
    required this.motoOutOfService,
  });

  static const empty = SpotMapSummary(
    carBays: 0,
    carOutOfService: 0,
    motoBays: 0,
    motoOutOfService: 0,
  );

  final int carBays;
  final int carOutOfService;
  final int motoBays;
  final int motoOutOfService;
}

class LoadSpotMapSummary {
  LoadSpotMapSummary(this._repository);

  final SpotRepository _repository;

  Future<SpotMapSummary> call() async {
    try {
      final spots = await _repository.list();
      final cars = _ofGroup(spots, SlotGroup.car);
      final motos = _ofGroup(spots, SlotGroup.moto);
      return SpotMapSummary(
        carBays: cars.length,
        carOutOfService: cars.where((spot) => !spot.active).length,
        motoBays: motos.length,
        motoOutOfService: motos.where((spot) => !spot.active).length,
      );
    } catch (_) {
      // The counts are explanatory only; the form keeps working.
      return SpotMapSummary.empty;
    }
  }

  List<ParkingSpot> _ofGroup(List<ParkingSpot> spots, SlotGroup group) => [
    for (final spot in spots)
      if (spot.group == group) spot,
  ];
}
