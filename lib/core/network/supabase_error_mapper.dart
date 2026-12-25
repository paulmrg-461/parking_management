import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

import '../error/failure.dart';

/// Backend `DomainError` class names raised by the SQL RPCs. The presentation
/// layer localizes them through `FailureMessages`.
const _domainCodes = {
  'AdminRequiredError',
  'PlatformAdminRequiredError',
  'AuthenticationError',
  'CategoryNotFoundError',
  'ConflictError',
  'DuplicateCategoryNameError',
  'DuplicateOpenSessionError',
  'DuplicatePlateError',
  'DuplicateUsernameError',
  'EvidenceAlreadyUsedError',
  'EvidenceNotFoundError',
  'FeedbackAlreadyError',
  'IdempotencyKeyReusedError',
  'InvalidBillingPeriodError',
  'InvalidEntryTimeError',
  'InvalidExitTimeError',
  'InvalidNameError',
  'InvalidReportRangeError',
  'InvalidTimezoneError',
  'InvalidTokenError',
  'LostTicketPassMethodError',
  'MissingHourlyTariffError',
  'OnlinePaymentsDisabledError',
  'NothingToPayError',
  'AmountTooLowError',
  'PaymentsNotConfiguredError',
  'PaymentThrottledError',
  'PassRenewalNotFoundError',
  'PassRenewalPaidError',
  'PassRenewalExpiredError',
  'PassRenewalDisabledError',
  'MissingOwnerPhoneError',
  'PassAlreadyRenewedError',
  'PassNotFoundError',
  'MerchantNotFoundError',
  'MerchantInactiveError',
  'DuplicateMerchantError',
  'MerchantInUseError',
  'AlreadyValidatedError',
  'MerchantLimitError',
  'MerchantCapError',
  'SessionNotEligibleError',
  'ValidationNotFoundError',
  'ValidationNotRevocableError',
  'RevokeReasonRequiredError',
  'InvalidPricingRuleError',
  'DuplicatePricingRuleError',
  'PricingRuleNotFoundError',
  'InvalidPricingSettingsError',
  'PricingSimulationTooLargeError',
  'PricingLockImmutableError',
  'LoyaltyDisabledError',
  'LprEventNotFoundError',
  'SensorNotFoundError',
  'SensorAlreadyMappedError',
  'SpotHasSensorError',
  'MismatchNotFoundError',
  'MismatchResolvedError',
  'ChannelLimitError',
  'LprEventResolvedError',
  'LprEventKindError',
  'LprSystemOperatorRequiredError',
  'InvalidPlateError',
  'BarrierReasonRequiredError',
  'BarrierOfflineError',
  'BarrierBusyError',
  'BarrierRateLimitedError',
  'BarrierCommandNotFoundError',
  'InvalidLoyaltySettingsError',
  'InvalidLoyaltyChoiceError',
  'NoRewardAvailableError',
  'LoyaltyReasonRequiredError',
  'LoyaltyAdjustRangeError',
  'LoyaltyAccountNotFoundError',
  'FiscalNotEnabledError',
  'FiscalResolutionMissingError',
  'FiscalResolutionExpiredError',
  'FiscalResolutionExhaustedError',
  'FiscalSourceNotFoundError',
  'FiscalSourceNotBillableError',
  'InvalidFiscalCustomerError',
  'FiscalDocumentNotFoundError',
  'FiscalDocumentNotAcceptedError',
  'FiscalDocumentAlreadyCreditedError',
  'InvalidFiscalStatusError',
  'FiscalSettingsIncompleteError',
  'FiscalDocumentImmutableError',
  'AiUnavailableError',
  'AiBudgetExceededError',
  'AiBusyError',
  'AiQuestionInvalidError',
  'AiTimeoutError',
  'AiUpstreamError',
  'AiRefusedError',
  'AiAnswerInvalidError',
  'AiIterationLimitError',
  'AiTokenLimitError',
  'AiFeatureUnknownError',
  'AiRequestNotFoundError',
  'InsufficientEvidenceError',
  'ComparisonInProgressError',
  'ComparisonAlreadyExistsError',
  'EvidenceUnreadableError',
  'EvidenceLimitError',
  'FindingNotFoundError',
  'ComparisonNotFoundError',
  'InvalidDeviceKindError',
  'InvalidDeviceNameError',
  'DeviceNameTakenError',
  'DeviceLimitReachedError',
  'DeviceNotFoundError',
  'DeviceUnauthorizedError',
  'DeviceDisabledError',
  'DeviceClockSkewError',
  'DeviceReplayError',
  'DeviceRateLimitedError',
  'PaymentEventFailedError',
  'InvalidLinkError',
  'SessionAlreadyClosedError',
  'SessionNotFoundError',
  'StaleExitTimeError',
  'UserNotFoundError',
  'LastAdminError',
  'CannotDeleteSelfError',
  'VehicleNotFoundError',
  'VehicleNotRegisteredError',
};

