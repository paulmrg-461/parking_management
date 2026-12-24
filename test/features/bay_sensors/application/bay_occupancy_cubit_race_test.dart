import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/state/submission.dart';
import 'package:parking_management/features/bay_sensors/application/bay_occupancy_cubit.dart';
import 'package:parking_management/features/bay_sensors/domain/entities/bay_occupancy.dart';

import '../../../helpers/fake_bay_repository.dart';
import '../../../helpers/gate.dart';

BayMismatch _mismatch(int id) => BayMismatch(
  id: id,
  spotId: id,
  code: 'A$id',
  kind: BayMismatchKind.values.first,
  openedAt: DateTime(2026, 11, 23),
);

class _GatedRepository extends FakeBayRepository {
  _GatedRepository() {
    occupancyValue = fakeBayOccupancy(
      bays: const [
        BayReading(
          spotId: 1,
          code: 'A1',
          state: BayState.occupied,
          health: BayHealth.ok,
        ),
      ],
      mismatches: [_mismatch(1), _mismatch(2)],
    );
  }

  final reads = Gate();
  final writes = Gate();

  @override
  Future<BayOccupancy> occupancy() async {
    final result = await super.occupancy();
    await reads.pass();
    return result;
  }

  @override
  Future<void> dismissMismatch(int id, {String? note}) async {
    await writes.pass();
    return super.dismissMismatch(id, note: note);
  }
}

void main() {
  late _GatedRepository repository;
  late BayOccupancyCubit cubit;

  setUp(() async {
    repository = _GatedRepository();
    cubit = BayOccupancyCubit(repository);
    await cubit.load();
  });

  tearDown(() => cubit.close());

  BayOccupancyLoaded loaded() => cubit.state as BayOccupancyLoaded;
  List<int> alerts() => [
    for (final item in loaded().occupancy.mismatches) item.id,
  ];

  test('Failure: a failed refresh never hides a dismissed alert', () async {
    repository.occupancyError = const NetworkFailure('offline');

    await cubit.dismiss(1);

    expect(loaded().submission, isA<SubmissionSucceeded>());
    expect(alerts(), [2]);
  });

  test('Security: a refresh never re-enables a running dismissal', () async {
    repository.writes.hold();
    final first = cubit.dismiss(1);
    await cubit.refresh();
    final second = cubit.dismiss(1);
    await pumpEventQueue();
    while (repository.writes.waiting > 0) {
      repository.writes.release();
    }
    await Future.wait([first, second]);

    expect(repository.dismissed, [1]);
  });

  test('Failure: a late refresh failure keeps the newer alerts', () async {
    repository.reads.hold();
    final refreshing = cubit.refresh();
    await pumpEventQueue();
    repository.reads.open();
    repository.occupancyValue = fakeBayOccupancy(
      bays: repository.occupancyValue.bays,
      mismatches: [_mismatch(2)],
    );
    await cubit.dismiss(1);
    repository.reads.fail(const NetworkFailure('offline'));
    await refreshing;

    expect(alerts(), [2]);
  });
}
