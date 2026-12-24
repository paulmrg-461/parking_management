import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../../../core/error/failure.dart';
import '../../../core/state/resilient_cubit.dart';
import '../../../core/state/single_flight.dart';
import '../../../core/state/submission.dart';
import '../../check_in/domain/entities/parking_session.dart';
import '../domain/commands/confirm_lpr_entry.dart';
import '../domain/entities/lpr_event.dart';
import '../domain/repositories/lpr_repository.dart';

sealed class LprInboxState {
  const LprInboxState();
}

final class LprInboxLoading extends LprInboxState {
  const LprInboxLoading();
}

final class LprInboxFailure extends LprInboxState {
  const LprInboxFailure(this.failure);
  final Failure failure;
}

final class LprInboxEmpty extends LprInboxState {
  const LprInboxEmpty({this.submission = const SubmissionIdle()});
  final Submission submission;

  LprInboxEmpty withSubmission(Submission value) =>
      LprInboxEmpty(submission: value);
}

final class LprInboxLoaded extends LprInboxState {
  const LprInboxLoaded(this.events, {this.submission = const SubmissionIdle()});
  final List<LprEvent> events;
  final Submission submission;

  LprInboxLoaded withSubmission(Submission value) =>
      LprInboxLoaded(events, submission: value);
}

/// Pending reads for the gate. Polls every [pollInterval] while the page is
/// open; the timer is cancelled on [close] so a closed cubit never emits.
class LprInboxCubit extends ResilientCubit<LprInboxState>
    with SingleFlight<LprInboxState> {
  LprInboxCubit(this._repository) : super(const LprInboxLoading());

  static const pollInterval = Duration(seconds: 10);

  final LprRepository _repository;
  Timer? _timer;
  bool _polling = false;

  /// Latest list request: older answers are dropped.
  int _listToken = 0;

  @visibleForTesting
  bool get isPolling => _timer != null;

  Future<void> load() async {
    emit(const LprInboxLoading());
    await _fetch();
  }

  Future<void> confirm(ConfirmLprEntry command) => _submit<ParkingSession>(
    () => _repository.confirmEntry(command),
    eventId: command.eventId,
  );

  Future<void> dismiss(int eventId, {String? note}) async {
    if (state is! LprInboxLoaded) return;
    await _submit<void>(
      () => _repository.dismiss(eventId, note: note),
      eventId: eventId,
    );
  }

  /// Runs one write at a time and takes its card off the list as soon as it
  /// is committed; the refresh is best effort and never undoes the outcome.
  Future<void> _submit<T>(
    Future<T> Function() write, {
    required int eventId,
  }) async {
    final events = _eventsOf(state);
    if (events == null) return;
    final committed = await singleFlight(() async {
      emit(_stateOf(events, const SubmissionInProgress()));
      try {
        final result = await write();
        emit(
          _stateOf([
            for (final event in _eventsOf(state) ?? events)
              if (event.id != eventId) event,
          ], SubmissionSucceeded<T>(result)),
        );
        return true;
      } on Failure catch (failure) {
        emit(
          _stateOf(_eventsOf(state) ?? events, SubmissionFailed.of(failure)),
        );
        return false;
      }
    });
    if (committed ?? false) await _fetch(silent: true);
  }

  void startPolling() {
    _timer ??= Timer.periodic(pollInterval, (_) => _poll());
  }

  /// Polls never overlap: a slow answer must not be dropped by the next one.
  Future<void> _poll() async {
    if (_polling) return;
    _polling = true;
    try {
      await _fetch(silent: true);
    } finally {
      _polling = false;
    }
  }

  void stopPolling() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  Future<void> close() {
    stopPolling();
    return super.close();
  }

  /// A [silent] refresh keeps the running submission, and the cards on
  /// screen when it fails.
  Future<void> _fetch({bool silent = false}) async {
    final token = ++_listToken;
    try {
      final events = await _repository.listEvents();
      if (token == _listToken) emit(_stateOf(events, _submissionOf(state)));
    } on Failure catch (failure) {
      if (token == _listToken && !(silent && _eventsOf(state) != null)) {
        emit(LprInboxFailure(failure));
      }
    }
  }

  LprInboxState _stateOf(List<LprEvent> events, Submission submission) =>
      events.isEmpty
      ? LprInboxEmpty(submission: submission)
      : LprInboxLoaded(events, submission: submission);

  /// The cards on screen; `null` while there is no inbox to act on.
  List<LprEvent>? _eventsOf(LprInboxState value) => switch (value) {
    LprInboxLoaded(:final events) => events,
    LprInboxEmpty() => const [],
    _ => null,
  };

  Submission _submissionOf(LprInboxState value) => switch (value) {
    LprInboxLoaded(:final submission) => submission,
    LprInboxEmpty(:final submission) => submission,
    _ => const SubmissionIdle(),
  };
}
