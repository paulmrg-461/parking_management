import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/damage_comparison/application/damage_comparison_cubit.dart';
import 'package:parking_management/features/damage_comparison/domain/entities/damage_comparison.dart';

import '../../../helpers/fake_damage_repository.dart';
import '../../../helpers/gate.dart';

class _GatedRepository extends FakeDamageRepository {
  _GatedRepository() : super(view: sampleDamageView());

  final runs = Gate();
  final reviews = Gate();

  @override
  Future<DamageView> run({required int sessionId, String locale = 'es'}) async {
    await runs.pass();
    return super.run(sessionId: sessionId, locale: locale);
  }

  @override
  Future<DamageFinding> review({
    required int findingId,
    required FindingReview status,
    required String note,
  }) async {
    await reviews.pass();
    return super.review(findingId: findingId, status: status, note: note);
  }
}

void main() {
  late _GatedRepository repository;
  late DamageComparisonCubit cubit;

  setUp(() async {
    repository = _GatedRepository();
    cubit = DamageComparisonCubit(repository, sessionId: 1);
    await cubit.load();
  });

  tearDown(() => cubit.close());

  DamageLoaded loaded() => cubit.state as DamageLoaded;

  test('Security: a review never re-enables a running comparison', () async {
    repository.reviews.hold();
    final reviewing = cubit.review(3, FindingReview.confirmed, 'Real');
    repository.runs.hold();
    final running = cubit.run();
    await pumpEventQueue();
    repository.reviews.release();
    await reviewing;
    expect(loaded().running, isTrue);
    repository.runs.release();
    await running;
  });

  test('Failure: a failed run keeps the review saved meanwhile', () async {
    repository.runs.hold();
    final running = cubit.run();
    await cubit.review(3, FindingReview.confirmed, 'Real damage');
    repository.runs.fail(const NetworkFailure('offline'));
    await running;

    final finding = loaded().view.comparison!.findings.single;
    expect(finding.reviewStatus, FindingReview.confirmed);
    expect(loaded().running, isFalse);
  });
}
