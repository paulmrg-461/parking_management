import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/check_out/domain/entities/slot_board.dart';
import 'package:parking_management/features/spots/application/spots_cubit.dart';
import 'package:parking_management/features/spots/domain/entities/parking_spot.dart';

import '../../../helpers/fake_spot_repository.dart';
import '../../../helpers/gate.dart';

const _a1 = ParkingSpot(
  id: 1,
  code: 'A1',
  group: SlotGroup.car,
  row: 0,
  col: 0,
);
const _a2 = ParkingSpot(
  id: 2,
  code: 'A2',
  group: SlotGroup.car,
  row: 0,
  col: 1,
);

class _GatedRepository extends FakeSpotRepository {
  _GatedRepository() : super(const [_a1, _a2]);

  final reads = Gate();
  final writes = Gate();
  int saveCalls = 0;

  @override
  Future<List<ParkingSpot>> list() async {
    final rows = await super.list();
    await reads.pass();
    return rows;
  }

  @override
  Future<ParkingSpot> save({
    int? id,
    required String code,
    required SlotGroup group,
    required int row,
    required int col,
    bool active = true,
    String? reason,
  }) async {
    saveCalls++;
    await writes.pass();
    return super.save(
      id: id,
      code: code,
      group: group,
      row: row,
      col: col,
      active: active,
      reason: reason,
    );
  }

  @override
  Future<void> delete(int id) async {
    await writes.pass();
    return super.delete(id);
  }
}

void main() {
  late _GatedRepository repository;
  late SpotsCubit cubit;

  setUp(() async {
    repository = _GatedRepository();
    cubit = SpotsCubit(repository);
    await cubit.load();
    repository.writes.hold();
  });

  tearDown(() => cubit.close());

  ParkingSpot spot(int id) =>
      cubit.state.spots.firstWhere((item) => item.id == id);

  test('Failure: a failed move only rolls back its own bay', () async {
    final first = cubit.move(_a1, 5, 5);
    final second = cubit.move(_a2, 6, 6);
    await pumpEventQueue();
    repository.writes.release(1);
    await second;
    repository.writes.fail(const NetworkFailure('offline'));
    await first;

    expect((spot(1).row, spot(1).col), (0, 0));
    expect((spot(2).row, spot(2).col), (6, 6));
    expect(cubit.state.actionError, isA<NetworkFailure>());
  });

  test('Failure: a failed removal only brings back its own bay', () async {
    final removing = cubit.remove(_a1);
    final moving = cubit.move(_a2, 6, 6);
    await pumpEventQueue();
    repository.writes.release(1);
    await moving;
    repository.writes.fail(const NetworkFailure('offline'));
    await removing;

    expect(cubit.state.spots.map((item) => item.id), [1, 2]);
    expect(spot(2).row, 6);
  });

  test(
    'Failure: an older move never undoes the newer one of the same bay',
    () async {
      final first = cubit.move(_a1, 5, 5);
      final second = cubit.move(spot(1), 7, 7);
      await pumpEventQueue();
      repository.writes.release(1);
      await second;
      repository.writes.release();
      await first;

      expect((spot(1).row, spot(1).col), (7, 7));
    },
  );

  test('Security: a double tap draws one bay, even across a reload', () async {
    final first = cubit.add(code: 'A3', group: SlotGroup.car);
    final second = cubit.add(code: 'A3', group: SlotGroup.car);
    await cubit.load();
    final third = cubit.add(code: 'A3', group: SlotGroup.car);
    await pumpEventQueue();
    while (repository.writes.waiting > 0) {
      repository.writes.release();
    }
    await Future.wait([first, second, third]);

    expect(repository.saveCalls, 1);
  });

  test('Failure: a load older than a move never undoes it', () async {
    repository.reads.hold();
    final loading = cubit.load();
    await pumpEventQueue();
    repository.reads.open();
    repository.writes.open();
    final moving = cubit.move(_a1, 5, 5);
    await pumpEventQueue();
    await moving;
    repository.reads.release();
    await loading;

    expect(spot(1).row, 5);
  });
}
