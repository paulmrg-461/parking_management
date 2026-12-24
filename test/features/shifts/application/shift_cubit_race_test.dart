import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/state/submission.dart';
import 'package:parking_management/features/shifts/application/shift_cubit.dart';
import 'package:parking_management/features/shifts/domain/entities/shift_summary.dart';

import '../../../helpers/fake_shift_repository.dart';
import '../../../helpers/gate.dart';

class _GatedRepository extends FakeShiftRepository {
  final reads = Gate();
  final ranges = Gate();

  @override
  Future<ShiftSummary?> current() async {
    final shift = await super.current();
    await reads.pass();
    return shift;
  }

  @override
  Future<List<ShiftSummary>> history({
    int limit = 20,
    DateTime? from,
    DateTime? to,
  }) async {
    await super.history(limit: limit, from: from, to: to);
    await ranges.pass();
    return from == null ? historyShifts : [sampleShift(id: from.month)];
  }
}

void main() {
  late _GatedRepository repository;
  late ShiftCubit cubit;

  setUp(() {
    repository = _GatedRepository();
    cubit = ShiftCubit(repository);
  });

  tearDown(() => cubit.close());

  test(
    'Security: a load older than the opening never hides the shift',
    () async {
      repository.reads.hold();
      final loading = cubit.load();
      await pumpEventQueue();
      await cubit.open(20000);
      repository.reads.release();
      await loading;

      expect(cubit.state.status, ShiftStatus.loaded);
      expect(cubit.state.current?.openingFloat, 20000);
    },
  );

  test(
    'Security: a load older than the closing never reopens the shift',
    () async {
      repository.currentShift = sampleShift();
      await cubit.load();
      repository.reads.hold();
      final loading = cubit.load();
      await pumpEventQueue();
      await cubit.closeShift(countedCash: 15000);
      repository.reads.release();
      await loading;

      expect(cubit.state.current, isNull);
    },
  );

  test(
    'Failure: a slow older range never replaces the newer history',
    () async {
      repository.ranges.hold();
      final older = cubit.load(admin: true, historyFrom: DateTime(2026, 10));
      final newer = cubit.load(admin: true, historyFrom: DateTime(2026, 11));
      await pumpEventQueue();
      repository.ranges.release(1);
      await newer;
      repository.ranges.release();
      await older;

      expect(cubit.state.historyFrom, DateTime(2026, 11));
      expect(cubit.state.history.single.id, 11);
    },
  );

  test('Failure: a refresh keeps the range that was just picked', () async {
    repository.ranges.hold();
    final picked = cubit.load(admin: true, historyFrom: DateTime(2026, 11));
    final refresh = cubit.load(admin: true);
    await pumpEventQueue();
    while (repository.ranges.waiting > 0) {
      repository.ranges.release();
    }
    await Future.wait([picked, refresh]);

    expect(cubit.state.historyFrom, DateTime(2026, 11));
  });

  test('Failure: a failed refresh never hides a saved adjustment', () async {
    repository
      ..currentShift = sampleShift(id: 5)
      ..historyShifts = [sampleShift(id: 2, countedCash: 1, closed: true)];
    await cubit.load(admin: true);
    repository.reads.hold();
    final adjusting = cubit.adjust(
      shiftId: 2,
      countedCash: 15000,
      reason: 'Recount',
    );
    await pumpEventQueue();
    repository.reads.fail(const NetworkFailure('offline'));
    await adjusting;

    expect(cubit.state.status, ShiftStatus.loaded);
    expect(cubit.state.submission, isA<SubmissionSucceeded>());
    expect(cubit.state.current?.id, 5, reason: 'another shift was adjusted');
    expect(cubit.state.history.single.countedCash, 15000);
  });
}
