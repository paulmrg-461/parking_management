import 'package:equatable/equatable.dart';

import '../../../../core/error/failure.dart';

enum PinCheckStatus {
  /// The PIN belongs to the signed-in user.
  valid,

  /// Wrong PIN: counts as a failed unlock attempt.
  invalid,

  /// Could not be checked (offline with no local verifier, rate limited…):
  /// never counts as an attempt.
  unavailable,
}

/// Outcome of re-checking the PIN of the signed-in user (lock screen). It is
/// a value, not an auth state: unlocking never touches the global session.
class PinCheck extends Equatable {
  const PinCheck._(this.status, [this.failure]);

  static const valid = PinCheck._(PinCheckStatus.valid);
  static const invalid = PinCheck._(PinCheckStatus.invalid);

  const PinCheck.unavailable(Failure failure)
    : this._(PinCheckStatus.unavailable, failure);

  final PinCheckStatus status;

  /// Why the check was [PinCheckStatus.unavailable].
  final Failure? failure;

  @override
  List<Object?> get props => [status, failure];
}
