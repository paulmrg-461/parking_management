import '../error/failure.dart';
import '../money/money.dart';
import '../../l10n/app_localizations.dart';

/// Must match the text `mapSupabaseError` uses for a 403 without a `code`.
const _forbiddenDetail = 'Forbidden';

/// Localizes a [Failure] for the UI: known `code`s (backend `DomainError`
/// class names or [ClientFailureCodes]) get a Spanish/English text; unknown
/// ones fall back by failure type, and validation failures without a known
/// code show the backend `detail` as-is.
extension FailureMessages on AppLocalizations {
  String failure(Failure failure) =>
      _rateLimited(failure) ??
      _cashLimit(failure) ??
      _byCode(failure.code) ??
      _byType(failure);

  /// [failure] when present, else the raw [message] (legacy states).
  String errorText(String message, Failure? failure) =>
      failure == null ? message : this.failure(failure);

  /// [failure] for pages without a login (booking, waitlist, evidence payment,
  /// renewal, merchant, feedback). A rejected token there is ours to fix: the
  /// visitor has neither a session that expired nor a PIN that was wrong.
  String publicFailure(Failure failure) =>
      failure is AuthenticationFailure || failure.code == 'InvalidTokenError'
      ? errorServer
      : this.failure(failure);

  /// [errorText] for the same pages.
  String publicErrorText(String message, Failure? failure) =>
      failure == null ? message : publicFailure(failure);

  String? _rateLimited(Failure failure) {
    if (failure is! RateLimitedFailure) {
      return null;
    }
    final retry = failure.retryAfter;
    if (retry == null) {
      return errorTooManyAttempts;
    }
    final minutes = (retry.inSeconds / 60).ceil();
    return errorRateLimited(minutes < 1 ? 1 : minutes);
  }

  String? _cashLimit(Failure failure) => failure is WithdrawalExceedsCashFailure
      ? errorWithdrawalExceedsCash(Money.format(failure.available))
      : null;