/// Maps Supabase client errors (PostgREST, Storage, Functions, Auth) to the
/// app's [Failure] hierarchy.
Failure mapSupabaseError(Object error) {
  // Already typed (e.g. a `VersionConflictFailure` raised by the versioned
  // write helpers): keep its identity so callers can park the conflict.
  if (error is Failure) {
    return error;
  }
  if (error is sb.PostgrestException) {
    return _postgrest(error);
  }
  // The token expired and could not be renewed for lack of a server. The
  // session is still good: this has to queue the write like any other cut.
  if (error is sb.AuthRetryableFetchException) {
    return error.statusCode == null
        ? const NetworkFailure('Unable to reach the server')
        : ServerFailure(error.message);
  }
  if (error is sb.AuthException) {
    final status = int.tryParse(error.statusCode ?? '');
    if (status == 429) {
      return RateLimitedFailure(error.message);
    }
    if (status != null && status >= 500) {
      return ServerFailure(error.message);
    }
    return AuthenticationFailure(error.message, error.code);
  }
  if (error is sb.StorageException) {
    return _status(error.statusCode, error.message) ??
        ServerFailure(error.message);
  }
  if (error is sb.FunctionException) {
    if (_isTokenRejectedByRouter(error)) {
      return _expiredSession;
    }
    final message = _functionMessage(error);
    return _status(error.status, message) ?? ValidationFailure(message);
  }
  if (error is ClientException ||
      error is TimeoutException ||
      error.runtimeType.toString().contains('SocketException')) {
    return const NetworkFailure('Unable to reach the server');
  }
  return ServerFailure(error.runtimeType.toString());
}

/// A token the server no longer accepts. Sign-in never gets here: a wrong PIN
/// comes from GoTrue and is mapped by the auth data source.
const _expiredSession = AuthenticationFailure(
  'Invalid credentials',
  'InvalidTokenError',
);

/// With `FUNCTIONS_VERIFY_JWT=true` the functions router (`functions/main`)
/// refuses a bad token before the function runs, with its own code names.
bool _isTokenRejectedByRouter(sb.FunctionException error) {
  final details = error.details;
  final code = details is Map ? details['code'] : null;
  return error.status == 401 &&
      code is String &&
      code.startsWith('UNAUTHORIZED_');
}

/// Whether a GoTrue session is present. Swapped in tests; defaults to `true`
/// when Supabase is not initialized so an RLS denial stays "forbidden".
@visibleForTesting
bool Function() hasAuthSession = _currentSessionExists;

bool _currentSessionExists() {
  try {
    return sb.Supabase.instance.client.auth.currentSession != null;
  } on Object {
    return true;
  }
}

/// Codes that mean "try again later". A queued write that meets one of them
/// must stay queued: the database restarts, the write is fine.
const _transientCodes = {
  '40001', // serialization failure
  '40P01', // deadlock
  '55P03', // lock not available
  '57014', // statement timeout
  '57P01', '57P02', '57P03', // shutting down, crashed, starting up
  '25006', // read-only: the server became a replica
  // PostgREST: no connection, bad connection, schema cache, pool timeout.
  'PGRST000', 'PGRST001', 'PGRST002', 'PGRST003',
};

/// SQLSTATE classes: connection lost, and out of disk, memory or connections.
const _transientClasses = {'08', '53'};

