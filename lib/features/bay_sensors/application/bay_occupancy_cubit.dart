import '../../../core/error/failure.dart';
import '../../../core/state/resilient_cubit.dart';
import '../../../core/state/single_flight.dart';
import '../../../core/state/submission.dart';
import '../domain/entities/bay_occupancy.dart';
import '../domain/repositories/bay_repository.dart';

sealed class BayOccupancyState {
  const BayOccupancyState();
}

final class BayOccupancyLoading extends BayOccupancyState {
  const BayOccupancyLoading();
}

final class BayOccupancyFailure extends BayOccupancyState {
  const BayOccupancyFailure(this.failure);
  final Failure failure;
}

/// Sensors off, or no bay reports yet: the board draws no marks.
final class BayOccupancyEmpty extends BayOccupancyState {
  const BayOccupancyEmpty({this.submission = const SubmissionIdle()});
  final Submission submission;

  BayOccupancyEmpty withSubmission(Submission value) =>
      BayOccupancyEmpty(submission: value);
}

final class BayOccupancyLoaded extends BayOccupancyState {
  const BayOccupancyLoaded(
    this.occupancy, {
    this.submission = const SubmissionIdle(),
  });

  final BayOccupancy occupancy;
  final Submission submission;

  BayOccupancyLoaded withSubmission(Submission value) =>
      BayOccupancyLoaded(occupancy, submission: value);

  BayOccupancyLoaded without(int mismatchId) => BayOccupancyLoaded(
    BayOccupancy(
      sensorsEnabled: occupancy.sensorsEnabled,
      bays: occupancy.bays,
      mismatches: [
        for (final mismatch in occupancy.mismatches)
          if (mismatch.id != mismatchId) mismatch,
      ],
    ),
    submission: submission,
  );
}

/// Read side of the sensors: what the dashboard paints and what the alert
/// card dismisses. Advisory only: it never changes capacity or sessions.
class BayOccupancyCubit extends ResilientCubit<BayOccupancyState>
    with SingleFlight<BayOccupancyState> {
  BayOccupancyCubit(this._repository) : super(const BayOccupancyLoading());

  final BayRepository _repository;

  /// Latest request: older answers are dropped.
  int _token = 0;

  Future<void> load() async {
    emit(const BayOccupancyLoading());
    await _fetch(onFailure: (failure) => emit(BayOccupancyFailure(failure)));
  }

  /// Pull to refresh: keeps the current marks on screen while it reloads, and
  /// keeps them if the reload fails (the failure rides on the submission).
  Future<void> refresh() => _fetch(
    onFailure: (failure) {
      final latest = state;
      if (latest is! BayOccupancyLoaded) {
        emit(BayOccupancyFailure(failure));
      } else if (!isWriting) {
        emit(latest.withSubmission(SubmissionFailed.of(failure)));
      }
    },
  );

  Future<void> dismiss(int mismatchId, {String? note}) async {
    final current = state;
    if (current is! BayOccupancyLoaded) return;
    final committed = await singleFlight(() async {
      emit(current.withSubmission(const SubmissionInProgress()));
      try {
        await _repository.dismissMismatch(mismatchId, note: note);
        emit(
          latestOr(current)
              .without(mismatchId)
              .withSubmission(const SubmissionSucceeded<void>(null)),
        );
        return true;
      } on Failure catch (failure) {
        emit(latestOr(current).withSubmission(SubmissionFailed.of(failure)));
        return false;
      }
    });
    if (committed ?? false) {
      // Best effort: the alert is already gone from the card.
      await _fetch(
        submission: const SubmissionSucceeded<void>(null),
        onFailure: (_) {},
      );
    }
  }

  Future<void> _fetch({
    required void Function(Failure failure) onFailure,
    Submission submission = const SubmissionIdle(),
  }) async {
    final token = ++_token;
    try {
      final occupancy = await _repository.occupancy();
      if (token != _token) return;
      final outcome = isWriting ? const SubmissionInProgress() : submission;
      emit(
        !occupancy.sensorsEnabled || occupancy.bays.isEmpty
            ? BayOccupancyEmpty(submission: outcome)
            : BayOccupancyLoaded(occupancy, submission: outcome),
      );
    } on Failure catch (failure) {
      if (token == _token) onFailure(failure);
    }
  }
}
