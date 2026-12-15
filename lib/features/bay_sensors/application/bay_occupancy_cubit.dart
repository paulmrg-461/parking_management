import '../../../core/error/failure.dart';
import '../../../core/state/resilient_cubit.dart';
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
  const BayOccupancyLoaded(this.occupancy, {this.submission = const SubmissionIdle()});

  final BayOccupancy occupancy;
  final Submission submission;

  BayOccupancyLoaded withSubmission(Submission value) =>
      BayOccupancyLoaded(occupancy, submission: value);
}

/// Read side of the sensors: what the dashboard paints and what the alert
/// card dismisses. Advisory only: it never changes capacity or sessions.
class BayOccupancyCubit extends ResilientCubit<BayOccupancyState> {
  BayOccupancyCubit(this._repository) : super(const BayOccupancyLoading());

  final BayRepository _repository;

  Future<void> load() async {
    emit(const BayOccupancyLoading());
    await _fetch();
  }

  /// Pull to refresh: keeps the current marks on screen while it reloads, and
  /// keeps them if the reload fails (the failure rides on the submission).
  Future<void> refresh() => _fetch(keepOnError: true);

  Future<void> dismiss(int mismatchId, {String? note}) async {
    final current = state;
    if (current is! BayOccupancyLoaded) return;
    if (current.submission.isInProgress) return;
    emit(current.withSubmission(const SubmissionInProgress()));
    try {
      await _repository.dismissMismatch(mismatchId, note: note);
      await _fetch(submission: const SubmissionSucceeded<void>(null));
    } on Failure catch (failure) {
      emit(current.withSubmission(SubmissionFailed.of(failure)));
    }
  }

  Future<void> _fetch({
    Submission submission = const SubmissionIdle(),
    bool keepOnError = false,
  }) async {
    final current = state;
    try {
      final occupancy = await _repository.occupancy();
      if (!occupancy.sensorsEnabled || occupancy.bays.isEmpty) {
        emit(BayOccupancyEmpty(submission: submission));
      } else {
        emit(BayOccupancyLoaded(occupancy, submission: submission));
      }
    } on Failure catch (failure) {
      if (keepOnError && current is BayOccupancyLoaded) {
        emit(current.withSubmission(SubmissionFailed.of(failure)));
      } else {
        emit(BayOccupancyFailure(failure));
      }
    }
  }
}
