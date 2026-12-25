import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/anomalies/application/anomalies_cubit.dart';
import 'package:parking_management/features/anomalies/domain/entities/cash_anomaly.dart';

import '../../../helpers/fake_anomaly_repository.dart';
import '../../../helpers/gate.dart';

class _GatedRepository extends FakeAnomalyRepository {
  _GatedRepository() {
    listToReturn = AnomalyList(
      items: [anomaly(), anomaly(id: 2)],
      openCount: 2,
    );
  }

  final reads = Gate();
  final writes = Gate();

  @override
  Future<AnomalyList> list({
    AnomalyStatus? status,
    AnomalyRule? rule,
    AnomalySeverity? severity,
  }) async {
    final result = await super.list(status: status);
    await reads.pass();
    return status == AnomalyStatus.dismissed ? AnomalyList.empty : result;
  }

  @override
  Future<CashAnomaly> resolve({
    required int id,
    required AnomalyStatus status,
    String? note,
  }) async {
    await writes.pass();
    return super.resolve(id: id, status: status, note: note);
  }
}

void main() {
  late _GatedRepository repository;
  late AnomaliesCubit cubit;

  setUp(() async {
    repository = _GatedRepository();
    cubit = AnomaliesCubit(repository);
    await cubit.load();
  });

  tearDown(() => cubit.close());

  AnomaliesLoaded loaded() => cubit.state as AnomaliesLoaded;

  test('Failure: a slow older filter never fills the newer one', () async {
    repository.reads.hold();
    final older = cubit.load(status: AnomalyStatus.open);
    final newer = cubit.load(status: AnomalyStatus.dismissed);
    await pumpEventQueue();
    repository.reads.release(1);
    await newer;
    repository.reads.release();
    await older;

    expect(loaded().status, AnomalyStatus.dismissed);
    expect(loaded().list.items, isEmpty);
  });

  test('Failure: a failed refresh never hides a saved review', () async {
    repository.listError = const NetworkFailure('offline');

    await cubit.resolve(id: 1, status: AnomalyStatus.acknowledged);

    expect(repository.resolved, hasLength(1));
    expect(loaded().list.items.map((item) => item.id), [2]);
    expect(loaded().list.openCount, 1);
    expect(loaded().notice, isNull);
    expect(loaded().resolvingId, isNull);
  });

  test('Failure: a failed review never restores the previous filter', () async {
    repository.writes.hold();
    final resolving = cubit.resolve(id: 1, status: AnomalyStatus.dismissed);
    await cubit.load(status: AnomalyStatus.dismissed);
    repository.writes.fail(const NetworkFailure('offline'));
    await resolving;

    expect(loaded().status, AnomalyStatus.dismissed);
    expect(loaded().list.items, isEmpty);
    expect(loaded().notice, isA<NetworkFailure>());
  });
}
