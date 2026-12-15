import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/state/submission.dart';
import 'package:parking_management/features/bay_sensors/application/bay_occupancy_cubit.dart';
import 'package:parking_management/features/bay_sensors/domain/entities/bay_occupancy.dart';

import '../../../helpers/fake_bay_repository.dart';

BayReading reading({int spotId = 10, BayState state = BayState.occupied}) =>
    BayReading(
      spotId: spotId,
      code: 'A$spotId',
      state: state,
      health: BayHealth.ok,
    );

BayMismatch mismatch({int id = 1}) => BayMismatch(
  id: id,
  spotId: 10,
  code: 'A10',
  kind: BayMismatchKind.occupiedUnassigned,
  openedAt: DateTime(2026, 11, 23, 10),
);

void main() {
  test('load paints the bays and the mismatches', () async {
    final cubit = BayOccupancyCubit(
      FakeBayRepository()
        ..occupancyValue = fakeBayOccupancy(
          bays: [reading()],
          mismatches: [mismatch()],
        ),
    );
    await cubit.load();
    final state = cubit.state as BayOccupancyLoaded;
    expect(state.occupancy.of(10)?.state, BayState.occupied);
    expect(state.occupancy.mismatches, hasLength(1));
    await cubit.close();
  });

  test('sensors off is the empty state, not a failure', () async {
    final cubit = BayOccupancyCubit(
      FakeBayRepository()
        ..occupancyValue = fakeBayOccupancy(sensorsEnabled: false),
    );
    await cubit.load();
    expect(cubit.state, isA<BayOccupancyEmpty>());
    await cubit.close();
  });

  test('a failure keeps the retry path', () async {
    final repository = FakeBayRepository()
      ..occupancyError = const NetworkFailure('offline');
    final cubit = BayOccupancyCubit(repository);
    await cubit.load();
    expect(cubit.state, isA<BayOccupancyFailure>());
    await cubit.close();
  });

  test('a failed refresh keeps the marks already on screen', () async {
    final repository = FakeBayRepository()
      ..occupancyValue = fakeBayOccupancy(bays: [reading()]);
    final cubit = BayOccupancyCubit(repository);
    await cubit.load();
    repository.occupancyError = const NetworkFailure('offline');
    await cubit.refresh();
    final state = cubit.state as BayOccupancyLoaded;
    expect(state.occupancy.bays, hasLength(1));
    expect(state.submission, isA<SubmissionFailed>());
    await cubit.close();
  });

  test('dismissing a mismatch reloads the list', () async {
    final repository = FakeBayRepository()
      ..occupancyValue = fakeBayOccupancy(
        bays: [reading()],
        mismatches: [mismatch(id: 7)],
      );
    final cubit = BayOccupancyCubit(repository);
    await cubit.load();
    repository.occupancyValue = fakeBayOccupancy(bays: [reading()]);
    await cubit.dismiss(7);
    expect(repository.dismissed, [7]);
    final state = cubit.state as BayOccupancyLoaded;
    expect(state.occupancy.mismatches, isEmpty);
    expect(state.submission, isA<SubmissionSucceeded>());
    await cubit.close();
  });

  test('a failed dismiss reports the failure and keeps the marks', () async {
    final repository = FakeBayRepository()
      ..occupancyValue = fakeBayOccupancy(
        bays: [reading()],
        mismatches: [mismatch(id: 7)],
      );
    final cubit = BayOccupancyCubit(repository);
    await cubit.load();
    repository.dismissError = const NetworkFailure('offline');
    await cubit.dismiss(7);
    final state = cubit.state as BayOccupancyLoaded;
    expect(state.occupancy.mismatches, hasLength(1));
    expect(state.submission, isA<SubmissionFailed>());
    await cubit.close();
  });
}
