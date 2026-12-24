import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/state/resilient_cubit.dart';
import '../../../core/state/single_flight.dart';
import '../../../core/state/submission.dart';
import '../../public_booking/domain/entities/public_booking.dart';
import '../domain/entities/waitlist_entry.dart';
import '../domain/entities/waitlist_settings.dart';
import '../domain/repositories/waitlist_repository.dart';

sealed class WaitlistState extends Equatable {
  const WaitlistState();

  @override
  List<Object?> get props => const [];
}

final class WaitlistInitial extends WaitlistState {
  const WaitlistInitial();
}

final class WaitlistLoading extends WaitlistState {
  const WaitlistLoading();
}

final class WaitlistLoaded extends WaitlistState {
  const WaitlistLoaded(
    this.entries, {
    this.submission = const SubmissionIdle(),
    this.settings,
  });

  final List<WaitlistEntry> entries;

  /// Action status kept apart from the list: a failing "give the space" never
  /// wipes the rows.
  final Submission submission;
  final WaitlistSettings? settings;

  bool get isEmpty => entries.isEmpty;

  WaitlistLoaded copyWith({
    List<WaitlistEntry>? entries,
    Submission? submission,
    WaitlistSettings? settings,
  }) => WaitlistLoaded(
    entries ?? this.entries,
    submission: submission ?? this.submission,
    settings: settings ?? this.settings,
  );

  WaitlistLoaded without(int id) => copyWith(
    entries: [
      for (final entry in entries)
        if (entry.id != id) entry,
    ],
  );

  @override
  List<Object?> get props => [entries, submission, settings];
}

final class WaitlistFailure extends WaitlistState {
  const WaitlistFailure(this.message, {this.failure});

  WaitlistFailure.of(Failure failure) : this(failure.message, failure: failure);

  final String message;
  final Failure? failure;

  @override
  List<Object?> get props => [message, failure?.code];
}

/// Desk side of the queue: list, give the space, remove, settings.
class WaitlistCubit extends ResilientCubit<WaitlistState>
    with SingleFlight<WaitlistState> {
  WaitlistCubit(this._repository) : super(const WaitlistInitial());

  final WaitlistRepository _repository;

  /// Latest list request: older answers are dropped.
  int _listToken = 0;

  Future<void> load() async {
    final token = ++_listToken;
    emit(const WaitlistLoading());
    try {
      final settings = await _repository.loadSettings();
      final entries = await _repository.list();
      if (token == _listToken) {
        emit(WaitlistLoaded(entries, settings: settings));
      }
    } on Failure catch (failure) {
      if (token == _listToken) {
        emit(WaitlistFailure.of(failure));
      }
    }
  }

  /// Gives the offered space to the customer; the board reloads after.
  Future<PublicReservation?> claim(int id) => _once(
    () =>
        _submit(() => _repository.claim(id), (loaded, _) => loaded.without(id)),
  );

  Future<void> remove(int id) => _once(
    () => _submit<int>(() async {
      await _repository.remove(id);
      return id;
    }, (loaded, id) => loaded.without(id)),
  );

  /// Not single flight: it is an absolute write, and dropping it would let
  /// the dialog confirm settings that were never sent.
  Future<void> saveSettings(WaitlistSettings settings) async {
    final saved = await _submit(
      () => _repository.saveSettings(settings),
      (loaded, saved) => loaded.copyWith(settings: saved),
    );
    if (saved != null) {
      await _refresh();
    }
  }

  Future<T?> _once<T extends Object>(Future<T?> Function() submit) async {
    final result = await singleFlight(submit);
    if (result != null) {
      await _refresh();
    }
    return result;
  }

  /// Runs [write] with the list on screen and reports the outcome as soon as
  /// it is committed ([apply] reflects its answer). The refresh is best
  /// effort: its failure never hides a space that was already given.
  Future<T?> _submit<T extends Object>(
    Future<T> Function() write,
    WaitlistLoaded Function(WaitlistLoaded loaded, T result) apply,
  ) async {
    final shown = state;
    final current = shown is WaitlistLoaded ? shown : const WaitlistLoaded([]);
    emit(current.copyWith(submission: const SubmissionInProgress()));
    final T result;
    try {
      result = await write();
    } on Failure catch (failure) {
      emit(
        latestOr(current).copyWith(submission: SubmissionFailed.of(failure)),
      );
      return null;
    }
    emit(
      apply(
        latestOr(current),
        result,
      ).copyWith(submission: SubmissionSucceeded<T>(result)),
    );
    return result;
  }

  Future<void> _refresh() async {
    final token = ++_listToken;
    try {
      final entries = await _repository.list();
      final settings = await _repository.loadSettings();
      final latest = state;
      if (token == _listToken && latest is WaitlistLoaded) {
        emit(latest.copyWith(entries: entries, settings: settings));
      }
    } on Failure {
      // Keep the queue on screen; the next load refreshes it.
    }
  }
}
