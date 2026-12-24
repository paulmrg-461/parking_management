import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/core/state/submission.dart';
import 'package:parking_management/features/loyalty/application/loyalty_admin_cubit.dart';
import 'package:parking_management/features/loyalty/domain/entities/loyalty_account.dart';
import 'package:parking_management/features/loyalty/domain/entities/loyalty_report.dart';
import 'package:parking_management/features/loyalty/domain/entities/loyalty_settings.dart';
import 'package:parking_management/features/loyalty/domain/repositories/loyalty_repository.dart';

import '../../../helpers/fake_loyalty_repository.dart';
import '../../../helpers/gate.dart';

class _GatedRepository extends FakeLoyaltyRepository {
  final reads = Gate();
  final writes = Gate();
  final reports = Gate();
  int saveCalls = 0;

  @override
  Future<List<LoyaltyAccount>> accounts({String? search}) async {
    final rows = await super.accounts(search: search);
    await reads.pass();
    return [
      for (final row in rows)
        if (search == null || row.plate.contains(search)) row,
    ];
  }

  @override
  Future<LoyaltyAdjustResult> adjust({
    required String plate,
    required int delta,
    required String reason,
  }) async {
    final result = await super.adjust(
      plate: plate,
      delta: delta,
      reason: reason,
    );
    await writes.pass();
    return result;
  }

  @override
  Future<LoyaltySettings> saveSettings(LoyaltySettings next) async {
    saveCalls++;
    await writes.pass();
    return super.saveSettings(next);
  }

  @override
  Future<LoyaltyReport> report({
    required DateTime start,
    required DateTime end,
  }) async {
    final result = await super.report(start: start, end: end);
    await reports.pass();
    return result;
  }
}

void main() {
  late _GatedRepository repository;
  late LoyaltyAdminCubit cubit;
  late List<Submission> outcomes;

  setUp(() async {
    repository = _GatedRepository()
      ..accountRows = const [
        LoyaltyAccount(plate: 'ABC123', progress: 3, earnedTotal: 2),
        LoyaltyAccount(plate: 'XYZ987', progress: 1),
      ];
    cubit = LoyaltyAdminCubit(repository);
    await cubit.load();
    outcomes = [];
    Submission previous = const SubmissionIdle();
    cubit.stream.listen((state) {
      if (state is LoyaltyAdminLoaded && state.submission != previous) {
        previous = state.submission;
        if (!previous.isInProgress) {
          outcomes.add(previous);
        }
      }
    });
  });

  tearDown(() => cubit.close());

  LoyaltyAdminLoaded loaded() => cubit.state as LoyaltyAdminLoaded;
  List<String> plates() => [for (final row in loaded().accounts) row.plate];
  Future<void> adjust() =>
      cubit.adjust(plate: 'ABC123', delta: 1, reason: 'Ajuste');

  test(
    'Failure: a failed refresh never reports the adjustment as failed',
    () async {
      repository.loadError = const NetworkFailure('offline');

      await adjust();
      await pumpEventQueue();

      expect(repository.adjustCalls, 1);
      expect(outcomes.single, isA<SubmissionSucceeded<LoyaltyAdjustResult>>());
      expect(plates(), ['ABC123', 'XYZ987']);
      expect(loaded().accounts.first.progress, 4, reason: 'server answer');
      expect(loaded().accounts.first.earnedTotal, 2);
    },
  );

  test('Security: a double tap adjusts the points once', () async {
    repository.writes.hold();
    final first = adjust();
    final second = adjust();
    await pumpEventQueue();
    repository.writes.open();
    while (repository.writes.waiting > 0) {
      repository.writes.release();
    }
    await Future.wait([first, second]);
    await pumpEventQueue();

    expect(repository.adjustCalls, 1);
    expect(outcomes, hasLength(1));
  });

  test('Security: a double tap saves the program once', () async {
    repository.writes.hold();
    final first = cubit.save(const LoyaltySettings(visitsRequired: 6));
    final second = cubit.save(const LoyaltySettings(visitsRequired: 6));
    await pumpEventQueue();
    while (repository.writes.waiting > 0) {
      repository.writes.release();
    }
    await Future.wait([first, second]);

    expect(repository.saveCalls, 1);
  });

  test('Failure: a slow older search never replaces the newer one', () async {
    repository.reads.hold();
    final older = cubit.search('ABC');
    final newer = cubit.search('XYZ');
    await pumpEventQueue();
    repository.reads.release(1);
    await newer;
    repository.reads.release();
    await older;

    expect(plates(), ['XYZ987']);
  });

  test(
    'Failure: reads landing during an adjustment keep it in progress',
    () async {
      repository.reads.hold();
      repository.reports.hold();
      final search = cubit.search('XYZ');
      final report = cubit.loadReport(
        DateTime(2026, 11),
        DateTime(2026, 11, 30),
      );
      repository.writes.hold();
      final adjusting = adjust();
      await pumpEventQueue();

      repository.reads.release();
      await search;
      expect(plates(), ['XYZ987']);
      expect(loaded().submission.isInProgress, isTrue);

      repository.reports.release();
      await report;
      expect(loaded().submission.isInProgress, isTrue);

      repository.reads.open();
      repository.writes.release();
      await adjusting;
      expect(loaded().report, isNotNull, reason: 'report survives the write');
      expect(plates(), ['XYZ987'], reason: 'search survives the write');
    },
  );

  test(
    'Failure: a failed search is not the outcome of the adjustment',
    () async {
      repository.reads.hold();
      final search = cubit.search('XYZ');
      repository.writes.hold();
      final adjusting = adjust();
      await pumpEventQueue();

      repository.reads.fail(const NetworkFailure('offline'));
      await search;
      expect(loaded().submission.isInProgress, isTrue);

      repository.reads.open();
      repository.writes.release();
      await adjusting;
      await pumpEventQueue();
      expect(outcomes.single, isA<SubmissionSucceeded<LoyaltyAdjustResult>>());
    },
  );
}
