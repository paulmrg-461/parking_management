import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../../../core/error/failure.dart';
import '../../../core/state/resilient_cubit.dart';
import '../../../core/state/single_flight.dart';
import '../../../core/state/submission.dart';
import '../../../core/sync/attempt_key.dart';
import '../../../core/sync/client_ref.dart';
import '../domain/commands/barrier_config_update.dart';
import '../domain/commands/open_barrier_request.dart';
import '../domain/entities/barrier.dart';
import '../domain/entities/barrier_command.dart';
import '../domain/repositories/barrier_repository.dart';

sealed class BarrierState {
  const BarrierState();
}

final class BarrierLoading extends BarrierState {
  const BarrierLoading();
}

final class BarrierFailure extends BarrierState {
  const BarrierFailure(this.failure);
  final Failure failure;
}

final class BarrierEmpty extends BarrierState {
  const BarrierEmpty({this.submission = const SubmissionIdle()});
  final Submission submission;

  BarrierEmpty withSubmission(Submission value) =>
      BarrierEmpty(submission: value);
}

final class BarrierLoaded extends BarrierState {
  const BarrierLoaded(
    this.barriers, {
    this.submission = const SubmissionIdle(),
    this.tracking,
  });

  final List<Barrier> barriers;
  final Submission submission;
  final BarrierCommand? tracking;

  BarrierLoaded copyWith({
    List<Barrier>? barriers,
    Submission? submission,
    BarrierCommand? tracking,
  }) => BarrierLoaded(
    barriers ?? this.barriers,
    submission: submission ?? this.submission,
    tracking: tracking ?? this.tracking,
  );
}

