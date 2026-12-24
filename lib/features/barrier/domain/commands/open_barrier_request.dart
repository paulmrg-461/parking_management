import 'package:equatable/equatable.dart';

class OpenBarrierRequest extends Equatable {
  const OpenBarrierRequest({
    required this.deviceId,
    required this.reason,
    this.idempotencyKey,
  });

  final int deviceId;
  final String reason;

  /// Identifies one opening across its retries. The cubit sets it.
  final String? idempotencyKey;

  @override
  List<Object?> get props => [deviceId, reason, idempotencyKey];
}
