import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/check_out/domain/entities/slot_board.dart';
import 'package:parking_management/features/spots/application/load_spot_map_summary.dart';
import 'package:parking_management/features/spots/domain/entities/parking_spot.dart';

import '../../../helpers/fake_spot_repository.dart';

void main() {
  test('Success: counts bays and out-of-service per group', () async {
    final loader = LoadSpotMapSummary(
      FakeSpotRepository(const [
        ParkingSpot(id: 1, code: 'A1', group: SlotGroup.car, row: 0, col: 0),
        ParkingSpot(
          id: 2,
          code: 'A2',
          group: SlotGroup.car,
          row: 0,
          col: 1,
          active: false,
        ),
        ParkingSpot(id: 3, code: 'M1', group: SlotGroup.moto, row: 0, col: 0),
      ]),
    );

    final summary = await loader();

    expect(summary.carBays, 2);
    expect(summary.carOutOfService, 1);
    expect(summary.motoBays, 1);
    expect(summary.motoOutOfService, 0);
  });

  test('Failure: a map failure leaves the counters editable', () async {
    final loader = LoadSpotMapSummary(
      FakeSpotRepository(const [])..listError = const NetworkFailure('offline'),
    );

    final summary = await loader();

    expect(summary.carBays, 0);
    expect(summary.motoBays, 0);
  });
}
