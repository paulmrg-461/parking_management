import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/features/records/application/records_cubit.dart';
import 'package:parking_management/features/records/domain/entities/session_record.dart';

import '../../../helpers/fake_record_repository.dart';
import '../../../helpers/gate.dart';

class _GatedRepository extends FakeRecordRepository {
  _GatedRepository(super.records);

  final reads = Gate();

  @override
  Future<SessionRecordPage> list({
    String plate = '',
    DateTime? from,
    DateTime? to,
    int offset = 0,
    int limit = 50,
  }) async {
    final page = await super.list(
      plate: plate,
      from: from,
      to: to,
      offset: offset,
      limit: limit,
    );
    await reads.pass();
    return page;
  }
}

void main() {
  late _GatedRepository repository;
  late RecordsCubit cubit;

  setUp(() async {
    repository = _GatedRepository([
      for (var i = 1; i <= 300; i++)
        sampleRecord(id: i, plate: i.isOdd ? 'ABC$i' : 'XYZ$i'),
    ]);
    cubit = RecordsCubit(repository, pageSize: 2);
    await cubit.load();
  });

  tearDown(() => cubit.close());

  List<int> ids() => [for (final record in cubit.state.records) record.id];

  test(
    'Failure: a page of the old filter is not added to the new one',
    () async {
      repository.reads.hold();
      final more = cubit.loadMore();
      final filtered = cubit.load(query: 'XYZ');
      await pumpEventQueue();
      repository.reads.release(1);
      await filtered;
      expect(ids(), [2, 4]);

      repository.reads.release();
      await more;

      expect(ids(), [2, 4]);
      expect(cubit.state.total, 150);
      expect(cubit.state.loadingMore, isFalse);

      repository.reads.open();
      await cubit.loadMore();
      expect(ids(), [2, 4, 6, 8], reason: 'paging works again');
    },
  );

  test(
    'Failure: changing the filter does not mix the running export',
    () async {
      await cubit.load(query: 'ABC');
      repository.records = [
        for (var i = 1; i <= 600; i++)
          sampleRecord(id: i, plate: i.isOdd ? 'ABC$i' : 'XYZ$i'),
      ];
      repository.reads.hold();
      final exporting = cubit.exportAll();
      await pumpEventQueue();
      repository.reads.open();
      await cubit.load(query: 'XYZ');
      repository.reads.release();

      final rows = await exporting;

      expect(rows, hasLength(300));
      expect(rows!.every((row) => row.plate.startsWith('ABC')), isTrue);
    },
  );
}
