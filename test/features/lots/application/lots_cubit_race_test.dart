import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/lot/lot_context.dart';
import 'package:parking_management/core/lot/lot_session.dart';
import 'package:parking_management/features/lots/application/lots_cubit.dart';
import 'package:parking_management/features/lots/domain/entities/parking_lot.dart';

import '../../../helpers/fake_key_value_store.dart';
import '../../../helpers/fake_lots_repository.dart';
import '../../../helpers/gate.dart';

class _GatedRepository extends FakeLotsRepository {
  _GatedRepository()
    : super([sampleLot(), sampleLot(id: 2, code: 'N2', name: 'North')]);

  final reads = Gate();
  final writes = Gate();
  int createCalls = 0;

  @override
  Future<List<ParkingLot>> myLots() async {
    final rows = await super.myLots();
    await reads.pass();
    return rows;
  }

  @override
  Future<ParkingLot> create({
    required String code,
    required String name,
    String address = '',
    String timezone = 'America/Bogota',
  }) async {
    createCalls++;
    await writes.pass();
    return super.create(code: code, name: name, address: address);
  }
}

class _GatedStore extends FakeKeyValueStore {
  final writes = Gate();

  @override
  Future<void> put(String box, String key, Object? value) async {
    await super.put(box, key, value);
    await writes.pass();
  }
}

void main() {
  late _GatedRepository repository;
  late _GatedStore store;
  late LotContext context;
  late LotsCubit cubit;

  setUp(() async {
    repository = _GatedRepository();
    store = _GatedStore();
    context = LotContext(store, LotSession());
    cubit = LotsCubit(repository, context);
    await cubit.load();
  });

  tearDown(() => cubit.close());

  LotsLoaded loaded() => cubit.state as LotsLoaded;

  test('Security: a lot picked during a creation stays active', () async {
    repository.writes.hold();
    final creating = cubit.create(code: 'S3', name: 'South');
    await pumpEventQueue();
    await cubit.select(2);
    repository.writes.release();
    await creating;

    expect(context.activeLotId, 2);
    expect(loaded().activeId, 2, reason: 'screen and x-lot-id must agree');
    expect(loaded().lots, hasLength(3));
  });

  test('Security: a lot picked during a reload stays active', () async {
    repository.reads.hold();
    final loading = cubit.load();
    await pumpEventQueue();
    await cubit.select(2);
    repository.reads.release();
    await loading;

    expect(context.activeLotId, 2);
    expect(loaded().activeId, 2);
  });

  test('Security: a slow store never brings back the previous pick', () async {
    store.writes.hold();
    final first = cubit.select(2);
    final second = cubit.select(1);
    await pumpEventQueue();
    store.writes.release(1);
    await second;
    store.writes.release();
    await first;

    expect(context.activeLotId, 1);
    expect(loaded().activeId, 1);
  });

  test('Security: a double tap creates one lot', () async {
    repository.writes.hold();
    final first = cubit.create(code: 'S3', name: 'South');
    final second = cubit.create(code: 'S3', name: 'South');
    await pumpEventQueue();
    while (repository.writes.waiting > 0) {
      repository.writes.release();
    }
    await Future.wait([first, second]);

    expect(repository.createCalls, 1);
  });

  test('Failure: a reload older than a creation keeps the new lot', () async {
    repository.reads.hold();
    final loading = cubit.load();
    await pumpEventQueue();
    await cubit.create(code: 'S3', name: 'South');
    repository.reads.open();
    repository.reads.release();
    await loading;

    expect(loaded().lots.map((lot) => lot.name), contains('South'));
  });
}