  String? _byCode(String? code) => switch (code) {
    null => null,
    'InvalidCredentialsError' => errorAuth,
    'VersionConflictError' => errorVersionConflict,
    'ConflictPendingError' => errorConflictPending,
    'VersionRequiredError' => errorVersionRequired,
    'MinVersionRequiredError' => errorMinVersionRequired,
    'InvalidTokenError' => errorSessionExpired,
    'AdminRequiredError' || 'PermissionDeniedError' => errorForbidden,
    'ExitMethodAdminError' => errorExitMethodAdmin,
    'PlatformAdminRequiredError' => errorPlatformAdminRequired,
    'VehicleNotFoundError' => errorVehicleNotFound,
    'CategoryNotFoundError' => errorCategoryNotFound,
    'CategoryFullError' => errorCategoryFull,
    'ParkingFullError' => errorParkingFull,
    'KeysFullError' => errorKeysFull,
    'ShiftAlreadyOpenError' => errorShiftAlreadyOpen,
    'NoOpenShiftError' => errorNoOpenShift,
    'ShiftNotFoundError' => errorShiftNotFound,
    'InvalidOpeningFloatError' => errorInvalidOpeningFloat,
    'InvalidCountedCashError' => errorInvalidCountedCash,
    'LostTicketReasonRequired' => lostTicketReasonRequired,
    'LostTicketPassMethodError' => errorLostTicketPassMethod,
    'InvalidEntryTimeError' => errorInvalidEntryTime,
    'StaleExitTimeError' => errorStaleExitTime,
    'EvidenceNotFoundError' => errorEvidenceNotFound,
    'EvidenceAlreadyUsedError' => errorEvidenceAlreadyUsed,
    'LastAdminError' => errorLastAdmin,
    'CannotDeleteSelfError' => errorCannotDeleteSelf,
    'PaymentNotFoundError' => errorPaymentNotFound,
    'PaymentAlreadyProcessedError' => errorPaymentAlreadyProcessed,
    'PassNotPaidError' => errorPassNotPaid,
    'PassReceiptUnavailableError' => errorPassReceiptUnavailable,
    'ShiftStillOpenError' => errorShiftStillOpen,
    'ShiftAdjustmentReasonRequired' => errorShiftAdjustReason,
    'InvalidCashMovementType' ||
    'InvalidCashMovementAmount' => errorInvalidCashMovement,
    'CashMovementReasonRequired' => errorCashMovementReason,
    'InvalidDiscountError' => errorInvalidDiscount,
    'DiscountReasonRequiredError' => errorDiscountReason,
    'TariffNotFoundError' => errorTariffNotFound,
    'UserNotFoundError' => errorUserNotFound,
    'MonthlyPassNotFoundError' => errorMonthlyPassNotFound,
    'SessionNotFoundError' => errorSessionNotFound,
    'MissingHourlyTariffError' => errorMissingHourlyTariff,
    'NotFoundError' => errorNotFound,
    'DuplicateOpenSessionError' => errorDuplicateOpenSession,
    'DuplicatePlateError' => errorDuplicatePlate,
    'DuplicateCategoryNameError' => errorDuplicateCategory,
    'DuplicateUsernameError' => errorDuplicateUsername,
    'SessionAlreadyClosedError' => errorSessionAlreadyClosed,
    'IdempotencyKeyInUseError' ||
    'IdempotencyKeyMismatchError' => errorIdempotency,
    'IdempotencyKeyReusedError' => errorIdempotencyReused,
    'ConflictError' => errorConflict,
    'VehicleNotRegisteredError' => errorVehicleNotRegistered,
    'InvalidPlateError' => errorInvalidPlate,
    'LprEventNotFoundError' => errorNotFound,
    'LprEventResolvedError' => gateEventResolved,
    'LprEventKindError' => gateEventKind,
    'LprSystemOperatorRequiredError' => gateNoSystemOperator,
    'BarrierReasonRequiredError' => errorBarrierReason,
    'BarrierOfflineError' => errorBarrierOffline,
    'BarrierBusyError' => errorBarrierBusy,
    'BarrierRateLimitedError' => errorBarrierRate,
    'BarrierCommandNotFoundError' => errorBarrierCommandNotFound,
    'SensorNotFoundError' => errorSensorNotFound,
    'SensorAlreadyMappedError' => errorSensorAlreadyMapped,
    'SpotHasSensorError' => errorSpotHasSensor,
    'MismatchNotFoundError' => errorMismatchNotFound,
    'MismatchResolvedError' => errorMismatchResolved,
    'ChannelLimitError' => errorChannelLimit,
    'VehicleBlacklistedError' => errorVehicleBlacklisted,
    'SpotCodeTakenError' => errorSpotCodeTaken,
    'SpotCellTakenError' => errorSpotCellTaken,
    'SpotTakenError' => errorSpotTaken,
    'SpotOutOfServiceError' => errorSpotOutOfService,
    'SpotOccupiedError' => errorSpotOccupied,
    'SpotGroupMismatchError' => errorSpotGroup,
    'InvalidSpotCodeError' ||
    'InvalidSpotGroupError' ||
    'InvalidSpotPositionError' => errorSpotCodeInvalid,
    'SpotNotFoundError' => errorSpotNotFound,
    'SpotCapacityReachedError' => errorSpotCapacityReached,
    'SpotCapacityRequiredError' => errorSpotCapacityRequired,
    'InvalidPhoneError' => errorInvalidPhone,
    'AnomalyNotFoundError' => errorAnomalyNotFound,
    'AnomalyAlreadyResolvedError' => errorAnomalyAlreadyResolved,
    'AnomalyNoteRequiredError' => errorAnomalyNoteRequired,
    'InvalidAnomalySettingError' => errorInvalidAnomalySetting,
    'InvalidAnomalyStatusError' => errorInvalidData,
    'FeedbackAlreadyError' => errorFeedbackAlready,
    'OnlinePaymentsDisabledError' => errorOnlinePaymentsDisabled,
    'OnlinePaymentsUnavailableError' => errorOnlinePaymentsUnavailable,
    'FiscalUnavailableError' => errorFiscalUnavailable,
    'CurrencyLockedError' => errorCurrencyLocked,
    'InvalidCountryError' => errorInvalidCountry,
    'InvalidCurrencyError' => errorInvalidCurrency,
    'InvalidTimezoneError' => errorInvalidTimezone,
    'NothingToPayError' => errorNothingToPay,
    'AmountTooLowError' => errorAmountTooLow,
    'PaymentsNotConfiguredError' => errorPaymentsNotConfigured,
    'PaymentThrottledError' => errorPaymentThrottled,
    'PaymentEventFailedError' => errorPaymentEventFailed,
    'InvalidLinkError' => errorInvalidLink,
    'PassRenewalNotFoundError' => errorPassRenewalNotFound,
    'PassRenewalPaidError' => errorPassRenewalPaid,
    'PassRenewalExpiredError' => errorPassRenewalExpired,
    'PassRenewalDisabledError' => errorPassRenewalDisabled,
    'MissingOwnerPhoneError' => errorMissingOwnerPhone,
    'PassAlreadyRenewedError' => errorPassAlreadyRenewed,
    'PassNotFoundError' => errorPassNotFound,
    'MerchantNotFoundError' => errorMerchantNotFound,
    'MerchantInactiveError' => errorMerchantInactive,
    'DuplicateMerchantError' => errorDuplicateMerchant,
    'MerchantInUseError' => errorMerchantInUse,
    'AlreadyValidatedError' => errorAlreadyValidated,
    'MerchantLimitError' => errorMerchantLimit,
    'MerchantCapError' => errorMerchantCap,
    'SessionNotEligibleError' => errorSessionNotEligible,
    'ValidationNotFoundError' => errorValidationNotFound,
    'ValidationNotRevocableError' => errorValidationNotRevocable,
    'RevokeReasonRequiredError' => errorRevokeReasonRequired,
    'InvalidPricingRuleError' => errorInvalidPricingRule,
    'DuplicatePricingRuleError' => errorDuplicatePricingRule,
    'PricingRuleNotFoundError' => errorPricingRuleNotFound,
    'InvalidPricingSettingsError' => errorInvalidPricingSettings,
    'PricingSimulationTooLargeError' => errorPricingSimulationTooLarge,
    'LoyaltyDisabledError' => errorLoyaltyDisabled,
    'InvalidLoyaltySettingsError' => errorLoyaltySettings,
    'InvalidLoyaltyChoiceError' => errorLoyaltyChoice,
    'NoRewardAvailableError' => errorNoRewardAvailable,
    'LoyaltyReasonRequiredError' => errorLoyaltyReason,
    'LoyaltyAdjustRangeError' => errorLoyaltyAdjustRange,
    'LoyaltyAccountNotFoundError' => errorLoyaltyAccountNotFound,
    'FiscalNotEnabledError' => errorFiscalNotEnabled,
    'FiscalResolutionMissingError' => errorFiscalResolutionMissing,
    'FiscalResolutionExpiredError' => errorFiscalResolutionExpired,
    'FiscalResolutionExhaustedError' => errorFiscalResolutionExhausted,
    'FiscalSourceNotFoundError' => errorFiscalSourceNotFound,
    'FiscalSourceNotBillableError' => errorFiscalSourceNotBillable,
    'InvalidFiscalCustomerError' => errorInvalidFiscalCustomer,
    'FiscalCustomerLostError' => errorFiscalCustomerLost,
    'FiscalDocumentNotFoundError' => errorFiscalDocumentNotFound,
    'FiscalDocumentNotAcceptedError' => errorFiscalDocumentNotAccepted,
    'FiscalDocumentAlreadyCreditedError' => errorFiscalDocumentAlreadyCredited,
    'InvalidFiscalStatusError' => errorInvalidFiscalStatus,
    'FiscalSettingsIncompleteError' => errorFiscalSettingsIncomplete,
    'FiscalDocumentImmutableError' => errorFiscalDocumentImmutable,
    'AiBudgetExceededError' => errorAiBudget,
    'AiUnavailableError' => errorAiUnavailable,
    'AiBusyError' => errorAiUpstream,
    'AiTimeoutError' => errorAiTimeout,
    'AiUpstreamError' => errorAiUpstream,
    'AiRefusedError' => errorAiRefused,
    'AiAnswerInvalidError' => errorAiAnswerInvalid,
    'AiIterationLimitError' => errorAiLimit,
    'AiTokenLimitError' => errorAiLimit,
    'AiQuestionInvalidError' => errorAiQuestionInvalid,
    'InsufficientEvidenceError' => errorInsufficientEvidence,
    'ComparisonInProgressError' => errorComparisonInProgress,
    'ComparisonAlreadyExistsError' => errorComparisonExists,
    'EvidenceUnreadableError' => errorEvidenceUnreadable,
    'EvidenceLimitError' => errorEvidenceLimit,
    'FindingNotFoundError' => errorFindingNotFound,
    'ComparisonNotFoundError' => errorComparisonNotFound,
    'InvalidDeviceKindError' => errorInvalidDeviceKind,
    'InvalidDeviceNameError' => errorInvalidDeviceName,
    'DeviceNameTakenError' => errorDeviceNameTaken,
    'DeviceLimitReachedError' => errorDeviceLimit,
    'DeviceNotFoundError' => errorDeviceNotFound,
    'DeviceUnauthorizedError' => errorDeviceUnauthorized,
    'DeviceDisabledError' => errorDeviceDisabled,
    'DeviceClockSkewError' => errorDeviceClockSkew,
    'DeviceReplayError' => errorDeviceReplay,
    'DeviceRateLimitedError' => errorDeviceRateLimited,
    'WaitlistDisabledError' => errorWaitlistDisabled,
    'WaitlistNotNeededError' => errorWaitlistNotNeeded,
    'WaitlistExistsError' => errorWaitlistExists,
    'WaitlistLimitError' => errorWaitlistLimit,
    'WaitlistFullError' => errorWaitlistFull,
    'InvalidWaitWindowError' => errorWaitlistWindow,
    'WaitlistEntryNotFoundError' => errorWaitlistNotFound,
    'WaitlistNotOfferedError' => errorWaitlistNotOffered,
    'OfferNoLongerAvailableError' => errorOfferGone,
    'WhatsappDisabledError' => errorWhatsappDisabled,
    'InvalidPhotoError' => errorInvalidPhoto,
    'InvalidDataError' || 'InvalidUsername' => errorInvalidData,
    'InvalidPin' => pinInvalid,
    'PhotoTooLargeError' || 'PayloadTooLargeError' => errorPhotoTooLarge,
    'VideoTooLargeError' => errorVideoTooLarge,
    'InternalError' => errorServer,
    'InvalidTemplateError' => errorInvalidTemplate,
    'WhatsappRateLimitError' => errorWhatsappRateLimit,
    'UsernameTakenError' => errorUsernameTaken,
    'LotRequiredError' => errorLotRequired,
    'InvalidRoleError' => errorInvalidRole,
    'LotAccessDeniedError' => errorLotAccessDenied,
    'ReservationLimitError' => errorReservationLimit,
    'ReservationExistsError' => errorReservationExists,
    ClientFailureCodes.emptyPlate => errorEmptyPlate,
    ClientFailureCodes.ocrNoText => errorOcrNoText,
    ClientFailureCodes.scanUnavailable => errorScanUnavailable,
    ClientFailureCodes.cameraUnavailable => scanQrCameraError,
    ClientFailureCodes.tooManyPhotos => errorTooManyPhotos,
    ClientFailureCodes.pendingSyncCheckOut => errorPendingSyncCheckOut,
    ClientFailureCodes.missingPendingPhoto => errorMissingPendingPhoto,
    ClientFailureCodes.vehicleNotInLot => errorVehicleNotInLot,
    ClientFailureCodes.vehicleDeleteUnsupported => errorVehicleDelete,
    ClientFailureCodes.unexpected => errorUnknown,
    _ => null,
  };

  String _byType(Failure failure) => switch (failure) {
    ServerFailure() => errorServer,
    NetworkFailure() => errorNetwork,
    StorageFailure() => errorStorage,
    AuthenticationFailure(message: _forbiddenDetail) => errorForbidden,
    ValidationFailure(message: _forbiddenDetail) => errorForbidden,
    AuthenticationFailure() => errorAuth,
    _ when failure.message.isNotEmpty => failure.message,
    _ => errorUnknown,
  };
}
