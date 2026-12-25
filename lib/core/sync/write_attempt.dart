import 'package:equatable/equatable.dart';

/// One write the operator confirmed: its idempotency key and the lot it was
/// made in, both fixed BEFORE the first request. A retry or a queued replay
/// carries the same values, whatever lot is active by then.
class WriteAttempt extends Equatable {
  const WriteAttempt({required this.clientRef, required this.lotId});

  final String clientRef;

  /// Null only when no lot is active; the server then rejects the write.
  final int? lotId;

  @override
  List<Object?> get props => [clientRef, lotId];
}
