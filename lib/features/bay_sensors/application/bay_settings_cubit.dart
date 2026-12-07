import '../../../core/error/failure.dart';
import '../../../core/state/resilient_cubit.dart';
import '../../../core/state/submission.dart';
import '../domain/entities/bay_sensor.dart';
import '../domain/repositories/bay_repository.dart';

sealed class BaySettingsState {
  const BaySettingsState();
}

final class BaySettingsLoading extends BaySettingsState {
  const BaySettingsLoading();
}

final class BaySettingsFailure extends BaySettingsState {
  const BaySettingsFailure(this.failure);
  final Failure failure;
}

final class BaySettingsLoaded extends BaySettingsState {
  const BaySettingsLoaded(this.settings, {this.submission = const SubmissionIdle()});

  final BaySensorSettings settings;
  final Submission submission;

  BaySettingsLoaded withSubmission(Submission value) =>
      BaySettingsLoaded(settings, submission: value);
}

/// Debounce, staleness and alert limits of the bay sensors. Admin-only on the
/// server; the sheet hides the entry for operators.
class BaySettingsCubit extends ResilientCubit<BaySettingsState> {
  BaySettingsCubit(this._repository) : super(const BaySettingsLoading());

  final BayRepository _repository;

  Future<void> load() async {
    emit(const BaySettingsLoading());
    await _fetch();
  }

  Future<void> save(BaySensorSettings settings) async {
    final current = state;
    if (current is! BaySettingsLoaded) return;
    if (current.submission.isInProgress) return;
    emit(current.withSubmission(const SubmissionInProgress()));
    try {
      final saved = await _repository.saveSettings(settings);
      emit(BaySettingsLoaded(
        saved,
        submission: const SubmissionSucceeded<void>(null),
      ));
    } on Failure catch (failure) {
      emit(current.withSubmission(SubmissionFailed.of(failure)));
    }
  }

  Future<void> _fetch() async {
    try {
      emit(BaySettingsLoaded(await _repository.settings()));
    } on Failure catch (failure) {
      emit(BaySettingsFailure(failure));
    }
  }
}
