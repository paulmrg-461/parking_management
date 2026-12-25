import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/features/feedback/application/feedback_summary_cubit.dart';
import 'package:parking_management/features/feedback/application/public_feedback_cubit.dart';
import 'package:parking_management/features/feedback/domain/entities/feedback_invite.dart';
import 'package:parking_management/features/feedback/domain/entities/feedback_summary.dart';

import '../../../helpers/fake_feedback_repository.dart';
import '../../../helpers/gate.dart';

class _GatedRepository extends FakeFeedbackRepository {
  final reads = Gate();
  final writes = Gate();

  @override
  Future<FeedbackSummary> summary(int days) async {
    final result = await super.summary(days);
    await reads.pass();
    return result;
  }

  @override
  Future<int> submitByToken({
    required String token,
    required int rating,
    String comment = '',
  }) async {
    final stored = await super.submitByToken(token: token, rating: rating);
    await writes.pass();
    return stored;
  }
}

void main() {
  test('Failure: a slow older period never replaces the newer one', () async {
    final repository = _GatedRepository()..reads.hold();
    final cubit = FeedbackSummaryCubit(repository);
    addTearDown(cubit.close);
    final older = cubit.load(90);
    final newer = cubit.load(7);
    await pumpEventQueue();
    repository.reads.release(1);
    await newer;
    repository.reads.release();
    await older;

    expect((cubit.state as FeedbackSummaryLoaded).days, 7);
  });

  test('Security: a double tap sends one rating', () async {
    final repository = _GatedRepository()
      ..inviteToReturn = const FeedbackInvite(
        lotId: 1,
        lotName: 'Central',
        rateable: true,
        rated: false,
      );
    final cubit = PublicFeedbackCubit(repository);
    addTearDown(cubit.close);
    await cubit.load(token: 'token');
    repository.writes.hold();
    final first = cubit.submit(rating: 5);
    final second = cubit.submit(rating: 5);
    await pumpEventQueue();
    while (repository.writes.waiting > 0) {
      repository.writes.release();
    }
    await Future.wait([first, second]);

    expect(repository.submitByTokenCalls, 1);
    expect(cubit.state, const FeedbackSubmitted(5));
  });
}
