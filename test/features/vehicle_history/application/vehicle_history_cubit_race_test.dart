import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/features/vehicle_history/domain/repositories/vehicle_history_repository.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/vehicle_history/application/vehicle_history_cubit.dart';
import 'package:parking_management/features/vehicle_history/domain/entities/vehicle_history.dart';

import '../../../helpers/fake_vehicle_history_repository.dart';
import '../../../helpers/gate.dart';

class _GatedRepository extends FakeVehicleHistoryRepository {
  final reads = Gate();
  final writes = Gate();

  @override
  Future<VehicleHistory> lookup(String plate) async {
    lookups.add(plate);
    await reads.pass();
    return sampleHistory(plate: plate);
  }

  @override
  Future<VehicleFlags> updateFlags(
    String plate, {
    bool? blacklisted,
    String? notes,
    String? ownerPhone,
    String? ownerName,
  }) async {
    await writes.pass();
    return VehicleFlags(plate: plate, isBlacklisted: blacklisted ?? false);
  }
}

void main() {
  late _GatedRepository repository;
  late VehicleHistoryCubit cubit;

  setUp(() {
    repository = _GatedRepository();
    cubit = VehicleHistoryCubit(repository);
  });

  tearDown(() => cubit.close());

  test('Failure: a slow older search never replaces the newer plate', () async {
    repository.reads.hold();
    final older = cubit.search('ABC123');
    final newer = cubit.search('XYZ987');
    await pumpEventQueue();
    repository.reads.release(1);
    await newer;
    repository.reads.release();
    await older;

    expect(cubit.state.history?.plate, 'XYZ987');
  });

  test('Failure: a cleared search never comes back', () async {
    repository.reads.hold();
    final searching = cubit.search('ABC123');
    await pumpEventQueue();
    cubit.clear();
    repository.reads.release();
    await searching;

    expect(cubit.state, const VehicleHistoryState());
  });

  test('Security: flags of one plate never replace another vehicle', () async {
    await cubit.search('ABC123');
    repository.writes.hold();
    final flagging = cubit.updateFlags(blacklisted: true);
    await cubit.search('XYZ987');
    repository.writes.release();
    await flagging;

    expect(cubit.state.history?.plate, 'XYZ987');
    expect(cubit.state.history?.isBlacklisted, isFalse);
  });

  test(
    'Failure: a failed flag change of the previous plate is reported',
    () async {
      await cubit.search('ABC123');
      repository.writes.hold();
      final flagging = cubit.updateFlags(blacklisted: true);
      await cubit.search('XYZ987');
      repository.writes.fail(const NetworkFailure('offline'));
      await flagging;

      expect(cubit.state.history?.plate, 'XYZ987');
      expect(cubit.state.failure, isA<NetworkFailure>());
    },
  );
}