/// The barriers of the active lot: status, manual opening (with a reason and
/// a 1 s tracking poll for up to 40 s) and the admin configuration.
class BarrierCubit extends ResilientCubit<BarrierState>
    with SingleFlight<BarrierState> {
  BarrierCubit(this._repository, {this._newKey = newClientRef})
    : super(const BarrierLoading());

  static const pollInterval = Duration(seconds: 1);
  static const maxPolls = 40;

  final BarrierRepository _repository;
  final String Function() _newKey;

  /// Key of the opening in progress, per barrier. It is held until the
  /// operator learns the outcome, so a retry after a lost answer (or a lost
  /// track) finds the first command instead of opening again.
  final _openKeys = <int, AttemptKey>{};

  /// The openings behind [_openKeys] whose outcome is still unknown.
  final _unsettled = <int, OpenBarrierRequest>{};
  OpenBarrierRequest? _tracked;
  Timer? _timer;
  int _polls = 0;
  bool _polling = false;

  /// Latest list request: older answers are dropped.
  int _listToken = 0;

  @visibleForTesting
  bool get isTracking => _timer != null;

  Future<void> load() async {
    emit(const BarrierLoading());
    await _fetch();
  }

  /// Reason of the last opening of [deviceId] whose outcome is unknown: only
  /// the same reason is a retry of it.
  String? unconfirmedReason(int deviceId) => _unsettled[deviceId]?.reason;

  /// Never queued: a failed opening is only sent again by the operator. An
  /// answer that is already terminal is the replay of an earlier attempt.
  Future<void> openManually(OpenBarrierRequest request) async {
    late OpenBarrierRequest sent;
    var finished = false;
    final committed = await _submit(
      () => _repository.openManually(sent = _withKey(request)),
      (loaded, command) {
        finished = command.status.isTerminal;
        emit(
          loaded.copyWith(
            submission: const SubmissionSucceeded<void>(null),
            tracking: command,
          ),
        );
        _follow(command, sent);
      },
    );
    if (committed && finished) await _fetch(silent: true);
  }

  OpenBarrierRequest _withKey(OpenBarrierRequest request) {
    final reason = request.reason.trim();
    final key = _openKeys
        .putIfAbsent(request.deviceId, () => AttemptKey(_newKey))
        .keyFor(reason);
    return _unsettled[request.deviceId] = OpenBarrierRequest(
      deviceId: request.deviceId,
      reason: reason,
      idempotencyKey: key,
    );
  }

  /// The operator knows how [sent] ended: the same request is a new opening.
  void _settle(OpenBarrierRequest? sent) {
    if (sent == null) return;
    _openKeys[sent.deviceId]?.release(sent.idempotencyKey!);
    if (_unsettled[sent.deviceId] == sent) _unsettled.remove(sent.deviceId);
  }

  void _follow(BarrierCommand command, OpenBarrierRequest sent) {
    if (_tracked != sent) _settle(_tracked);
    _stopTracking();
    if (command.status.isTerminal) {
      _settle(sent);
    } else if (!isClosed) {
      _tracked = sent;
      _startTracking(command.id);
    }
  }

  Future<void> saveConfig(BarrierConfigUpdate update) async {
    final committed = await _submit(
      () => _repository.saveConfig(update),
      (loaded, saved) => emit(
        loaded.copyWith(
          barriers: [
            for (final barrier in loaded.barriers)
              barrier.deviceId == saved.deviceId ? saved : barrier,
          ],
          submission: const SubmissionSucceeded<void>(null),
        ),
      ),
    );
    if (committed) await _fetch(silent: true);
  }

  /// Runs one write at a time and hands its answer to [onCommitted] with the
  /// state that is on screen by then. Answers whether it was committed.
  Future<bool> _submit<T>(
    Future<T> Function() write,
    void Function(BarrierLoaded loaded, T result) onCommitted,
  ) async {
    final current = state;
    if (current is! BarrierLoaded) return false;
    final committed = await singleFlight(() async {
      emit(current.copyWith(submission: const SubmissionInProgress()));
      try {
        final result = await write();
        onCommitted(latestOr(current), result);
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

  Future<List<BarrierCommand>> history(int deviceId) =>
      _repository.history(deviceId: deviceId);

  void _startTracking(String commandId) {
    _polls = 0;
    _polling = false;
    _timer = Timer.periodic(pollInterval, (_) => _poll(commandId));
  }

  Future<void> _poll(String commandId) async {
    if (_polling) return;
    if (state is! BarrierLoaded) {
      _settle(_tracked);
      _stopTracking();
      return;
    }
    _polls += 1;
    if (_polls > maxPolls) {
      _stopTracking();
      return;
    }
    _polling = true;
    try {
      await _pollOnce(commandId);
    } finally {
      _polling = false;
    }
  }

  /// A late answer about a command that is no longer tracked is dropped.
  Future<void> _pollOnce(String commandId) async {
    final sent = _tracked;
    try {
      final command = await _repository.command(commandId);
      final current = state;
      if (!identical(_tracked, sent) || current is! BarrierLoaded) return;
      emit(current.copyWith(tracking: command));
      if (command.status.isTerminal) {
        _settle(sent);
        _stopTracking();
        await _fetch(silent: true);
      }
    } on Failure catch (failure) {
      final current = state;
      if (!identical(_tracked, sent) || current is! BarrierLoaded) return;
      _stopTracking();
      emit(current.copyWith(submission: SubmissionFailed.of(failure)));
    }
  }

  void _stopTracking() {
    _timer?.cancel();
    _timer = null;
    _tracked = null;
  }

  @override
  Future<void> close() {
    _stopTracking();
    return super.close();
  }

  /// A [silent] refresh only replaces the barriers: the running submission
  /// and the tracked command stay, and so does the list when it fails.
  Future<void> _fetch({bool silent = false}) async {
    final token = ++_listToken;
    try {
      final barriers = await _repository.list();
      if (token == _listToken) emit(_withBarriers(barriers));
    } on Failure catch (failure) {
      if (token == _listToken && !(silent && state is BarrierLoaded)) {
        emit(BarrierFailure(failure));
      }
    }
  }

  BarrierState _withBarriers(List<Barrier> barriers) {
    final latest = state;
    final shown = latest is BarrierLoaded ? latest : const BarrierLoaded([]);
    return barriers.isEmpty
        ? BarrierEmpty(submission: shown.submission)
        : shown.copyWith(barriers: barriers);
  }
}
