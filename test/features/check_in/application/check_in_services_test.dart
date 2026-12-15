import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/check_in/application/check_in_holds.dart';
import 'package:parking_management/features/check_in/application/known_plates.dart';
import 'package:parking_management/features/check_in/application/plate_memory_service.dart';
import 'package:parking_management/features/vehicles/domain/entities/vehicle.dart';

import '../../../helpers/fake_key_value_store.dart';
import '../../../helpers/fake_reservation_repository.dart';
import '../../../helpers/fake_vehicle_repository.dart';

void main() {
  group('PlateMemoryService', () {
    test('Success: remembers the last plate', () async {
      final store = FakeKeyValueStore();
      final memory = PlateMemoryService(store);
      expect(memory.readLastPlate(), isNull);

      await memory.writeLastPlate('ABC123');
      expect(memory.readLastPlate(), 'ABC123');
    });

    test('Failure: a broken store is tolerated', () async {
      final store = FakeKeyValueStore()..putError = Exception('disk');
      final memory = PlateMemoryService(store);
      await memory.writeLastPlate('ABC123');
      expect(memory.readLastPlate(), isNull);
    });
  });

  group('KnownPlates', () {
    test('Success: suggests matching plates after loading', () async {
      final plates = KnownPlates(
        FakeVehicleRepository(const [
          Vehicle(id: 1, plate: 'ABC123', categoryId: 1),
          Vehicle(id: 2, plate: 'ABC999', categoryId: 1),
          Vehicle(id: 3, plate: 'XYZ111', categoryId: 1),
        ]),
      );
      expect(await plates.load(), isTrue);
      expect(plates.suggestionsFor('ab'), ['ABC123', 'ABC999']);
      expect(plates.suggestionsFor('a'), isEmpty);
    });

    test('Failure: a failing repository disables suggestions only', () async {
      final vehicles = FakeVehicleRepository(const [])
        ..listError = const NetworkFailure('offline');
      final plates = KnownPlates(vehicles);
      expect(await plates.load(), isFalse);
      expect(plates.loaded, isTrue);
      expect(plates.suggestionsFor('ab'), isEmpty);
    });
  });

  group('CheckInHolds', () {
    test('Success: lists active holds and cancels one', () async {
      final repository = FakeReservationRepository([
        sampleReservation(id: 4, plate: 'HOLD01'),
      ]);
      final holds = CheckInHolds(repository);
      expect((await holds.active()).single.id, 4);
      await holds.cancel(4);
      expect(repository.cancelledId, 4);
    });

    test('Failure: the repository error surfaces', () async {
      final repository = FakeReservationRepository()
        ..listError = const NetworkFailure('offline');
      final holds = CheckInHolds(repository);
      await expectLater(holds.active(), throwsA(isA<NetworkFailure>()));
    });
  });
}
