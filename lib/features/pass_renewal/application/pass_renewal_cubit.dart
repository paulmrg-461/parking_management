import 'dart:async';

import 'package:equatable/equatable.dart';

import '../../../core/error/failure.dart';
import '../../../core/state/resilient_cubit.dart';
import '../../../core/state/single_flight.dart';
import '../../../core/state/submission.dart';
import '../domain/entities/pass_renewal_checkout.dart';
import '../domain/entities/pass_renewal_offer.dart';
import '../domain/repositories/pass_renewal_repository.dart';

/// Four explicit states for the public renewal page.
sealed class PassRenewalState extends Equatable {
  const PassRenewalState();

  @override
  List<Object?> get props => const [];
}

final class PassRenewalInitial extends PassRenewalState {
  const PassRenewalInitial();
}

final class PassRenewalLoading extends PassRenewalState {
  const PassRenewalLoading();
}

/// Unknown token, expired offer or a paid one already consumed.
final class PassRenewalUnavailable extends PassRenewalState {
  const PassRenewalUnavailable();
}

final class PassRenewalReady extends PassRenewalState {
  const PassRenewalReady(
    this.offer, {
    this.submission = const SubmissionIdle(),
  });

  final PassRenewalOffer offer;
  final Submission submission;

  PassRenewalReady copyWith({
    PassRenewalOffer? offer,
    Submission? submission,
  }) => PassRenewalReady(
    offer ?? this.offer,
    submission: submission ?? this.submission,
  );

  @override
  List<Object?> get props => [offer, submission];
}

final class PassRenewalFailure extends PassRenewalState {
  const PassRenewalFailure(this.failure);

  final Failure failure;

  @override
  List<Object?> get props => [failure.message, failure.code];
}

/// Drives the token-keyed renewal page: load, start the payment and poll until
/// the webhook marks the offer as paid.
class PassRenewalCubit extends ResilientCubit<PassRenewalState>
    with SingleFlight<PassRenewalState> {
  PassRenewalCubit(
    this._repository, {
    this.pollInterval = const Duration(seconds: 3),
    this.maxPolling = const Duration(seconds: 180),
  }) : super(const PassRenewalInitial());

  final PassRenewalRepository _repository;

  /// Test seam: production values are 3 s and 180 s.
  final Duration pollInterval;
  final Duration maxPolling;

  Timer? _timer;
  Duration _elapsed = Duration.zero;
  String? _trackedToken;

  Future<void> load(String token) async {
    emit(const PassRenewalLoading());
    try {
      final offer = await _repository.load(token);
      emit(
        offer == null
            ? const PassRenewalUnavailable()
            : PassRenewalReady(offer),
      );
    } on Failure catch (failure) {
      emit(PassRenewalFailure(failure));
    }
  }

  /// Starts the gateway checkout and returns the URL through
  /// `SubmissionSucceeded<PassRenewalCheckout>`.
  Future<void> pay(String token) async {
    final current = state;
    if (current is! PassRenewalReady) {
      return;
    }
    await singleFlight(() async {
      emit(current.copyWith(submission: const SubmissionInProgress()));
      try {
        final checkout = await _repository.startPayment(token);
        _emitSubmission(SubmissionSucceeded<PassRenewalCheckout>(checkout));
      } on Failure catch (failure) {
        _emitSubmission(SubmissionFailed.of(failure));
      }
    });
  }

  /// Keeps the offer that a poll brought while the payment was starting.
  void _emitSubmission(Submission submission) {
    final latest = state;
    if (latest is PassRenewalReady) {
      emit(latest.copyWith(submission: submission));
    }
  }

  /// Polls the offer until it is paid. Safe to call twice: the previous timer
  /// is cancelled first.
  void track(String token) {
    _cancel();
    _trackedToken = token;
    _elapsed = Duration.zero;
    unawaited(_poll(token));
    _timer = Timer.periodic(pollInterval, (_) {
      _elapsed += pollInterval;
      if (_elapsed > maxPolling) {
        _cancel();
        return;
      }
      unawaited(_poll(token));
    });
  }

  Future<void> _poll(String token) async {
    if (_trackedToken != token) {
      return;
    }
    try {
      final offer = await _repository.load(token);
      if (_trackedToken != token) {
        return;
      }
      final current = state;
      if (offer == null) {
        _cancel();
        if (current is PassRenewalReady) {
          emit(const PassRenewalUnavailable());
        }
        return;
      }
      if (current is PassRenewalReady) {
        emit(current.copyWith(offer: offer));
        if (offer.status.isPaid) {
          _finishTracking();
        }
        return;
      }
      if (current is PassRenewalUnavailable && offer.status.isPaid) {
        emit(PassRenewalReady(offer));
        _finishTracking();
      }
    } on Failure {
      // Best effort: the next tick retries; the page keeps the last state.
    }
  }

  /// Paid is final: a slower poll must not show the offer as open again.
  void _finishTracking() {
    _cancel();
    _trackedToken = null;
  }

  void _cancel() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  Future<void> close() {
    _cancel();
    return super.close();
  }
}
