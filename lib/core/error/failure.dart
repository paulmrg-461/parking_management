import 'package:equatable/equatable.dart';

/// Base domain failure. [code] carries the backend's machine-readable error
/// code (`{"detail": ..., "code": ...}`) when present, for future i18n.
abstract class Failure extends Equatable {
  const Failure([this.message = '', this.code]);

  final String message;
  final String? code;

  @override
  List<Object?> get props => [message, code];
}

class StorageFailure extends Failure {
  const StorageFailure([
    super.message = 'Storage operation failed',
    super.code,
  ]);
}

class NetworkFailure extends Failure {
  const NetworkFailure([
    super.message = 'Network operation failed',
    super.code,
  ]);
}

class ValidationFailure extends Failure {
  const ValidationFailure([super.message = 'Validation failed', super.code]);
}

/// The server refused a withdrawal above the expected cash of the shift.
/// [available] is what can still leave the drawer, in minor units.
class WithdrawalExceedsCashFailure extends ValidationFailure {
  const WithdrawalExceedsCashFailure(this.available)
    : super(serverCode, serverCode);

  static const serverCode = 'WithdrawalExceedsCashError';

  final int available;

  @override
  List<Object?> get props => [...super.props, available];
}

class AuthenticationFailure extends Failure {
  const AuthenticationFailure([
    super.message = 'Authentication failed',
    super.code,
  ]);
}

/// The server was reached but could not complete the request right now
/// (5xx, 429, read/send timeout). Still a [NetworkFailure] so online-first
/// repositories fall back to their offline path, but the outbox retries it
/// with backoff instead of stopping the whole drain.
class ServerFailure extends NetworkFailure {
  const ServerFailure([
    super.message = 'Server temporarily unavailable',
    super.code,
  ]);
}

/// The row changed on the server since the version this edit was based on.
/// Carries the row the server has now (`null` when it was deleted) so the sync
/// layer can merge or ask the operator.
class VersionConflictFailure extends Failure {
  const VersionConflictFailure(
    this.serverRow, [
    String message = 'The record changed on the server',
  ]) : super(message, 'VersionConflictError');

  final Map<String, dynamic>? serverRow;

  @override
  List<Object?> get props => [...super.props, serverRow];
}

/// 429 Too Many Requests. [retryAfter] comes from the `Retry-After` header
/// (seconds) when the server sent a valid one.
class RateLimitedFailure extends ServerFailure {
  const RateLimitedFailure(String message, {this.retryAfter, String? code})
    : super(message, code);

  final Duration? retryAfter;

  @override
  List<Object?> get props => [...super.props, retryAfter];
}

/// Machine-readable codes for failures raised on the client (the backend
/// sends its own: the `DomainError` class name). Localized by
/// `FailureMessages` in presentation.
abstract final class ClientFailureCodes {
  static const emptyPlate = 'EmptyPlate';
  static const ocrNoText = 'OcrNoText';
  static const scanUnavailable = 'ScanUnavailable';

  /// No permission, or another app has the camera.
  static const cameraUnavailable = 'CameraUnavailableError';
  static const videoTooLarge = 'VideoTooLargeError';
  static const tooManyPhotos = 'TooManyPhotos';
  static const photoTooLarge = 'PhotoTooLargeError';
  static const pendingSyncCheckOut = 'PendingSyncCheckOut';
  static const missingPendingPhoto = 'MissingPendingPhoto';
  static const conflictPending = 'ConflictPendingError';

  /// The plate exists, but this lot has never served it.
  static const vehicleNotInLot = 'VehicleNotInLotError';

  /// A queued delete matched no row and its lot is unknown.
  static const deleteUnconfirmed = 'DeleteUnconfirmedError';

  /// Vehicles are shared between lots: they are never deleted.
  static const vehicleDeleteUnsupported = 'VehicleDeleteUnsupportedError';
  static const unexpected = 'UnexpectedError';
}
