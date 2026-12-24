import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/state/resilient_cubit.dart';
import '../domain/entities/damage_comparison.dart';
import '../domain/repositories/damage_comparison_repository.dart';

sealed class DamageState extends Equatable {
  const DamageState();
  @override
  List<Object?> get props => const [];
}

final class DamageLoading extends DamageState {
  const DamageLoading();
}

final class DamageNotConfigured extends DamageState {
  const DamageNotConfigured();
}

final class DamageFailure extends DamageState {
  const DamageFailure(this.failure);
  final Failure failure;
  @override
  List<Object?> get props => [failure];
}

final class DamageLoaded extends DamageState {
  const DamageLoaded({
    required this.view,
    required this.ai,
    this.running = false,
    this.failure,
  });

  final DamageView view;
  final DamageAiStatus ai;
  final bool running;
  final Failure? failure;

  DamageLoaded copyWith({
    DamageView? view,
    DamageAiStatus? ai,
    bool? running,
    Failure? failure,
    bool clearFailure = false,
  }) => DamageLoaded(
    view: view ?? this.view,
    ai: ai ?? this.ai,
    running: running ?? this.running,
    failure: clearFailure ? null : (failure ?? this.failure),
  );

  DamageLoaded withReview(DamageFinding reviewed) {
    final comparison = view.comparison;
    if (comparison == null) {
      return copyWith(clearFailure: true);
    }
    return copyWith(
      clearFailure: true,
      view: DamageView(
        sessionId: view.sessionId,
        runs: view.runs,
        stale: view.stale,
        comparison: _withFinding(comparison, reviewed),
      ),
    );
  }

  static DamageComparison _withFinding(
    DamageComparison comparison,
    DamageFinding reviewed,
  ) => DamageComparison(
    id: comparison.id,
    runNumber: comparison.runNumber,
    status: comparison.status,
    overall: comparison.overall,
    summary: comparison.summary,
    quality: comparison.quality,
    model: comparison.model,
    entryPhotoCount: comparison.entryPhotoCount,
    exitPhotoCount: comparison.exitPhotoCount,
    errorCode: comparison.errorCode,
    createdAt: comparison.createdAt,
    completedAt: comparison.completedAt,
    findings: [
      for (final finding in comparison.findings)
        finding.id == reviewed.id
            ? finding.copyWith(
                reviewStatus: reviewed.reviewStatus,
                reviewNote: reviewed.reviewNote,
              )
            : finding,
    ],
  );

  @override
  List<Object?> get props => [view, ai, running, failure];
}

class DamageComparisonCubit extends ResilientCubit<DamageState> {
  DamageComparisonCubit(this._repository, {required this.sessionId})
    : super(const DamageLoading());

  final DamageComparisonRepository _repository;
  final int sessionId;

  Future<void> load() async {
    emit(const DamageLoading());
    try {
      final ai = await _repository.status();
      final view = await _repository.load(sessionId);
      emit(
        ai.configured
            ? DamageLoaded(view: view, ai: ai)
            : const DamageNotConfigured(),
      );
    } on Failure catch (failure) {
      emit(DamageFailure(failure));
    }
  }

  Future<void> run() async {
    final current = state;
    if (current is! DamageLoaded || current.running || !current.ai.configured) {
      return;
    }
    emit(current.copyWith(running: true, clearFailure: true));
    try {
      final view = await _repository.run(sessionId: sessionId);
      emit(
        _latest(current)
            .copyWith(view: view, running: false, clearFailure: true),
      );
    } on Failure catch (failure) {
      emit(_latest(current).copyWith(running: false, failure: failure));
    }
  }

  Future<void> review(int findingId, FindingReview status, String note) async {
    final current = state;
    if (current is! DamageLoaded) {
      return;
    }
    if (status != FindingReview.open &&
        (note.trim().length < 3 || note.trim().length > 400)) {
      emit(
        current.copyWith(
          failure: const ValidationFailure(
            'InvalidDataError',
            'InvalidDataError',
          ),
        ),
      );
      return;
    }
    try {
      final updated = await _repository.review(
        findingId: findingId,
        status: status,
        note: note.trim(),
      );
      emit(_latest(current).withReview(updated));
    } on Failure catch (failure) {
      emit(_latest(current).copyWith(failure: failure));
    }
  }

  /// A run and a review can overlap: each one builds on what is on screen.
  DamageLoaded _latest(DamageLoaded captured) {
    final latest = state;
    return latest is DamageLoaded ? latest : captured;
  }
}