bool _isTransient(String? code) =>
    code != null &&
    (_transientCodes.contains(code) ||
        code.length == 5 && _transientClasses.contains(code.substring(0, 2)));

Failure _postgrest(sb.PostgrestException error) {
  final message = error.message;
  if (_isInvalidToken(error)) {
    return _expiredSession;
  }
  // Raised by `update_vehicle_details` (and any RPC that checks a version):
  // the repository parks the conflict, so keep the typed failure.
  if (message == 'VersionConflictError') {
    return const VersionConflictFailure(null);
  }
  final precise = _byHint(error);
  if (precise != null) {
    return precise;
  }
  if (_domainCodes.contains(message)) {
    return ValidationFailure(message, message);
  }
  return _transient(error) ?? _postgrestCode(error);
}

/// Newer rules raise a message that older apps already translate and name the
/// exact rule in the hint (0191, 0192, 0196).
Failure? _byHint(sb.PostgrestException error) {
  switch (error.hint) {
    case WithdrawalExceedsCashFailure.serverCode:
      final available = int.tryParse('${error.details}');
      return available == null ? null : WithdrawalExceedsCashFailure(available);
    case final hint? when _hintCodes.contains(hint):
      return ValidationFailure(hint, hint);
    default:
      return null;
  }
}

const _hintCodes = {'ExitMethodAdminError', 'ReservationExistsError'};

bool _isInvalidToken(sb.PostgrestException error) =>
    error.message == 'InvalidTokenError' || error.hint == 'InvalidTokenError';

Failure? _transient(sb.PostgrestException error) {
  if (_isHttp5xx(error.code) || _isTransient(error.code)) {
    return ServerFailure(error.message);
  }
  return null;
}

/// PostgREST falls back to the HTTP status as `code` when the body is not
/// JSON (gateway errors). SQLSTATEs are five characters, so only a
/// three-digit code is an HTTP status.
bool _isHttp5xx(String? code) {
  final status = code != null && code.length == 3 ? int.tryParse(code) : null;
  return status != null && status >= 500;
}

Failure _postgrestCode(sb.PostgrestException error) {
  final message = error.message;
  switch (error.code) {
    case '42501': // insufficient privilege / RLS denial
      return hasAuthSession()
          ? const ValidationFailure('Forbidden', 'PermissionDeniedError')
          : const AuthenticationFailure('Invalid credentials');
    case '23505': // unique_violation
      return ValidationFailure(
        message,
        message.contains('plate') ? 'DuplicatePlateError' : 'ConflictError',
      );
    case '23503': // foreign key violation
      return ValidationFailure(message, 'ConflictError');
    case '23514': // check constraint
      return ValidationFailure(message, 'InvalidDataError');
    case 'PGRST116': // 0 rows for .single()
      return const ValidationFailure('Not found', 'NotFoundError');
    case 'PGRST301' || 'PGRST303': // JWT expired / invalid claims
      return _expiredSession;
    case 'P0001':
      return ValidationFailure(message, message);
    default:
      return ValidationFailure(message);
  }
}

Failure? _status(Object? rawStatus, String message) {
  final status = rawStatus is int ? rawStatus : int.tryParse('$rawStatus');
  if (status == 401) {
    // Only an expired session is named; without a code it reads as a wrong PIN.
    return AuthenticationFailure(
      message,
      message == 'InvalidTokenError' ? message : null,
    );
  }
  if (status == 403) {
    return ValidationFailure(
      message,
      _domainCodes.contains(message) ? message : 'PermissionDeniedError',
    );
  }
  if (status == 429) {
    return RateLimitedFailure(message);
  }
  if (status != null && status >= 500) {
    return ServerFailure(message);
  }
  if (status == 400 || status == 404 || status == 409 || status == 422) {
    return ValidationFailure(
      message,
      _domainCodes.contains(message) ? message : null,
    );
  }
  return null;
}

String _functionMessage(sb.FunctionException error) {
  final details = error.details;
  if (details is Map && details['message'] is String) {
    return details['message'] as String;
  }
  if (details is String && details.isNotEmpty) {
    return details;
  }
  return 'Function failed';
}
