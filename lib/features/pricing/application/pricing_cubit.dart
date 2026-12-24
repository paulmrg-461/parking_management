import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/state/resilient_cubit.dart';
import '../../../core/state/single_flight.dart';
import '../../../core/state/submission.dart';
import '../domain/entities/pricing_rule.dart';
import '../domain/entities/pricing_settings.dart';
import '../domain/repositories/pricing_repository.dart';

sealed class PricingState extends Equatable {
  const PricingState();

  @override
  List<Object?> get props => const [];
}

final class PricingInitial extends PricingState {
  const PricingInitial();
}

final class PricingLoading extends PricingState {
  const PricingLoading();
}

final class PricingLoaded extends PricingState {
  const PricingLoaded(
    this.rules,
    this.settings, {
    this.submission = const SubmissionIdle(),
  });

  final List<PricingRule> rules;
  final PricingSettings settings;
  final Submission submission;

  PricingLoaded copyWith({
    List<PricingRule>? rules,
    PricingSettings? settings,
    Submission? submission,
  }) => PricingLoaded(
    rules ?? this.rules,
    settings ?? this.settings,
    submission: submission ?? this.submission,
  );

  @override
  List<Object?> get props => [rules, settings, submission];
}

final class PricingFailure extends PricingState {
  const PricingFailure(this.failure);

  final Failure failure;

  @override
  List<Object?> get props => [failure.message, failure.code];
}

/// Rules + settings of the active lot.
class PricingCubit extends ResilientCubit<PricingState>
    with SingleFlight<PricingState> {
  PricingCubit(this._repository) : super(const PricingInitial());

  final PricingRepository _repository;

  /// Latest rules request: older answers are dropped.
  int _rulesToken = 0;

  Future<void> load() async {
    final token = ++_rulesToken;
    emit(const PricingLoading());
    try {
      final results = await Future.wait<Object>([
        _repository.listRules(),
        _repository.loadSettings(),
      ]);
      if (token != _rulesToken) {
        return;
      }
      emit(
        PricingLoaded(
          results[0] as List<PricingRule>,
          results[1] as PricingSettings,
        ),
      );
    } on Failure catch (failure) {
      if (token == _rulesToken) {
        emit(PricingFailure(failure));
      }
    }
  }

  Future<void> saveRule(PricingRuleDraft draft) => _submitRules(
    () => _repository.saveRule(draft),
    (loaded, saved) => loaded.copyWith(
      rules: [
        for (final rule in loaded.rules) rule.id == saved.id ? saved : rule,
        if (loaded.rules.every((rule) => rule.id != saved.id)) saved,
      ],
      submission: SubmissionSucceeded<PricingRule>(saved),
    ),
  );

  Future<void> toggleRule(PricingRule rule) =>
      saveRule(PricingRuleDraft.fromRule(rule).copyWithActive(!rule.active));

  Future<void> deleteRule(int id) => _submitRules(
    () => _repository.deleteRule(id),
    (loaded, _) => loaded.copyWith(
      rules: [
        for (final rule in loaded.rules)
          if (rule.id != id) rule,
      ],
      submission: const SubmissionSucceeded<Object?>(null),
    ),
  );

  Future<void> saveSettings(PricingSettings settings) => _submit(
    () => _repository.saveSettings(settings),
    (loaded, saved) => loaded.copyWith(
      settings: saved,
      submission: SubmissionSucceeded<PricingSettings>(saved),
    ),
  );

  Future<void> _submitRules<T>(
    Future<T> Function() write,
    PricingLoaded Function(PricingLoaded loaded, T result) apply,
  ) async {
    if (await _submit(write, apply)) {
      await _refresh();
    }
  }

  /// Runs one write at a time and reflects its answer with [apply] on the
  /// state that is on screen by then. Answers whether it was committed.
  Future<bool> _submit<T>(
    Future<T> Function() write,
    PricingLoaded Function(PricingLoaded loaded, T result) apply,
  ) async {
    final current = state;
    if (current is! PricingLoaded) {
      return false;
    }
    final committed = await singleFlight(() async {
      emit(current.copyWith(submission: const SubmissionInProgress()));
      try {
        final result = await write();
        emit(apply(latestOr(current), result));
        return true;
      } on Failure catch (failure) {
        emit(
          latestOr(current).copyWith(submission: SubmissionFailed.of(failure)),
        );
        return false;
      }
    });
    return committed ?? false;
  }

  Future<void> _refresh() async {
    final token = ++_rulesToken;
    try {
      final rules = await _repository.listRules();
      final latest = state;
      if (token == _rulesToken && latest is PricingLoaded) {
        emit(latest.copyWith(rules: rules));
      }
    } on Failure {
      // Keep the list already on screen.
    }
  }
}

extension on PricingRuleDraft {
  PricingRuleDraft copyWithActive(bool active) => PricingRuleDraft(
    id: id,
    name: name,
    priority: priority,
    group: group,
    minOccupancyPct: minOccupancyPct,
    maxOccupancyPct: maxOccupancyPct,
    weekdays: weekdays,
    fromMinute: fromMinute,
    toMinute: toMinute,
    multiplierBps: multiplierBps,
    surchargeAmount: surchargeAmount,
    active: active,
  );
}
