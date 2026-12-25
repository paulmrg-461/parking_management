// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Parking';

  @override
  String get actionClose => 'Close';

  @override
  String activityCheckIn(String actor, String plate) {
    return '$actor registered the entry of $plate';
  }

  @override
  String activityCheckOut(String actor, String plate, String amount) {
    return '$actor registered the exit of $plate · Charge: $amount';
  }

  @override
  String activityCheckOutNoAmount(String actor, String plate) {
    return '$actor registered the exit of $plate';
  }

  @override
  String get actionCancel => 'Cancel';

  @override
  String get actionSave => 'Save';

  @override
  String get actionCreate => 'Create';

  @override
  String get actionDelete => 'Delete';

  @override
  String get actionRetry => 'Retry';

  @override
  String get actionUndo => 'Undo';

  @override
  String get actionDone => 'Done';

  @override
  String get actionLoadMore => 'Load more';

  @override
  String get actionConfirm => 'Confirm';

  @override
  String get actionEdit => 'Edit';

  @override
  String get themeMode => 'Appearance';

  @override
  String get themeSystem => 'System';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get actionLogout => 'Log out';

  @override
  String get loading => 'Loading';

  @override
  String get fieldRequired => 'Required field';

  @override
  String get notAvailable => '—';

  @override
  String get errorNetwork => 'Unable to reach the server';

  @override
  String get errorServer => 'Server temporarily unavailable. Try again shortly';

  @override
  String get errorAuth => 'Wrong username or PIN';

  @override
  String get errorForbidden => 'You are not allowed to do this';

  @override
  String get errorSessionExpired =>
      'Your session expired. Please sign in again';

  @override
  String get errorStorage => 'Could not save data on this device';

  @override
  String get evidenceGateTitle => 'Enter the plate to see the evidence';

  @override
  String get evidenceGateHint =>
      'The plate printed on the receipt is the access key.';

  @override
  String get evidenceUnlock => 'See evidence';

  @override
  String get policiesTitle => 'Policies and contract';

  @override
  String get bookingTitle => 'Reserve your space';

  @override
  String get bookingSubtitle =>
      'Pick your vehicle type and secure a spot in seconds.';

  @override
  String get bookingOnline => 'Online booking';

  @override
  String get bookingSectionAvailability => 'Availability now';

  @override
  String get bookingSectionHint => 'Live data from the parking lot';

  @override
  String get bookingRefresh => 'Refresh availability';

  @override
  String bookingAvailable(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count available',
      one: '1 available',
    );
    return '$_temp0';
  }

  @override
  String get bookingFull => 'Full';

  @override
  String get bookingUnlimited => 'No limit';

  @override
  String get bookingNoSpaceTitle => 'No space right now';

  @override
  String get bookingNoSpaceHint =>
      'The lot just filled up. Call us or try again in a few minutes.';

  @override
  String bookingFromPrice(String price) {
    return 'From $price/hour';
  }

  @override
  String get bookingPriceUndefined => 'Rate at the desk';

  @override
  String get bookingSelectCategory => 'Choose a vehicle type';

  @override
  String get bookingFormTitle => 'Your details';

  @override
  String get bookingPhone => 'Mobile phone';

  @override
  String get bookingPhoneHint => '300 000 0000';

  @override
  String get bookingName => 'Name';

  @override
  String get bookingDuration => 'How long do you need it?';

  @override
  String bookingDurationHours(int hours) {
    return '$hours h';
  }

  @override
  String get bookingSubmit => 'Reserve a space';

  @override
  String get bookingSubmitting => 'Reserving…';

  @override
  String get bookingLegal =>
      'By booking you accept the lot\'s policies and contract.';

  @override
  String get bookingPolicies => 'View policies';

  @override
  String get bookingSuccessTitle => 'Reservation confirmed!';

  @override
  String get bookingSuccessHint => 'Show this code when you arrive.';

  @override
  String get bookingCode => 'Reservation code';

  @override
  String get bookingPlateDetail => 'Plate';

  @override
  String get bookingCategoryDetail => 'Type';

  @override
  String get bookingUntil => 'Valid until';

  @override
  String get bookingAddress => 'Address';

  @override
  String get bookingAnother => 'Book another space';

  @override
  String get bookingLookupTitle => 'Already booked?';

  @override
  String get bookingLookupHint =>
      'Check or cancel with the code and the mobile you booked with.';

  @override
  String get bookingLookupCode => 'Code';

  @override
  String get bookingLookupPhone => 'Mobile phone';

  @override
  String get bookingLookupAction => 'Find my reservation';

  @override
  String get bookingLookupChecking => 'Looking…';

  @override
  String get bookingLookupInvalid =>
      'Enter the code and a valid mobile number.';

  @override
  String get bookingLookupNotFound =>
      'We could not find an active reservation with that code and mobile.';

  @override
  String bookingLookupFound(String plate) {
    return 'Reservation for $plate';
  }

  @override
  String get bookingCancel => 'Cancel reservation';

  @override
  String get bookingCancelTitle => 'Cancel your reservation?';

  @override
  String bookingCancelBody(String plate) {
    return 'The space held for $plate will be released. This cannot be undone.';
  }

  @override
  String get bookingCancelledTitle => 'Reservation cancelled';

  @override
  String get bookingCancelledHint =>
      'The space is available again. Thanks for letting us know.';

  @override
  String get bookingErrorNotFound =>
      'We could not find that reservation. Check the code or call the lot.';

  @override
  String get bookingCall => 'Call';

  @override
  String get bookingWhatsApp => 'WhatsApp';

  @override
  String bookingWhatsAppMessage(String lot) {
    return 'Hi, I have a reservation at $lot.';
  }

  @override
  String get bookingEmpty =>
      'No vehicle types configured. Please call the lot.';

  @override
  String get bookingFooter =>
      'Booking subject to availability. If you cannot make it, let us know.';

  @override
  String get bookingErrorFull =>
      'That vehicle type is full. Pick another or try later.';

  @override
  String get bookingErrorExists =>
      'You already have an active reservation for this plate.';

  @override
  String get bookingErrorLimit =>
      'You reached the reservation limit for this phone.';

  @override
  String get bookingErrorInside => 'This vehicle is already inside the lot.';

  @override
  String get bookingErrorWindow => 'The reservation time is not valid.';

  @override
  String get bookingErrorPhone =>
      'Enter a valid 10-digit mobile number (starts with 3).';

  @override
  String get bookingErrorName => 'Enter your name.';

  @override
  String get bookingErrorPlate => 'Enter a valid plate.';

  @override
  String get bookingErrorLot => 'We could not find this parking lot.';

  @override
  String get bookingCaptchaLabel => 'Security check';

  @override
  String get bookingCaptchaPending => 'Complete the security check to book.';

  @override
  String get bookingCaptchaExpired =>
      'The security check expired. Please complete it again.';

  @override
  String get bookingCaptchaFailed =>
      'We could not verify that you are a person. Please try again.';

  @override
  String get bookingCaptchaUnavailable =>
      'The security check is not available right now. Try again in a few minutes or call the parking lot.';

  @override
  String get bookingCaptchaRequired =>
      'This parking lot requires a security check to book online. Reload the page or call the parking lot.';

  @override
  String get bookingErrorThrottled =>
      'There are too many online bookings right now. Try again in a few minutes or call the parking lot.';

  @override
  String get policiesInvalid => 'We could not load this parking lot policies.';

  @override
  String get policiesEmpty =>
      'This parking lot has not published its policies yet.';

  @override
  String get policiesHelp =>
      'By parking the vehicle you accept these policies. Contact the lot if you have questions.';

  @override
  String get evidenceOpenPolicies =>
      'See the parking lot policies and contract';

  @override
  String get evidenceTitle => 'Vehicle evidence';

  @override
  String get evidenceInvalid =>
      'This link is not valid or the plate does not match.';

  @override
  String evidenceKey(String plate) {
    return 'Access key: $plate';
  }

  @override
  String evidenceEntry(String when) {
    return 'Entry: $when';
  }

  @override
  String get evidenceEmpty => 'This visit has no photos or videos.';

  @override
  String get evidenceNoPhotos => 'No photos.';

  @override
  String get publicEvidenceEntry => 'Entry photos';

  @override
  String get publicEvidenceExit => 'Exit photos';

  @override
  String evidencePhotos(int count) {
    return 'Photos ($count)';
  }

  @override
  String evidenceVideos(int count) {
    return 'Videos ($count)';
  }

  @override
  String get evidencePlayVideo => 'Play video';

  @override
  String get evidenceHelp =>
      'Share this link only with the vehicle owner. Evidence is deleted according to the parking lot retention.';

  @override
  String get errorUnknown => 'Something went wrong';

  @override
  String errorRateLimited(int minutes) {
    return 'Too many attempts. Try again in $minutes min';
  }

  @override
  String get errorTooManyAttempts => 'Too many attempts, try later';

  @override
  String get errorNotFound => 'Record not found';

  @override
  String get errorConflict => 'The operation conflicts with the current data';

  @override
  String get errorInvalidData => 'The submitted data is not valid';

  @override
  String get errorVehicleNotFound => 'Vehicle not found';

  @override
  String get errorCategoryNotFound => 'Category not found';

  @override
  String get errorTariffNotFound => 'Tariff not found';

  @override
  String get errorUserNotFound => 'User not found';

  @override
  String get errorMonthlyPassNotFound => 'Monthly pass not found';

  @override
  String get errorSessionNotFound => 'Session not found';

  @override
  String get errorMissingHourlyTariff =>
      'Hourly tariff not configured for this category';

  @override
  String get errorDuplicateOpenSession => 'This vehicle is already parked';

  @override
  String get errorDuplicatePlate => 'A vehicle with that plate already exists';

  @override
  String get errorVehicleNotInLot =>
      'That plate is already registered, but not in this lot. It will show here after its first check-in or reservation.';

  @override
  String get errorVehicleDelete =>
      'Vehicles are shared between lots and keep their history, so they cannot be deleted. Discard this change.';

  @override
  String get errorDuplicateCategory =>
      'A category with that name already exists';

  @override
  String get errorDuplicateUsername => 'That username already exists';

  @override
  String get errorLostTicketPassMethod =>
      'A lost ticket cannot be paid with a monthly pass; choose another payment method';

  @override
  String get errorInvalidEntryTime =>
      'The entry time is too old or in the future; check the date and time of the device and register the entry again';

  @override
  String get errorStaleExitTime =>
      'This exit was recorded offline more than 12 hours ago and cannot be synced; record it again';

  @override
  String get errorEvidenceNotFound =>
      'The evidence photos were not found; take them again';

  @override
  String get errorEvidenceAlreadyUsed =>
      'These evidence photos were already used by another entry; take them again';

  @override
  String get errorSessionAlreadyClosed => 'Session already closed';

  @override
  String get errorVehicleNotRegistered => 'New vehicle: pick a category';

  @override
  String get errorInvalidPlate => 'The plate is not valid';

  @override
  String get gateEventResolved => 'That event was already resolved';

  @override
  String get gateEventKind => 'That event is not an entry';

  @override
  String get gateNoSystemOperator =>
      'Set a system operator in the plate camera settings';

  @override
  String get errorInvalidPhoto => 'Photos must be JPEG or PNG images';

  @override
  String get errorPhotoTooLarge => 'Each photo must be 5 MB or smaller';

  @override
  String get errorTooManyPhotos => 'Too many photos for one check-in';

  @override
  String get errorAdminRequired => 'Admin required';

  @override
  String get errorPlatformAdminRequired =>
      'Only a platform administrator can do this';

  @override
  String get errorIdempotency => 'This operation was already sent';

  @override
  String get errorIdempotencyReused =>
      'This operation was already recorded with different data. Check the record before trying again';

  @override
  String get errorEmptyPlate => 'Enter the plate';

  @override
  String get errorOcrNoText => 'Could not read the plate from the photo';

  @override
  String get errorScanUnavailable => 'Plate scanning is not available here';

  @override
  String get errorPendingSyncCheckOut =>
      'This check-in is still waiting to sync; try again once online';

  @override
  String get errorMissingPendingPhoto => 'A queued evidence photo is missing';

  @override
  String get deferredLoadError => 'Could not load this section';

  @override
  String get offlineBanner =>
      'Offline. Changes are saved and will sync when you reconnect';

  @override
  String syncPendingTooltip(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes waiting to sync',
      one: '1 change waiting to sync',
    );
    return '$_temp0';
  }

  @override
  String syncPendingWithErrors(String base, int errors) {
    return '$base ($errors failed)';
  }

  @override
  String get syncSheetTitle => 'Unsynced changes';

  @override
  String get syncNow => 'Retry now';

  @override
  String syncConflicts(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count conflicts to resolve',
      one: '1 conflict to resolve',
    );
    return '$_temp0';
  }

  @override
  String get syncConflictTitle => 'Conflicting change';

  @override
  String get syncConflictHint =>
      'Someone else changed this record while you were editing it.';

  @override
  String get syncKeepMine => 'Keep my change';

  @override
  String get syncKeepTheirs => 'Keep the server\'s';

  @override
  String get conflictTitle => 'Resolve conflict';

  @override
  String get syncConflictSection => 'Need your decision';

  @override
  String get syncConflictTileSubtitle => 'Someone else changed this record.';

  @override
  String get conflictIntro =>
      'Your offline changes clash with someone else\'s changes.';

  @override
  String get conflictColumnBase => 'Before';

  @override
  String get conflictColumnMine => 'Mine';

  @override
  String get conflictColumnTheirs => 'Server';

  @override
  String conflictAutoMerged(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count non-clashing changes will apply on their own.',
      one: '1 non-clashing change will apply on its own.',
      zero: '',
    );
    return '$_temp0';
  }

  @override
  String get conflictPickEach => 'Pick a value for each field.';

  @override
  String get conflictApply => 'Apply selection';

  @override
  String get conflictDeletedTitle => 'Someone else deleted this record.';

  @override
  String get conflictDeletedBody =>
      'Your changes cannot be applied. You can accept the deletion and re-enter them if needed.';

  @override
  String get conflictAcceptDeletion => 'Accept the deletion';

  @override
  String get conflictEditedTitle =>
      'Someone else edited this record while you deleted it.';

  @override
  String get conflictKeepDelete => 'Delete anyway';

  @override
  String get conflictKeepRecord => 'Keep the record';

  @override
  String get conflictAgain =>
      'The record changed again. Review the current values.';

  @override
  String get conflictEmpty => 'No pending conflicts.';

  @override
  String get conflictNone => 'No value';

  @override
  String get cfYes => 'Yes';

  @override
  String get cfNo => 'No';

  @override
  String get waitlistJoinTitle => 'Waitlist';

  @override
  String get waitlistJoinHint =>
      'We are full. Leave your details and we will tell you when a space frees up.';

  @override
  String get waitlistJoinAction => 'Join the waitlist';

  @override
  String get waitlistWaitFor => 'I can wait until:';

  @override
  String get waitlistHoldFor => 'Hold the space for:';

  @override
  String waitlistHoldHours(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours hours',
      one: '1 hour',
    );
    return '$_temp0';
  }

  @override
  String get waitlistJoined => 'You are on the waitlist';

  @override
  String waitlistPosition(int position) {
    return 'Your turn: $position';
  }

  @override
  String waitlistCode(int code) {
    return 'Code $code';
  }

  @override
  String get waitlistKeepCode =>
      'Keep this code: you need it to claim or leave.';

  @override
  String get waitlistNotifyWhatsapp => 'We will notify you by WhatsApp.';

  @override
  String get waitlistNotifyScreen =>
      'Keep this page open or call us: we will tell you here.';

  @override
  String get waitlistOfferTitle => 'A space is free!';

  @override
  String waitlistOfferBody(String time) {
    return 'Claim it before $time.';
  }

  @override
  String get waitlistClaim => 'Claim my space';

  @override
  String get waitlistLeave => 'Leave the waitlist';

  @override
  String get waitlistLeft => 'You left the waitlist';

  @override
  String get waitlistExpiredTitle => 'Your offer expired';

  @override
  String get waitlistExpiredHint => 'You can join the waitlist again.';

  @override
  String waitlistWaitingCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count people waiting',
      one: '1 person waiting',
    );
    return '$_temp0';
  }

  @override
  String get waitlistLookupLabel => 'Waitlist code';

  @override
  String get waitlistDeskTitle => 'Waitlist';

  @override
  String get waitlistDeskEmptyTitle => 'Nobody on the waitlist';

  @override
  String get waitlistDeskEmptyHint =>
      'When the lot is full, web customers can join here.';

  @override
  String waitlistDeskOffered(String time) {
    return 'Offer until $time';
  }

  @override
  String get waitlistDeskCallCustomer => 'Call: automatic WhatsApp is off';

  @override
  String get waitlistDeskClaim => 'Give the space';

  @override
  String get waitlistDeskRemove => 'Remove from the waitlist';

  @override
  String waitlistDeskRemoveBody(String plate) {
    return '$plate will be removed and its offer released.';
  }

  @override
  String get waitlistSettingsTitle => 'Waitlist';

  @override
  String get waitlistSettingsEnabled => 'Enable public waitlist';

  @override
  String get waitlistSettingsClaimMinutes => 'Minutes to claim an offer';

  @override
  String get waitlistSettingsMaxEntries => 'Maximum people on the list';

  @override
  String get waitlistOfferChip => 'Offer';

  @override
  String get notifTypeWaitlist => 'Waitlist';

  @override
  String get errorWaitlistDisabled => 'The waitlist is not available.';

  @override
  String get errorWaitlistNotNeeded => 'There is space: you can book now.';

  @override
  String get errorWaitlistExists => 'That plate is already on the waitlist.';

  @override
  String get errorWaitlistLimit =>
      'This mobile already has two turns on the list.';

  @override
  String get errorWaitlistFull => 'The waitlist is full.';

  @override
  String get errorWaitlistWindow => 'Pick a valid waiting time.';

  @override
  String get errorWaitlistNotFound => 'We could not find that turn.';

  @override
  String get errorWaitlistNotOffered => 'There is no space for you yet.';

  @override
  String get errorOfferGone => 'The offer is no longer available.';

  @override
  String get reportWaitlistTitle => 'Waitlist';

  @override
  String get reportWaitlistJoined => 'Joined';

  @override
  String get reportWaitlistOffered => 'Offers';

  @override
  String get reportWaitlistClaimed => 'Claimed';

  @override
  String get homeForecastTitle => 'Occupancy forecast';

  @override
  String get homeForecastHint => 'Next 12 hours from past weeks';

  @override
  String homeForecastFullAt(String group, String time) {
    return '$group: expected to fill around $time';
  }

  @override
  String homeForecastFullNow(String group) {
    return '$group: already full';
  }

  @override
  String get homeForecastNotFull => 'Not expected to fill in the next 12 hours';

  @override
  String get homeForecastGroupCar => 'Cars';

  @override
  String get homeForecastGroupMoto => 'Motorcycles';

  @override
  String get homeForecastConfidenceHigh => 'High confidence';

  @override
  String get homeForecastConfidenceMedium => 'Medium confidence';

  @override
  String get homeForecastConfidenceLow => 'Low confidence';

  @override
  String homeForecastBarSemantics(int hour, int expected, int capacity) {
    return '$hour:00, $expected of $capacity expected';
  }

  @override
  String get homeForecastInsufficient => 'Still collecting history to forecast';

  @override
  String get homeForecastNoCapacity => 'Set the capacity to see the forecast';

  @override
  String get homeForecastDisabled => 'The forecast is turned off';

  @override
  String get homeForecastUnavailable => 'Forecast unavailable';

  @override
  String get reportsForecastTitle => 'Forecast accuracy';

  @override
  String get reportsForecastSubtitle =>
      'Mean error when replaying the forecast over recent weeks';

  @override
  String get reportsForecastRun => 'Compute accuracy';

  @override
  String reportsForecastMae(String value) {
    return 'Mean error: $value vehicles';
  }

  @override
  String reportsForecastPriorOnly(String value) {
    return 'History only: $value';
  }

  @override
  String reportsForecastBetter(int percent) {
    return '$percent% better with live data';
  }

  @override
  String reportsForecastLead(int hours, String value) {
    return 'At $hours h: $value';
  }

  @override
  String get reportsForecastEmpty => 'Not enough history yet';

  @override
  String get reportsForecastUnavailable => 'The accuracy could not be computed';

  @override
  String get publicForecastTitle => 'When does it fill up?';

  @override
  String publicForecastFullAt(String time) {
    return 'Usually fills up around $time';
  }

  @override
  String get publicForecastFullNow => 'Full right now';

  @override
  String get publicForecastNotFull => 'Usually not full in the coming hours';

  @override
  String get publicForecastGroupCar => 'Cars';

  @override
  String get publicForecastGroupMoto => 'Motorcycles';

  @override
  String get publicForecastLevelFree => 'Spaces free';

  @override
  String get publicForecastLevelBusy => 'Busy';

  @override
  String get publicForecastLevelFull => 'Full';

  @override
  String get publicForecastDisclaimer =>
      'Estimate based on previous days; it may vary.';

  @override
  String get navAnomalies => 'Anomalies';

  @override
  String get anomaliesTitle => 'Cash anomalies';

  @override
  String get anomaliesSettings => 'Thresholds';

  @override
  String anomaliesOpenCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count open',
      one: '1 open',
    );
    return '$_temp0';
  }

  @override
  String get anomaliesStatusOpen => 'Open';

  @override
  String get anomaliesStatusAcknowledged => 'Acknowledged';

  @override
  String get anomaliesStatusDismissed => 'Dismissed';

  @override
  String get anomaliesStatusAll => 'All';

  @override
  String get anomaliesClearFilters => 'Clear filters';

  @override
  String get anomaliesRuleLabel => 'Rule';

  @override
  String get anomaliesSeverityLabel => 'Severity';

  @override
  String get anomaliesSeverityLow => 'Low';

  @override
  String get anomaliesSeverityMedium => 'Medium';

  @override
  String get anomaliesSeverityHigh => 'High';

  @override
  String get anomalyRuleShiftShortage => 'Repeated shortages';

  @override
  String get anomalyRuleLostTicketRate => 'High lost-ticket rate';

  @override
  String get anomalyRulePostCloseAdjustment => 'Adjustment after close';

  @override
  String get anomalyRuleZeroCharge => 'Check-out with no charge';

  @override
  String get anomalyRuleShortLostTicket => 'Lost ticket on a short stay';

  @override
  String get anomalyRuleDiscountRate => 'Frequent discounts';

  @override
  String get anomalyRuleShiftOpenLong => 'Shift open too long';

  @override
  String get anomalyRuleSessionOpenLong => 'Vehicle inside for many days';

  @override
  String anomalyDescShiftShortage(int count, String amount) {
    return '$count short shifts, total $amount';
  }

  @override
  String anomalyDescLostTicketRate(String rate, String baseline) {
    return '$rate% lost tickets against $baseline% for the site';
  }

  @override
  String anomalyDescPostCloseAdjustment(String from, String to, String admin) {
    return 'Difference $from → $to adjusted by $admin';
  }

  @override
  String anomalyDescZeroCharge(String plate, String method) {
    return '$plate left with no charge ($method)';
  }

  @override
  String anomalyDescShortLostTicket(String plate, int minutes) {
    return '$plate: lost ticket after $minutes min';
  }

  @override
  String anomalyDescDiscountRate(int count, String share) {
    return '$count discounts ($share% of exits)';
  }

  @override
  String anomalyDescShiftOpenLong(int hours) {
    return 'Open for $hours h';
  }

  @override
  String anomalyDescSessionOpenLong(String plate, int days) {
    return '$plate has been inside for $days days';
  }

  @override
  String get anomalyAcknowledge => 'Acknowledge';

  @override
  String get anomalyDismiss => 'Dismiss';

  @override
  String get anomalyNoteLabel => 'Note';

  @override
  String get anomalyNoteRequired => 'Write a note of at least 3 characters';

  @override
  String get anomalyViewAudit => 'View audit trail';

  @override
  String get anomalyViewContext => 'View details';

  @override
  String get anomaliesEmptyTitle => 'All clear';

  @override
  String get anomaliesEmpty => 'No anomalies match these filters.';

  @override
  String get anomaliesSettingsEnabled => 'Detection enabled';

  @override
  String get anomaliesSettingsSaved => 'Thresholds saved';

  @override
  String get anomaliesSettingsWindowDays => 'Window (days)';

  @override
  String get anomaliesSettingsShortageMinAmount => 'Minimum shortage per shift';

  @override
  String get anomaliesSettingsShortageMinShifts => 'Short shifts to alert';

  @override
  String get anomaliesSettingsLostTicketMinClosed =>
      'Minimum exits per operator';

  @override
  String get anomaliesSettingsLostTicketMinRatePct =>
      'Minimum lost-ticket rate (%)';

  @override
  String get anomaliesSettingsLostTicketFactorPct =>
      'Times the site\'s rate (%)';

  @override
  String get anomaliesSettingsAdjustmentMinAmount =>
      'Minimum adjustment after close';

  @override
  String get anomaliesSettingsShortStayMinutes => 'Short stay (minutes)';

  @override
  String get anomaliesSettingsDiscountMinCount => 'Minimum discounts per admin';

  @override
  String get anomaliesSettingsDiscountSharePct => 'Discount share (%)';

  @override
  String get anomaliesSettingsShiftOpenHours => 'Hours for an open shift';

  @override
  String get anomaliesSettingsSessionOpenDays => 'Days for a vehicle inside';

  @override
  String get notifTypeCashAnomaly => 'Cash anomaly';

  @override
  String get errorAnomalyNotFound => 'We could not find that anomaly';

  @override
  String get errorAnomalyAlreadyResolved => 'That anomaly was already reviewed';

  @override
  String get errorAnomalyNoteRequired =>
      'Write a note of at least 3 characters';

  @override
  String get errorInvalidAnomalySetting => 'Check the threshold values';

  @override
  String syncQueued(int count) {
    return '$count queued, retried automatically.';
  }

  @override
  String get syncRetry => 'Retry change';

  @override
  String get syncLegacyOwnerUnknown =>
      'This change was queued before owners were tracked. Review it, then retry or discard it.';

  @override
  String get syncDeleteUnconfirmed =>
      'The record was not found in the current lot. If you deleted it in another lot, switch to that lot and retry. If it no longer exists, discard this change.';

  @override
  String get syncLotUnavailable =>
      'You no longer have access to the lot where this change was made. Ask for access and retry, or discard it.';

  @override
  String get syncDiscard => 'Discard change';

  @override
  String get syncUnknownError => 'Unknown error';

  @override
  String get entityVehicle => 'Vehicle';

  @override
  String get entityTariff => 'Tariff';

  @override
  String get entityCategory => 'Category';

  @override
  String get entityCheckIn => 'Check-in';

  @override
  String get entityCheckOut => 'Check-out';

  @override
  String get entitySettings => 'Settings';

  @override
  String get categoryFullHint => 'Full categories are disabled.';

  @override
  String get navLots => 'Sites';

  @override
  String lotMembersTitle(String name) {
    return 'Members of $name';
  }

  @override
  String get lotMembersEmpty => 'This site has no users';

  @override
  String get userInactive => 'inactive';

  @override
  String get lotsTitle => 'Parking sites';

  @override
  String get navAudit => 'Audit log';

  @override
  String get navDiagnostics => 'Diagnostics';

  @override
  String get diagnosticsTitle => 'Diagnostics';

  @override
  String get diagnosticsWhatsapp => 'WhatsApp';

  @override
  String get diagnosticsWhatsappPending => 'Queued';

  @override
  String get diagnosticsWhatsappFailedCount => 'Failed';

  @override
  String get diagnosticsWhatsappSent => 'Sent (24 h)';

  @override
  String get diagnosticsWhatsappEmpty => 'No WhatsApp messages in the period';

  @override
  String diagnosticsWhatsappAttempts(int count) {
    return '$count attempts';
  }

  @override
  String get diagnosticsSystem => 'System';

  @override
  String diagnosticsMigrations(int count) {
    return 'Applied migrations ($count)';
  }

  @override
  String diagnosticsLots(int active, int total) {
    return 'Active sites: $active of $total';
  }

  @override
  String get diagnosticsOpenSessions => 'Open sessions';

  @override
  String get diagnosticsStaleSessions => 'Sessions open +24 h';

  @override
  String get diagnosticsOpenShifts => 'Shifts open +12 h';

  @override
  String get diagnosticsPendingPayments => 'Pending pass payments';

  @override
  String get diagnosticsReservations => 'Active reservations';

  @override
  String get diagnosticsIdempotency => 'Idempotency keys';

  @override
  String get diagnosticsNotifications => 'Notifications';

  @override
  String get diagnosticsPendingPush => 'Pending push';

  @override
  String get diagnosticsDeadPush => 'Failed after 3 attempts';

  @override
  String get diagnosticsUnread => 'Unread / total';

  @override
  String get diagnosticsStorage => 'Storage';

  @override
  String diagnosticsErrors(int count) {
    return 'App errors ($count)';
  }

  @override
  String get diagnosticsErrorsEmpty => 'No errors reported in the last 7 days';

  @override
  String get diagnosticsErrorDetail => 'Error detail';

  @override
  String get auditExport => 'Export';

  @override
  String get auditExportPdf => 'Export PDF';

  @override
  String get auditExportCsv => 'Copy CSV';

  @override
  String get auditCopied => 'CSV copied to the clipboard';

  @override
  String get auditActor => 'Actor';

  @override
  String get auditAllActors => 'All';

  @override
  String get auditSearch => 'Search';

  @override
  String get auditSearchHint => 'Plate, user, table or value';

  @override
  String get auditTitle => 'Audit log';

  @override
  String get auditTable => 'Table';

  @override
  String get auditAllTables => 'All';

  @override
  String get auditFilterDates => 'Filter by date';

  @override
  String get auditEmpty => 'No changes recorded';

  @override
  String get auditChangesTitle => 'Changes';

  @override
  String get lotAdd => 'New site';

  @override
  String get lotCode => 'Code (2-10 letters/digits)';

  @override
  String get lotLabel => 'Site';

  @override
  String get lotName => 'Site name';

  @override
  String get lotAddress => 'Address (optional)';

  @override
  String get lotsEmpty => 'No sites yet';

  @override
  String lotMembers(int count) {
    return '$count users';
  }

  @override
  String get navReservations => 'Reservations';

  @override
  String get reservationsTitle => 'Capacity reservations';

  @override
  String get reservationAdd => 'New reservation';

  @override
  String get reservationCreated => 'Reservation created';

  @override
  String get reservationCancelled => 'Reservation cancelled';

  @override
  String get reservationsEmpty => 'No active reservations';

  @override
  String reservationExpiresIn(String duration) {
    return 'Expires in $duration';
  }

  @override
  String get reservationInGrace => 'Grace period';

  @override
  String get reservationQuick2h => '+2 h';

  @override
  String get reservationQuick4h => '+4 h';

  @override
  String get reservationEndOfDay => 'End of day';

  @override
  String reservationUntil(String when) {
    return 'Until $when';
  }

  @override
  String reservationUntilLabel(String when) {
    return 'Hold until $when';
  }

  @override
  String get reservationNotes => 'Notes (optional)';

  @override
  String get reservationCheckIn => 'Register entry';

  @override
  String get checkInHoldTitle => 'Active hold';

  @override
  String get reservationCancel => 'Cancel reservation';

  @override
  String get reservationCancelTitle => 'Cancel this reservation?';

  @override
  String reservationCancelBody(String plate) {
    return 'The slot held for $plate will be released.';
  }

  @override
  String get sidebarCollapse => 'Collapse menu';

  @override
  String get sidebarExpand => 'Expand menu';

  @override
  String get navGroupOperation => 'Operations';

  @override
  String get navGroupManagement => 'Management';

  @override
  String get navHome => 'Home';

  @override
  String get navCheckIn => 'Check-in';

  @override
  String get navCheckOut => 'Check-out';

  @override
  String get navVehicles => 'Vehicles';

  @override
  String get navTariffs => 'Tariffs';

  @override
  String get navCategories => 'Categories';

  @override
  String get navMonthlyPasses => 'Monthly passes';

  @override
  String get navUsers => 'Users';

  @override
  String get navReports => 'Reports';

  @override
  String get navSettings => 'Settings';

  @override
  String get navContact => 'Contact';

  @override
  String get navNotifications => 'Alerts';

  @override
  String get webPushTitle => 'Browser notifications';

  @override
  String get webPushSubtitle => 'Get alerts even when the tab is closed.';

  @override
  String get webPushDenied =>
      'The browser did not grant notification permission';

  @override
  String get notificationsTitle => 'Notifications';

  @override
  String get notificationsEmpty => 'No notifications yet';

  @override
  String get notificationsMarkAll => 'Mark all read';

  @override
  String get navRecords => 'Records';

  @override
  String get recordsTitle => 'Vehicle records';

  @override
  String recordsCount(int count) {
    return '$count records';
  }

  @override
  String recordsEmpty(String plate) {
    return 'No records for “$plate”';
  }

  @override
  String get recordsEmptyAll => 'No records at this site yet';

  @override
  String get recordsClearFilter => 'See all';

  @override
  String recordsOpenSince(String since, String duration) {
    return 'Inside since $since · $duration';
  }

  @override
  String recordsWindow(String duration, String entry, String exit) {
    return '$entry → $exit · $duration';
  }

  @override
  String get recordsRangeAll => 'All';

  @override
  String get recordsRangeToday => 'Today';

  @override
  String get recordsRangeWeek => '7 days';

  @override
  String get recordsRangeMonth => '30 days';

  @override
  String get recordsRangeTooltip => 'Date range';

  @override
  String get recordsExportCsv => 'Copy CSV';

  @override
  String get recordsExportPdf => 'Export PDF';

  @override
  String get recordsCsvCopied => 'CSV copied to the clipboard';

  @override
  String get recordsExportEmpty => 'No records to export';

  @override
  String recordsExportPartial(int count, int total) {
    return 'Exported the $count most recent of $total records. Pick a shorter date range to export them all.';
  }

  @override
  String get recordsEntry => 'Entry';

  @override
  String get recordsExit => 'Exit';

  @override
  String get recordsDuration => 'Duration';

  @override
  String get recordsAmount => 'Charge';

  @override
  String get recordsLoadMore => 'Load more';

  @override
  String get navHistory => 'History';

  @override
  String get homeShift => 'Shift / Cash';

  @override
  String get checkOutNoShift =>
      'No open shift: this payment will not be part of the cash reconciliation.';

  @override
  String get shiftUnavailable => 'Shift unavailable';

  @override
  String get shiftOffline =>
      'You need a connection to operate the cash drawer.';

  @override
  String get shiftHistoryFilter => 'Filter by date';

  @override
  String get shiftHistoryClearFilter => 'Clear filter';

  @override
  String get shiftHistoryEmpty => 'No shifts in the selected range';

  @override
  String get shiftCardSales => 'Card sales';

  @override
  String get shiftTransferSales => 'Transfer sales';

  @override
  String get shiftPassSales => 'Monthly passes';

  @override
  String get shiftSessionCount => 'Paid exits';

  @override
  String get shiftCashMovements => 'Cash movements';

  @override
  String get shiftReconciliation => 'Reconciliation';

  @override
  String get shiftNotesTitle => 'Notes';

  @override
  String get actionExportPdf => 'Export PDF';

  @override
  String get actionShare => 'Share';

  @override
  String get shiftTitle => 'Shift / Cash';

  @override
  String get shiftNoOpen => 'No open shift';

  @override
  String get shiftOpeningFloat => 'Opening float';

  @override
  String get shiftOpen => 'Open shift';

  @override
  String get shiftOpenTitle => 'Open shift';

  @override
  String get shiftOpenedDone => 'Shift opened successfully';

  @override
  String get shiftClosedDone => 'Shift closed successfully';

  @override
  String get shiftMovementDone => 'Cash movement recorded';

  @override
  String get shiftAdjustedDone => 'Shift close corrected';

  @override
  String shiftOpenedAt(String time) {
    return 'Opened: $time';
  }

  @override
  String get shiftSales => 'Sales';

  @override
  String get shiftCashSales => 'Cash sales';

  @override
  String get shiftWithdrawals => 'Withdrawals';

  @override
  String get shiftDeposits => 'Cash deposits';

  @override
  String get shiftDiscounts => 'Discounts';

  @override
  String get shiftPassPayments => 'Pass payments';

  @override
  String get shiftPassCash => 'Pass payments in cash';

  @override
  String get shiftExpectedCash => 'Expected cash';

  @override
  String get shiftSessions => 'Check-outs';

  @override
  String get shiftWithdraw => 'Withdraw cash';

  @override
  String get shiftDeposit => 'Deposit cash';

  @override
  String get shiftClose => 'Close shift';

  @override
  String get shiftPendingTitle => 'Some charges are not sent yet';

  @override
  String shiftPendingBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count charges are still to be sent',
      one: '1 charge is still to be sent',
    );
    return '$_temp0. If you close now, that money will not be in this shift and the count will not match. Wait until they are sent, or close it anyway.';
  }

  @override
  String get shiftDifferenceConfirmTitle => 'The cash count does not match';

  @override
  String shiftDifferenceConfirmBody(String amount) {
    return 'Difference of $amount against the expected cash. Close the shift anyway?';
  }

  @override
  String get shiftClosedTitle => 'Shift closed';

  @override
  String get cashCountTitle => 'Count cash';

  @override
  String cashCountUse(String amount) {
    return 'Use $amount';
  }

  @override
  String get shiftAdjust => 'Correct shift close';

  @override
  String get shiftCountedCash => 'Counted cash';

  @override
  String get shiftDifference => 'Difference';

  @override
  String get shiftNotes => 'Notes';

  @override
  String get shiftReason => 'Reason';

  @override
  String get shiftHistory => 'Recent shifts';

  @override
  String get errorShiftAlreadyOpen => 'You already have an open shift';

  @override
  String get errorNoOpenShift => 'There is no open shift';

  @override
  String get errorShiftNotFound => 'Shift not found';

  @override
  String get errorLastAdmin =>
      'This is the last active administrator of a site or of the system. First give that site another administrator, then repeat the change.';

  @override
  String get errorCannotDeleteSelf => 'You cannot delete your own account';

  @override
  String get errorPaymentNotFound => 'Payment not found';

  @override
  String get errorPaymentAlreadyProcessed =>
      'This payment was already processed';

  @override
  String get errorShiftStillOpen => 'The shift is still open';

  @override
  String get errorShiftAdjustReason => 'Enter the correction reason';

  @override
  String get errorInvalidOpeningFloat => 'The opening float is not valid';

  @override
  String get errorInvalidCountedCash => 'The counted cash is not valid';

  @override
  String get errorInvalidCashMovement => 'The cash movement is not valid';

  @override
  String get errorCashMovementReason => 'Enter the movement reason';

  @override
  String get errorInvalidDiscount => 'The discount is not valid';

  @override
  String get errorDiscountReason => 'Enter the discount reason';

  @override
  String get errorVehicleBlacklisted =>
      'This vehicle is blocked; an admin must unblock it';

  @override
  String get vehiclePhone => 'Customer phone';

  @override
  String get vehiclePhoneHint => '+57 300 111 2233';

  @override
  String get vehiclePhoneTitle => 'Notification phone';

  @override
  String get vehicleAddPhone => 'Add phone';

  @override
  String get vehicleEditPhone => 'Edit phone';

  @override
  String get vehicleOwner => 'Owner';

  @override
  String get vehicleOwnerNameOptional => 'Owner name (optional)';

  @override
  String get vehicleOwnerNameHint => 'e.g. Paul Realpe';

  @override
  String get vehicleOwnerTitle => 'Owner details';

  @override
  String get vehicleOwnerHint => 'Optional: useful for passes or left keys.';

  @override
  String get vehicleAddOwner => 'Add owner';

  @override
  String get vehicleEditOwner => 'Edit owner details';

  @override
  String get errorInvalidOwnerName =>
      'Enter the full name (2 to 120 characters)';

  @override
  String get vehicleSendWhatsapp => 'Send receipt via WhatsApp';

  @override
  String vehicleWhatsappReady(String plate) {
    return 'Hi, your vehicle $plate is ready for pickup.';
  }

  @override
  String get vehicleChargeAction => 'Charge at checkout';

  @override
  String vehicleEvidenceAction(int count) {
    return 'View evidence ($count)';
  }

  @override
  String sessionEvidenceTitle(String plate) {
    return 'Evidence for $plate';
  }

  @override
  String get sessionEvidenceEmpty => 'No photos or videos for this session';

  @override
  String sessionEvidencePhotoLabel(int index) {
    return 'Photo $index';
  }

  @override
  String sessionEvidenceVideoLabel(int seconds) {
    return 'Video of $seconds s';
  }

  @override
  String sessionEvidenceDurationShort(int seconds) {
    return '$seconds s';
  }

  @override
  String get sessionEvidenceOpenFailed => 'Could not open the evidence';

  @override
  String sessionEvidenceShort(int count) {
    return 'Evidence ($count)';
  }

  @override
  String get vehicleWhatsappReadyAction => 'Notify it is ready';

  @override
  String vehicleWhatsappReceipt(String plate) {
    return 'Hi, here is the receipt for plate $plate:';
  }

  @override
  String vehicleWhatsappHello(String plate) {
    return 'Hi, this is the parking lot writing about plate $plate.';
  }

  @override
  String get vehicleWhatsappThanks => 'Thanks for your visit!';

  @override
  String get errorInvalidPhone => 'Enter a valid phone (7 to 15 digits)';

  @override
  String get errorWhatsappUnavailable =>
      'WhatsApp could not be opened on this device';

  @override
  String get errorVersionConflict =>
      'Someone else changed this record. Review the conflict from the sync icon.';

  @override
  String get errorConflictPending =>
      'Resolve the pending conflict for this record first.';

  @override
  String get errorVersionRequired => 'Update the app to edit this record.';

  @override
  String get errorMinVersionRequired => 'Set the minimum app version first.';

  @override
  String get errorMapsUnavailable => 'Maps could not be opened on this device';

  @override
  String get bookingDirections => 'Directions';

  @override
  String get vehicleNotes => 'Vehicle notes';

  @override
  String get vehicleNotesHint => 'Scratches, incidents, agreements…';

  @override
  String get vehicleAddNotes => 'Add note';

  @override
  String get vehicleEditNotes => 'Edit note';

  @override
  String get vehicleBlacklist => 'Block vehicle';

  @override
  String get vehicleUnblock => 'Unblock';

  @override
  String get vehicleBlacklisted => 'Blocked';

  @override
  String get vehicleBlacklistTitle => 'Block this vehicle?';

  @override
  String vehicleBlacklistBody(String plate) {
    return '$plate will not be able to enter until an admin unblocks it.';
  }

  @override
  String get vehicleUnblockTitle => 'Unblock this vehicle?';

  @override
  String vehicleUnblockBody(String plate) {
    return '$plate will be able to enter the parking lot again.';
  }

  @override
  String get vehicleHistoryTitle => 'Vehicle history';

  @override
  String get vehicleHistoryAction => 'View history';

  @override
  String get setupTitle => 'First steps';

  @override
  String setupProgress(int done, int total) {
    return '$done of $total ready';
  }

  @override
  String get setupCategories => 'Vehicle categories';

  @override
  String get setupCategoriesHint => 'Cars, motorcycles and other types';

  @override
  String get setupTariffs => 'Tariffs';

  @override
  String get setupTariffsHint => 'Hourly, daily and night prices';

  @override
  String get setupCapacity => 'Spaces and capacity';

  @override
  String get setupCapacityHint => 'Capacity in Settings or a physical map';

  @override
  String get setupIdentity => 'Parking identity';

  @override
  String get setupIdentityHint => 'Address and phone for receipts and QR';

  @override
  String get vehicleHistoryPrompt =>
      'Search a plate to see its entries and exits';

  @override
  String get vehicleHistoryVisits => 'Visits';

  @override
  String get vehicleHistoryTotalSpent => 'Total paid';

  @override
  String get vehicleHistoryAllLots => 'All sites';

  @override
  String vehicleHistoryCurrentLotVisits(int count) {
    return 'At this site: $count';
  }

  @override
  String get actionReprintTicket => 'Reprint ticket';

  @override
  String get vehicleHistorySessions => 'Sessions';

  @override
  String get vehicleHistoryNoSessions => 'No sessions recorded';

  @override
  String vehicleHistoryDuration(String duration) {
    return 'Duration: $duration';
  }

  @override
  String get vehicleHistoryOpen => 'In progress';

  @override
  String get navMenu => 'Menu';

  @override
  String get navMenuTooltip => 'Open the menu';

  @override
  String get navMore => 'More';

  @override
  String get navMoreTooltip => 'More management sections';

  @override
  String get settingsDiscardTitle => 'Discard changes?';

  @override
  String get settingsDiscardBody => 'There are unsaved settings changes.';

  @override
  String get settingsDiscard => 'Discard';

  @override
  String get spotsCapacityHint =>
      'The map must have exactly the spots configured in Settings.';

  @override
  String spotsGroupCount(int drawn, int target) {
    return '$drawn of $target';
  }

  @override
  String spotsRemaining(int count) {
    return '$count more';
  }

  @override
  String spotsExcess(int count) {
    return '$count over';
  }

  @override
  String get errorSpotCapacityReached =>
      'All configured spots are already drawn';

  @override
  String get errorSpotCapacityRequired =>
      'The map cannot have fewer spots than configured; change the capacity in Settings first';

  @override
  String get spotsTitle => 'Parking map';

  @override
  String get spotsAdminOnly => 'Only an admin can edit the map';

  @override
  String get spotsAdd => 'Add spot';

  @override
  String get spotsHint => 'Drag a spot to move it · tap to edit';

  @override
  String get spotsEmpty => 'No spots yet. Add the first one to build the map.';

  @override
  String get spotsAddTitle => 'New spot';

  @override
  String get spotsCode => 'Code';

  @override
  String get spotsGroup => 'Group';

  @override
  String get spotsActive => 'Available';

  @override
  String get spotsActiveHint => 'Turn it off for maintenance';

  @override
  String get spotsReason => 'Maintenance reason (optional)';

  @override
  String get spotsReasonHint => 'E.g. oil leak, painting, broken glass';

  @override
  String get spotsReasonInvalid =>
      'Write at least 3 characters or leave it empty';

  @override
  String get spotsHistory => 'View history';

  @override
  String spotsHistoryTitle(String code) {
    return 'History of $code';
  }

  @override
  String get spotsHistoryEmpty => 'No status changes';

  @override
  String get spotsHistorySystem => 'System';

  @override
  String get spotsDelete => 'Delete spot';

  @override
  String get spotsDeleteTitle => 'Delete the spot?';

  @override
  String spotsDeleteBody(String code) {
    return 'Spot $code leaves the map. History is kept.';
  }

  @override
  String get spotsDragHere => 'Drop here';

  @override
  String get errorSpotCodeTaken => 'A spot with that code already exists';

  @override
  String get errorSpotCellTaken => 'That cell is already taken';

  @override
  String get errorSpotTaken => 'That spot is already taken';

  @override
  String get errorSpotOutOfService => 'That spot is out of service';

  @override
  String get errorSpotOccupied =>
      'A spot with a vehicle inside cannot be deleted';

  @override
  String get errorSpotGroup => 'The spot does not match the vehicle type';

  @override
  String get errorSpotCodeInvalid => 'Invalid code (A-Z, 0-9 and dash; max 16)';

  @override
  String get errorSpotNotFound => 'The spot does not exist';

  @override
  String get settingsSectionIdentity => 'Identity';

  @override
  String get settingsSectionSpaces => 'Spots and map';

  @override
  String get settingsSectionEvidence => 'Evidence';

  @override
  String get settingsSectionEmergency => 'Emergency';

  @override
  String get settingsPolicePhone => 'Nearest police quadrant';

  @override
  String get settingsPolicePhoneHint =>
      'Used by the emergency button. Leave it empty to call 123.';

  @override
  String get errorInvalidEmergencyPhone =>
      'Enter a valid number (3 to 15 digits)';

  @override
  String get settingsSectionPreferences => 'Preferences';

  @override
  String get settingsCurrency => 'Currency';

  @override
  String get settingsCurrencyHint =>
      'Amounts are stored in the currency minor unit (COP pesos, USD and BRL cents). It can only change while the site has no activity or tariffs.';

  @override
  String get currencyCop => 'Colombian peso (COP)';

  @override
  String get currencyUsd => 'US dollar (USD)';

  @override
  String get languageTooltip => 'Language';

  @override
  String get languageSystem => 'System';

  @override
  String get languageSpanish => 'Español';

  @override
  String get languageEnglish => 'English';

  @override
  String get settingsSectionLegal => 'Policies and contract';

  @override
  String get settingsLegalPolicy => 'Service policy and contract text';

  @override
  String get settingsLegalPolicyHint =>
      'Shown to the customer on the evidence page. The text supports tags for the name, address, schedule and phone.';

  @override
  String get settingsLegalReset => 'Restore template';

  @override
  String get settingsLegalResetDone => 'Template restored';

  @override
  String get settingsLegalPreview => 'Preview';

  @override
  String get settingsLegalPreviewTitle => 'Policy preview';

  @override
  String get settingsLegalEmpty =>
      'No text. Use the template or write your own policy.';

  @override
  String get settingsSectionMessaging => 'Messaging';

  @override
  String settingsOutOfServiceMapHint(int count) {
    return '$count bay(s) under maintenance · controlled on the map';
  }

  @override
  String get settingsOutOfServiceHint => 'Subtracted from the available spots';

  @override
  String get settingsTitle => 'Parking settings';

  @override
  String get settingsCarCapacity => 'Spaces for cars and pickups';

  @override
  String get settingsMotoCapacity => 'Spaces for motorcycles';

  @override
  String get settingsCarOutOfService => 'Cars out of service';

  @override
  String get settingsMotoOutOfService => 'Motorcycles out of service';

  @override
  String get settingsOutOfServiceTooMany =>
      'It cannot exceed the configured capacity';

  @override
  String capacityOutOfService(int count) {
    return '$count out of service';
  }

  @override
  String get slotMaintenance => 'Maintenance';

  @override
  String get slotMaintenanceShort => 'Maint.';

  @override
  String get settingsKeyCapacity => 'Maximum cars leaving keys';

  @override
  String get settingsReservationGrace => 'Reservation grace (min)';

  @override
  String get settingsReservationGraceHint =>
      'Minutes after expiry for a late customer; 0 disables it.';

  @override
  String get settingsCapacityHint => '0 = no limit';

  @override
  String get errorParkingFull => 'No spaces left for this vehicle type';

  @override
  String get errorKeysFull => 'The maximum of cars leaving keys was reached';

  @override
  String get settingsEvidenceRetention => 'Evidence retention (days)';

  @override
  String get settingsEvidenceRetentionHint =>
      '0 = keep forever. Older photos are deleted automatically.';

  @override
  String get settingsWhatsappAuto => 'Automated WhatsApp';

  @override
  String get settingsWhatsappAutoHint =>
      'Sends notices through the WhatsApp API (requires server credentials). When off, WhatsApp opens on the device.';

  @override
  String get whatsappQueued => 'Message queued for WhatsApp';

  @override
  String get errorWhatsappDisabled =>
      'Automated WhatsApp is disabled for this site';

  @override
  String get settingsName => 'Name';

  @override
  String get settingsAddress => 'Address';

  @override
  String get settingsSchedule => 'Schedule';

  @override
  String get settingsPhone => 'Phone';

  @override
  String get settingsWebsite => 'Website';

  @override
  String get settingsWhatsapp => 'WhatsApp number';

  @override
  String get settingsSaved => 'Settings saved';

  @override
  String get settingsUnsavedChanges => 'Unsaved changes';

  @override
  String get settingsCoverSection => 'Public page cover';

  @override
  String get settingsCoverHint =>
      'A wide photo of the lot is shown on the booking page.';

  @override
  String get settingsCoverConfigured =>
      'Cover set. You can replace it at any time.';

  @override
  String get settingsCoverPick => 'Choose cover';

  @override
  String get settingsLogoSection => 'Logo';

  @override
  String get settingsLogoPick => 'Choose logo';

  @override
  String get settingsWebsiteInvalid => 'Enter a valid URL';

  @override
  String get contactTitle => 'Contact';

  @override
  String get contactWhatsApp => 'WhatsApp';

  @override
  String get whatsappTooltip => 'Chat on WhatsApp';

  @override
  String get loginSubtitle => 'Sign in to continue';

  @override
  String get loginUsername => 'Username';

  @override
  String get loginPin => 'PIN';

  @override
  String get loginSubmit => 'Sign in';

  @override
  String get loginFailed => 'Login failed';

  @override
  String homeGreeting(String name) {
    return 'Hi, $name';
  }

  @override
  String get roleAdmin => 'Administrator';

  @override
  String get roleOperator => 'Operator';

  @override
  String get homeTodayEmpty => 'No activity yet today';

  @override
  String get homeToday => 'Today';

  @override
  String get homeTodayEntries => 'Entries';

  @override
  String get homeTodayExits => 'Exits';

  @override
  String get homeTodayCash => 'Cash';

  @override
  String get homeTodayPasses => 'Monthly passes';

  @override
  String get homeTrend => 'Trend';

  @override
  String get homeTrendHint => 'Last 7 days';

  @override
  String homeTrendRange(String start, String end) {
    return '$start – $end';
  }

  @override
  String get homeTrendTotal => 'Revenue';

  @override
  String get homeTrendEntries => 'Entries';

  @override
  String get homeTrendExits => 'Exits';

  @override
  String get homeTrendOpenReports => 'Open reports';

  @override
  String get homeTrendEmpty => 'No activity in the last few days';

  @override
  String get homeTrendUnavailable => 'Trend not available';

  @override
  String homeTrendDay(String date, String amount, int entries, int exits) {
    return '$date: $amount · $entries entries · $exits exits';
  }

  @override
  String homeTrendVsPrevious(String delta) {
    return '$delta vs last week';
  }

  @override
  String get homeTrendFlat => 'Same as last week';

  @override
  String homeStaleData(String time) {
    return 'Offline · saved data from $time';
  }

  @override
  String get homeCapacityTitle => 'Parking capacity';

  @override
  String get homeCapacityCars => 'Cars and pickups';

  @override
  String get homeCapacityMotos => 'Motorcycles';

  @override
  String get homeCapacityKeys => 'Cars with keys';

  @override
  String homeReservedCount(int count) {
    return '$count held';
  }

  @override
  String homeReservationsActive(int count) {
    return '$count active holds';
  }

  @override
  String homeReservationsExpiring(int count) {
    return '$count expiring soon';
  }

  @override
  String get homeSeeReservations => 'See holds';

  @override
  String get homeNoLimit => 'no limit';

  @override
  String get homeInsideSeeAll => 'See all';

  @override
  String spotLabel(String code) {
    return 'Spot $code';
  }

  @override
  String get slotNoSpotAssignedOne => '1 vehicle with no spot assigned';

  @override
  String slotNoSpotAssigned(int count) {
    return '$count vehicles with no spot assigned';
  }

  @override
  String get slotBoardTitle => 'Space map';

  @override
  String slotBoardFree(int count) {
    return '$count free';
  }

  @override
  String slotBoardFreeTotal(int count, int total) {
    return '$count free of $total';
  }

  @override
  String get slotBoardAll => 'All';

  @override
  String get slotBoardCars => 'Cars';

  @override
  String get slotBoardMotos => 'Motorcycles';

  @override
  String get slotBoardHolds => 'Holds';

  @override
  String get slotBoardHeavy => 'Heavy';

  @override
  String get slotEstimateUnavailable => 'The fare could not be calculated';

  @override
  String get slotBoardEmpty => 'Set the parking spaces in Settings';

  @override
  String get slotBoardConfigure => 'Configure';

  @override
  String get slotBoardNoHolds => 'No active holds';

  @override
  String get slotFree => 'Free';

  @override
  String get slotOccupied => 'Occupied';

  @override
  String get slotReserved => 'Reserved';

  @override
  String get slotEstimate => 'Estimated fare';

  @override
  String get homeSummary => 'Summary';

  @override
  String get homeOccupancy => 'Vehicles parked';

  @override
  String get homeOccupancyUnavailable => 'Occupancy unavailable';

  @override
  String get homeEntryHint => 'Register an arriving vehicle';

  @override
  String get homeExitHint => 'Charge and close a stay';

  @override
  String get homeManagement => 'Management';

  @override
  String get homeRefreshTooltip => 'Refresh occupancy';

  @override
  String get plateLabel => 'Plate';

  @override
  String get plateKeypadTooltip => 'On-screen keypad';

  @override
  String get plateKeypadBackspace => 'Backspace';

  @override
  String get plateKeypadClear => 'Clear';

  @override
  String get plateHint => 'ABC123';

  @override
  String get plateScanTooltip => 'Scan plate with the camera';

  @override
  String plateDetected(String plate) {
    return 'Plate detected: $plate';
  }

  @override
  String get checkInTitle => 'Check-in';

  @override
  String get lookupLoading => 'Looking up vehicle';

  @override
  String lookupError(String message) {
    return 'Could not look up vehicle: $message';
  }

  @override
  String get registeredVehicle => 'Registered vehicle';

  @override
  String get newVehicle => 'New vehicle';

  @override
  String get fieldCategory => 'Category';

  @override
  String get fieldColor => 'Color';

  @override
  String get fieldBrand => 'Brand';

  @override
  String get fieldPlate => 'Plate';

  @override
  String get fieldName => 'Name';

  @override
  String get fieldVehicle => 'Vehicle';

  @override
  String get fieldAmount => 'Amount';

  @override
  String get fieldType => 'Type';

  @override
  String get fieldStartDate => 'Start date';

  @override
  String get fieldEndDate => 'End date';

  @override
  String get fieldDisplayName => 'Display name';

  @override
  String get fieldRole => 'Role';

  @override
  String get categoryRequiredHelper => 'Required to register this plate';

  @override
  String get colorOptional => 'Color (optional)';

  @override
  String get brandOptional => 'Brand (optional)';

  @override
  String photosTitle(int count, int max) {
    return 'Evidence photos ($count/$max)';
  }

  @override
  String get addPhoto => 'Add photo';

  @override
  String get removePhoto => 'Remove photo';

  @override
  String photoLabel(int index) {
    return 'Photo $index';
  }

  @override
  String photosMaxReached(int max) {
    return 'Maximum $max photos per check-in';
  }

  @override
  String checkInRepeat(String plate) {
    return 'Repeat entry $plate';
  }

  @override
  String checkInAlreadyInside(String plate) {
    return 'This vehicle is already inside ($plate). Check before registering it again.';
  }

  @override
  String get checkInLeftKeys => 'Leaves the keys';

  @override
  String get checkInLeftKeysHint => 'Kept at the front desk';

  @override
  String get checkInLeftKeysShort => 'Keys';

  @override
  String get checkInSubmit => 'Register check-in';

  @override
  String get checkInSpotTitle => 'Spot';

  @override
  String get checkInSpotAuto => 'Automatic (first free)';

  @override
  String get checkInSpotNone => 'No free spots for this group';

  @override
  String checkInSuccessSpot(String plate, String spot) {
    return 'Entry registered · $plate at $spot';
  }

  @override
  String get videoEvidenceTitle => 'Evidence video (optional)';

  @override
  String get videoEvidenceHint =>
      'Record a short walk-around (max 60 s) in case of a claim.';

  @override
  String get videoPick => 'Choose video';

  @override
  String get videoRecord => 'Record video';

  @override
  String get videoRecorded => 'Video ready';

  @override
  String get videoRecordedHint =>
      'It will be attached to the entry and follows the evidence retention.';

  @override
  String get videoRemove => 'Remove video';

  @override
  String get videoPickFailed => 'The video could not be recorded';

  @override
  String get errorVideoTooLarge => 'The video must be 50 MB or smaller';

  @override
  String sessionVideos(int count) {
    return '$count video(s)';
  }

  @override
  String checkInSuccess(String plate) {
    return 'Check-in created for $plate';
  }

  @override
  String checkInQueued(String plate) {
    return 'Check-in saved offline: $plate';
  }

  @override
  String get markExit => 'Mark exit';

  @override
  String get openSessionsTitle => 'Parked vehicles';

  @override
  String get openSessionsEmpty => 'No vehicles parked';

  @override
  String sessionEntry(String time) {
    return 'Entry: $time';
  }

  @override
  String sessionPhotos(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count photos',
      one: '1 photo',
      zero: 'no photos',
    );
    return '$_temp0';
  }

  @override
  String get statusOpen => 'Parked';

  @override
  String get statusPendingSync => 'Pending sync';

  @override
  String get statusClosed => 'Closed';

  @override
  String get checkOutTitle => 'Check-out';

  @override
  String get searchPlate => 'Search by plate';

  @override
  String get monthlyPassesSearch => 'Search plate or owner';

  @override
  String get monthlyPassesSearchHint => 'Plate, name or phone';

  @override
  String get checkOutClearSearch => 'Clear search';

  @override
  String get scanExitTooltip => 'Scan a QR to check out';

  @override
  String get scanQrTitle => 'Scan receipt';

  @override
  String get scanQrHint => 'Point the camera at the receipt QR code';

  @override
  String get scanQrTorch => 'Flashlight';

  @override
  String get scanQrCameraError =>
      'The camera could not start. Check the permission.';

  @override
  String get checkOutScanQr => 'Scan the receipt QR';

  @override
  String get checkOutQrUnreadable => 'The QR code could not be read';

  @override
  String checkOutQrNoSession(String plate) {
    return 'No open session for $plate';
  }

  @override
  String checkOutNoMatch(String query) {
    return 'No plate matches “$query”';
  }

  @override
  String get checkOutLongStay => 'Over 24 h';

  @override
  String checkOutEstimate(String amount) {
    return 'Estimated total: $amount';
  }

  @override
  String get checkOutPassCovered => 'Active monthly pass: no charge';

  @override
  String get checkOutReprintTicket => 'Reprint entry receipt';

  @override
  String get checkOutCharge => 'Charge';

  @override
  String checkOutChargeTooltip(String plate) {
    return 'Charge check-out for $plate';
  }

  @override
  String checkOutConfirm(String plate) {
    return 'Charge the check-out for vehicle $plate?';
  }

  @override
  String unknownVehicle(int id) {
    return 'Vehicle #$id';
  }

  @override
  String receiptTitle(String plate) {
    return 'Check-out $plate';
  }

  @override
  String get receiptEntry => 'Entry';

  @override
  String get receiptExit => 'Exit';

  @override
  String get receiptDuration => 'Duration';

  @override
  String get receiptEstimated => 'Estimated amount';

  @override
  String get receiptEstimateUnavailable => 'Computed on close';

  @override
  String get receiptAmount => 'Amount charged';

  @override
  String get receiptCashReceived => 'Received';

  @override
  String get receiptChange => 'Change';

  @override
  String get receiptPayment => 'Payment';

  @override
  String get receiptDiscount => 'Discount';

  @override
  String get checkOutSettlement => 'Settlement';

  @override
  String fareTime(String duration) {
    return 'Time: $duration';
  }

  @override
  String fareDays(int days) {
    return '$days days';
  }

  @override
  String fareDayHours(int hours, String rate) {
    return '$hours h × $rate (day)';
  }

  @override
  String fareNightHours(int hours, String rate) {
    return '$hours h × $rate (night)';
  }

  @override
  String fareDailyCap(String amount) {
    return 'Daily cap applied ($amount)';
  }

  @override
  String get fareTotal => 'Total due';

  @override
  String get slotBoardError => 'The space map could not be loaded';

  @override
  String get slotBoardRetry => 'Retry';

  @override
  String get paymentMethodTitle => 'Payment method';

  @override
  String get paymentCardDebit => 'Debit';

  @override
  String get paymentCardCredit => 'Credit';

  @override
  String get checkoutCashReceived => 'Cash received';

  @override
  String get checkoutCashChange => 'Change';

  @override
  String get checkoutCashShort => 'Short by';

  @override
  String get checkoutCashShortError =>
      'The cash received does not cover the total';

  @override
  String get checkoutCardType => 'Card type';

  @override
  String get paymentCash => 'Cash';

  @override
  String get paymentCard => 'Card';

  @override
  String get paymentTransfer => 'Transfer';

  @override
  String get paymentMonthlyPass => 'Monthly pass';

  @override
  String get paymentExempt => 'Exempt';

  @override
  String get lostTicket => 'Lost ticket';

  @override
  String get lostTicketHint => 'The full daily rate is charged.';

  @override
  String get lostTicketReason => 'Reason (lost ticket)';

  @override
  String get lostTicketReasonRequired => 'Enter the lost ticket reason';

  @override
  String get discountAmount => 'Discount';

  @override
  String discountAboveDue(String amount) {
    return 'The discount is above what is left to collect at the desk ($amount)';
  }

  @override
  String get discountReason => 'Discount reason';

  @override
  String get discountReasonRequired => 'Enter the discount reason';

  @override
  String get paymentUnknown => 'Other';

  @override
  String get receiptTicket => 'Ticket';

  @override
  String get receiptConfirm => 'Charge and close';

  @override
  String get receiptDoneTitle => 'Check-out complete';

  @override
  String get receiptQueued =>
      'Check-out saved offline. The amount will be computed on sync';

  @override
  String durationHoursMinutes(int hours, int minutes) {
    return '$hours h $minutes min';
  }

  @override
  String durationMinutes(int minutes) {
    return '$minutes min';
  }

  @override
  String get receiptGenerate => 'Generate receipt';

  @override
  String get receiptView => 'View receipt';

  @override
  String get receiptNewCharge => 'New charge';

  @override
  String get receiptEvidenceHint => 'Vehicle evidence: scan (key: plate)';

  @override
  String get receiptQrHint => 'Show this code at the exit to check out';

  @override
  String get receiptClose => 'Close';

  @override
  String get printReceipt => 'Print';

  @override
  String get printSystem => 'System printer (PDF)';

  @override
  String get printBluetooth => 'Bluetooth printers';

  @override
  String get printScan => 'Search for printers';

  @override
  String get printScanning => 'Searching for printers...';

  @override
  String get printNoPrinters => 'No Bluetooth printers found';

  @override
  String get printSuccess => 'Receipt sent to the printer';

  @override
  String get printError => 'Could not print';

  @override
  String get receiptPhotos => 'Evidence photos';

  @override
  String get checkInReceiptTitle => 'Check-in complete';

  @override
  String receiptGeneratedAt(String time) {
    return 'Generated at $time';
  }

  @override
  String get scanTitle => 'Scan plate';

  @override
  String get scanCapture => 'Capture plate';

  @override
  String get scanManualHint => 'Enter the plate manually';

  @override
  String get scanManual => 'Enter manually';

  @override
  String get scanEmpty => 'Enter a plate before confirming';

  @override
  String get categoriesTitle => 'Categories';

  @override
  String categorySpotsLeft(int count) {
    return '$count left';
  }

  @override
  String get categoryNoSpots => 'no spaces';

  @override
  String get categoriesEmpty => 'No categories yet';

  @override
  String get categoryNew => 'New category';

  @override
  String get categoryRename => 'Rename category';

  @override
  String categoryCapacity(int count) {
    return 'Capacity: $count';
  }

  @override
  String get categoryCapacityUnlimited => 'No capacity limit';

  @override
  String categoryCapacityTitle(String name) {
    return 'Capacity for $name';
  }

  @override
  String get categoryCapacityLabel => 'Capacity';

  @override
  String get errorCategoryFull => 'This category is full';

  @override
  String get homeFull => 'Full';

  @override
  String homeFullCategories(String names) {
    return 'Full categories: $names';
  }

  @override
  String reportsOccupancyOf(int open, int capacity) {
    return 'Vehicles inside: $open / $capacity';
  }

  @override
  String categoryDeleteTooltip(String name) {
    return 'Delete category $name';
  }

  @override
  String get categoryDeleteTitle => 'Delete category?';

  @override
  String categoryDeleteBody(String name) {
    return '“$name” will be deleted. This cannot be undone.';
  }

  @override
  String get categoryAddTooltip => 'Add category';

  @override
  String categoryFallback(int id) {
    return 'Category $id';
  }

  @override
  String get vehiclesSearch => 'Search plate or owner';

  @override
  String get vehiclesSearchHint => 'Plate, name or phone';

  @override
  String vehiclesNoMatch(String query) {
    return 'No vehicles match \"$query\"';
  }

  @override
  String vehicleCreated(String plate) {
    return 'Vehicle created: $plate';
  }

  @override
  String get vehicleCheckInAction => 'Register entry';

  @override
  String get vehiclesTitle => 'Vehicles';

  @override
  String get vehiclesEmpty => 'No vehicles registered yet';

  @override
  String get vehicleNew => 'New vehicle';

  @override
  String get vehicleAddTooltip => 'Add vehicle';

  @override
  String get tariffsTitle => 'Tariffs';

  @override
  String get tariffsEmpty => 'No tariffs yet';

  @override
  String get tariffNew => 'New tariff';

  @override
  String get tariffAddTooltip => 'Add tariff';

  @override
  String get tariffTypeHourly => 'Hourly';

  @override
  String get tariffTypeDaily => 'Daily';

  @override
  String get tariffTypeNightly => 'Nightly';

  @override
  String get tariffTypeMonthly => 'Monthly';

  @override
  String get tariffStart => 'Start (HH:MM)';

  @override
  String get tariffEnd => 'End (HH:MM)';

  @override
  String get tariffActiveLabel => 'Tariff active';

  @override
  String get tariffNotUsed => 'Not charged: an older one is active';

  @override
  String tariffDuplicate(String amount) {
    return 'There is already an active tariff of this type ($amount) and it will still be the one charged. Deactivate it to use the new one.';
  }

  @override
  String get tariffDeleteTooltip => 'Delete tariff';

  @override
  String get tariffDeleteTitle => 'Delete tariff?';

  @override
  String tariffDeleteBody(String label) {
    return 'Tariff $label will be deleted. This cannot be undone.';
  }

  @override
  String get tariffDeactivated => 'Tariff deactivated';

  @override
  String get invalidTime => 'Use HH:MM (24 h)';

  @override
  String get invalidAmount => 'Enter an amount greater than 0';

  @override
  String get usersTitle => 'Users';

  @override
  String get usersFilterAll => 'All';

  @override
  String get usersFilterEmpty => 'No users match this filter';

  @override
  String get usersEmpty => 'No users yet';

  @override
  String get userNew => 'New user';

  @override
  String get userAddTooltip => 'Add user';

  @override
  String get userActions => 'Actions';

  @override
  String get userResetPin => 'Reset PIN';

  @override
  String userResetPinTitle(String name) {
    return 'New PIN for $name';
  }

  @override
  String get userNewPin => 'New PIN (6 digits)';

  @override
  String get userDelete => 'Delete user';

  @override
  String get userDeleteTitle => 'Delete user?';

  @override
  String userDeleteBody(String name) {
    return '$name\'s account will be removed. This cannot be undone.';
  }

  @override
  String userActiveLabel(String name) {
    return 'User active: $name';
  }

  @override
  String userDeactivated(String name) {
    return 'User $name deactivated';
  }

  @override
  String get pinInvalid => 'The PIN must have 6 digits';

  @override
  String get monthlyPassPendingTitle => 'Pending payments';

  @override
  String monthlyPassDue(String date) {
    return 'Due: $date';
  }

  @override
  String get monthlyPassWhatsapp => 'Notify via WhatsApp';

  @override
  String monthlyPassWhatsappMessage(String plate, String date) {
    return 'Hi, a reminder that the monthly pass for plate $plate expires on $date.';
  }

  @override
  String get monthlyPassStatusActive => 'Active';

  @override
  String get monthlyPassStatusUpcoming => 'Upcoming';

  @override
  String get monthlyPassStatusExpired => 'Expired';

  @override
  String get monthlyPassCharge => 'Collect';

  @override
  String get monthlyPassRenewalMethod => 'Renewal payment method';

  @override
  String get monthlyPassAutoRenew => 'Auto-renew';

  @override
  String get monthlyPassAutoRenewHint =>
      'Renews for the same period and amount on expiry';

  @override
  String get monthlyPassesTitle => 'Monthly passes';

  @override
  String monthlyPassesNoMatch(String query) {
    return 'No monthly pass matches “$query”';
  }

  @override
  String get monthlyPassCreated => 'Monthly pass created';

  @override
  String get monthlyPassDeleted => 'Monthly pass deleted';

  @override
  String get monthlyPassPaymentDone => 'Monthly pass payment recorded';

  @override
  String get monthlyPassRenew => 'Renew 30 days';

  @override
  String get monthlyPassRenewTitle => 'Renew this monthly pass?';

  @override
  String monthlyPassRenewBody(String date) {
    return 'It will be extended until $date, keeping the current amount.';
  }

  @override
  String get monthlyPassRenewed => 'Monthly pass renewed for 30 days';

  @override
  String get monthlyPassesEmpty => 'No monthly passes yet';

  @override
  String get monthlyPassNew => 'New monthly pass';

  @override
  String get monthlyPassEdit => 'Edit monthly pass';

  @override
  String get monthlyPassAddTooltip => 'Add monthly pass';

  @override
  String monthlyPassEditTooltip(String plate) {
    return 'Edit monthly pass for $plate';
  }

  @override
  String monthlyPassDeleteTooltip(String plate) {
    return 'Delete monthly pass for $plate';
  }

  @override
  String get monthlyPassDeleteTitle => 'Delete monthly pass?';

  @override
  String monthlyPassDeleteBody(String plate) {
    return 'The monthly pass for $plate will be deleted. This cannot be undone.';
  }

  @override
  String monthlyPassActiveLabel(String plate) {
    return 'Monthly pass active: $plate';
  }

  @override
  String monthlyPassDeactivated(String plate) {
    return 'Monthly pass for $plate deactivated';
  }

  @override
  String monthlyPassPeriod(String start, String end) {
    return '$start – $end';
  }

  @override
  String get selectDate => 'Select date';

  @override
  String get dateRangeInvalid => 'The end date must be after the start date';

  @override
  String get reportsAllLots => 'All sites';

  @override
  String get reportsAllLotsHint => 'Adds up every site\'s revenue';

  @override
  String reportsLotTickets(int count) {
    return '$count exits';
  }

  @override
  String reportsLotAverage(String amount) {
    return 'average $amount';
  }

  @override
  String reportsLotShare(int percent) {
    return '$percent% of total';
  }

  @override
  String get reportsByLot => 'Revenue by site';

  @override
  String get reportsToday => 'Today';

  @override
  String get reportsLast7 => '7 days';

  @override
  String get reportsLast30 => '30 days';

  @override
  String get reportsThisMonth => 'This month';

  @override
  String get reportsLastMonth => 'Last month';

  @override
  String get reportsTitle => 'Reports';

  @override
  String get lotSwitchTitle => 'Switch site';

  @override
  String lotSwitchTooltip(String site) {
    return 'Current site: $site. Tap to switch.';
  }

  @override
  String get reportsRangeTooltip => 'Change date range';

  @override
  String reportsVsPrevious(String percent) {
    return '$percent% vs. previous period';
  }

  @override
  String reportsPreviousTotal(String amount) {
    return 'Before: $amount';
  }

  @override
  String get reportsVariationLabel => 'Change vs. previous period';

  @override
  String get reportsPreviousLabel => 'Previous period';

  @override
  String get reportsExportCsv => 'Copy CSV';

  @override
  String get reportsCsvCopied => 'CSV copied to the clipboard';

  @override
  String get reportsTotalRevenue => 'Total revenue';

  @override
  String get reportsRevenueByDay => 'Revenue by day';

  @override
  String get reportsReservationsTitle => 'Reservations';

  @override
  String get reportsReservationsSubtitle =>
      'How many were created in the period and how they ended';

  @override
  String get reportsReservationsPublic => 'Web bookings';

  @override
  String reportsReservationsConversion(int value) {
    return '$value% turned into a stay';
  }

  @override
  String get reportsReservationsClosed => 'Cancelled or expired';

  @override
  String reportsReservationsClosedHint(int cancelled, int expired) {
    return '$cancelled cancelled · $expired expired';
  }

  @override
  String reportsReservationsTotal(int total, int app, int used) {
    return '$total reservations · $app from the desk · $used turned into a stay';
  }

  @override
  String get reportsHourlyTitle => 'Hourly traffic';

  @override
  String get reportsHourlySubtitle =>
      'Entries and exits by hour in the parking schedule';

  @override
  String reportsHourlyPeak(String time, int count) {
    return 'Peak hour: $time · $count entries';
  }

  @override
  String reportsHourlyCell(String time, int entries, int exits) {
    return '$time · $entries entries · $exits exits';
  }

  @override
  String get reportsHourlyEmpty => 'No entries in the period';

  @override
  String reportsHourlyPair(int entries, int exits) {
    return '$entries entries · $exits exits';
  }

  @override
  String get reportsHourlyLegend =>
      'The bar shows entries; the detail includes exits.';

  @override
  String get reportsPassRevenue => 'Monthly pass revenue';

  @override
  String get reportsRevenueByPayment => 'Revenue by payment method';

  @override
  String get reportsTotalDiscounts => 'Discounts applied';

  @override
  String get reportsDiscountLog => 'Discount details';

  @override
  String reportsDiscountBy(String admin) {
    return 'by $admin';
  }

  @override
  String reportsDiscountedSessions(int count) {
    return '$count discounted check-outs';
  }

  @override
  String get reportsRevenueByCategory => 'Revenue by category';

  @override
  String get reportsWhatsapp => 'WhatsApp';

  @override
  String get reportsWhatsappSent => 'Sent';

  @override
  String get reportsWhatsappFailed => 'Failed';

  @override
  String get reportsWhatsappPending => 'Queued';

  @override
  String reportsWhatsappDay(int sent, int failed) {
    return '$sent sent · $failed failed';
  }

  @override
  String get reportsOccupancy => 'Occupancy';

  @override
  String reportsOpenSessions(int count) {
    return 'Vehicles parked: $count';
  }

  @override
  String get reportsNoCategoryData => 'No category data';

  @override
  String get reportsNoRevenue => 'No revenue for this range';

  @override
  String get errorTitle => 'Something went wrong';

  @override
  String get actionClearFilters => 'Clear filters';

  @override
  String get notificationsToday => 'Today';

  @override
  String get notificationsYesterday => 'Yesterday';

  @override
  String get notificationsEarlier => 'Earlier';

  @override
  String get notificationsEmptyTitle => 'Inbox empty';

  @override
  String get notificationsEmptyHint =>
      'Check-in, check-out, shift and pass alerts will appear here.';

  @override
  String get notificationsOpenRecords => 'View records';

  @override
  String get notificationsUnreadOnly => 'Unread';

  @override
  String get notificationsAll => 'All';

  @override
  String get notificationsFilterLabel => 'Filter notifications';

  @override
  String get auditActionInsert => 'Create';

  @override
  String get auditActionUpdate => 'Update';

  @override
  String get auditActionDelete => 'Delete';

  @override
  String get auditEmptyFiltered => 'No changes match the filters';

  @override
  String get usersSearchHint => 'Search by name or username';

  @override
  String get usersEmptyTitle => 'No users yet';

  @override
  String get usersEmptyHint =>
      'Add the first operator to start recording movements.';

  @override
  String get usersAddFirst => 'Add user';

  @override
  String get recordsSummarySessions => 'Sessions';

  @override
  String get recordsSummaryCharged => 'Charged';

  @override
  String get recordsEmptyTitle => 'No movements';

  @override
  String get homeQuickActions => 'Quick actions';

  @override
  String get homeSummaryHint => 'Parking status in real time';

  @override
  String get shiftSummaryTitle => 'Shift summary';

  @override
  String get spotsLegend => 'Legend';

  @override
  String get spotsLegendFree => 'Free';

  @override
  String get spotsLegendOccupied => 'Occupied';

  @override
  String get spotsLegendHold => 'Hold';

  @override
  String get spotsLegendMaintenance => 'Maintenance';

  @override
  String get diagnosticsSummary => 'Operational summary';

  @override
  String get notificationsUnreadEmpty => 'You have no unread notifications';

  @override
  String auditCount(int count) {
    return '$count changes';
  }

  @override
  String get auditEmptyHint =>
      'Changes to master data are recorded automatically.';

  @override
  String get auditEmptyFilteredHint =>
      'Try another date range, table or actor.';

  @override
  String get auditBefore => 'Before';

  @override
  String get auditAfter => 'After';

  @override
  String get auditField => 'Field';

  @override
  String get usersSearchLabel => 'Search users';

  @override
  String get loginOperatorAccess => 'Operator access';

  @override
  String get loginHelper =>
      'Use the username and 6-digit PIN assigned by your administrator.';

  @override
  String get loginSecure => 'Protected connection';

  @override
  String get loginShowPin => 'Show PIN';

  @override
  String get loginHidePin => 'Hide PIN';

  @override
  String get loginFeatureCheckIn => 'Check-in and check-out in seconds';

  @override
  String get loginFeatureCash => 'Balanced cash and shifts';

  @override
  String get loginFeatureReports => 'Real-time reports';

  @override
  String get reservationsActive => 'Active holds';

  @override
  String get reservationsExpiring => 'Expiring soon';

  @override
  String get reservationsEmptyTitle => 'No holds';

  @override
  String get reservationsEmptyHint =>
      'Hold a spot for a customer so their entry is guaranteed.';

  @override
  String get reservationsSearchLabel => 'Search holds';

  @override
  String get reservationsSearchHint => 'Plate, name, mobile or code';

  @override
  String get reservationWeb => 'Web';

  @override
  String get reservationCall => 'Call the customer';

  @override
  String get reservationWhatsApp => 'WhatsApp the customer';

  @override
  String reservationWhatsAppMessage(String plate) {
    return 'Hi, we are contacting you about the reservation for plate $plate.';
  }

  @override
  String get reservationsOnlyExpiring => 'Expiring only';

  @override
  String get reservationsOnlyPublic => 'Web only';

  @override
  String get reservationsCopyCsv => 'Copy CSV';

  @override
  String get reservationsCsvCopied => 'Reservations copied as CSV';

  @override
  String reservationsCount(int count) {
    return '$count holds';
  }

  @override
  String get reservationsFilteredEmpty => 'No holds match the filter';

  @override
  String get monthlyPassesEmptyTitle => 'No passes yet';

  @override
  String get monthlyPassesEmptyHint =>
      'Create a pass to charge ahead and speed up check-out.';

  @override
  String get monthlyPassesActive => 'Active';

  @override
  String monthlyPassesCount(int count) {
    return '$count passes';
  }

  @override
  String get monthlyPassesOnlyActive => 'Active only';

  @override
  String get monthlyPassesFilteredEmpty => 'No passes match the filter';

  @override
  String get monthlyPassesList => 'Registered passes';

  @override
  String get categoriesEmptyHint =>
      'Create the lot categories (motorcycle, car, pickup…) to assign tariffs and spaces.';

  @override
  String get tariffsEmptyHint =>
      'Add hourly, daily, night or monthly prices for each category.';

  @override
  String get diagnosticsPendingQueue => 'Pending queue';

  @override
  String get diagnosticsAlerts => 'Alerts';

  @override
  String get diagnosticsOpenNow => 'Parked now';

  @override
  String vehiclesCount(int count) {
    return '$count vehicles';
  }

  @override
  String parkedCount(int count) {
    return '$count parked';
  }

  @override
  String get checkOutEmptyTitle => 'Lot is empty';

  @override
  String get checkOutEmptyHint =>
      'Register a check-in to see it here and charge it on exit.';

  @override
  String get checkOutGoToCheckIn => 'Register check-in';

  @override
  String get checkInVehicleSection => 'Vehicle';

  @override
  String checkInHoldLookup(int count) {
    return 'Find a reservation ($count)';
  }

  @override
  String get checkInHoldLookupTitle => 'Active reservations';

  @override
  String get checkInHoldLookupEmpty =>
      'There are no active reservations right now.';

  @override
  String get checkInVehicleHint => 'Plate, category and vehicle details';

  @override
  String get checkInEvidenceSection => 'Evidence';

  @override
  String get checkInEvidenceHint =>
      'Photos or video of the vehicle\'s condition';

  @override
  String get notifTypeCheckIn => 'Check-in';

  @override
  String get notifTypeCheckOut => 'Check-out';

  @override
  String get notifTypePassExpiring => 'Pass expiring';

  @override
  String get notifTypePassRenewed => 'Pass renewed';

  @override
  String get notifTypeOverstay => 'Overstay';

  @override
  String get notifTypeReservation => 'Web booking';

  @override
  String get notifTypeShiftClosed => 'Shift closed';

  @override
  String get notifTypeGeneric => 'Notice';

  @override
  String get aboutDeveloper => 'About the developer';

  @override
  String get aboutRole => 'Systems Engineer';

  @override
  String get aboutIntro =>
      'Experienced Systems Engineer with 7+ years in web and mobile app development. I design and build the app, the backend, the database and the infrastructure, caring about the experience and the details.';

  @override
  String get aboutFindMe => 'Find me';

  @override
  String get aboutWebsite => 'Website';

  @override
  String get aboutGitHub => 'GitHub';

  @override
  String get aboutLinkedIn => 'LinkedIn';

  @override
  String get aboutInstagram => 'Instagram';

  @override
  String get aboutAppTitle => 'About the app';

  @override
  String get aboutAppBody =>
      'Parking management system: check-in and check-out, time-based billing, cash shifts, monthly passes, reservations and real-time reports.';

  @override
  String aboutVersion(String version) {
    return 'Version $version';
  }

  @override
  String get aboutMadeBy => 'Made by DevPaul';

  @override
  String get aboutRights => '© 2026 DevPaul. All rights reserved.';

  @override
  String get aboutLogoLabel => 'DevPaul logo';

  @override
  String get aboutOpenError => 'Could not open the link';

  @override
  String get shiftOpeningHint => 'Count the cash the drawer starts with.';

  @override
  String get shiftClosedHint => 'Summary of the last closed shift.';

  @override
  String get diagnosticsHealthyTitle => 'All clear';

  @override
  String get diagnosticsHealthyHint => 'No alerts or pending queues right now.';

  @override
  String diagnosticsAttention(int count) {
    return '$count item(s) need attention';
  }

  @override
  String get diagnosticsAttentionHint => 'Review the sections marked below.';

  @override
  String get routeErrorTitle => 'Page not found';

  @override
  String get routeErrorBody =>
      'This route does not exist or is no longer available. Go back home to continue.';

  @override
  String get routeErrorHome => 'Back to home';

  @override
  String get loginSessionExpired =>
      'Your session expired. Sign in again to continue.';

  @override
  String checkoutChargeAmount(String amount) {
    return 'Charge $amount';
  }

  @override
  String get checkoutCashExact => 'Exact';

  @override
  String cashCountQuantity(String denomination) {
    return 'Quantity of $denomination';
  }

  @override
  String get plateScanAction => 'Scan plate';

  @override
  String get vehicleEditTitle => 'Edit vehicle';

  @override
  String vehicleEditTooltip(String plate) {
    return 'Edit vehicle $plate';
  }

  @override
  String vehicleUpdated(String plate) {
    return 'Vehicle $plate updated';
  }

  @override
  String get vehicleEditHint =>
      'The plate stays; adjust category, brand and color.';

  @override
  String get autoLockTitle => 'Auto-lock';

  @override
  String get autoLockHint =>
      'Locks the app after this idle time and asks for the PIN to return.';

  @override
  String get autoLockOff => 'Off';

  @override
  String autoLockMinutes(int count) {
    return '$count min';
  }

  @override
  String get lockTitle => 'Session locked';

  @override
  String get lockHint => 'Enter your PIN to continue.';

  @override
  String get lockUnlock => 'Unlock';

  @override
  String get lockWrongPin => 'Wrong PIN. Try again.';

  @override
  String lockAttemptsLeft(int count) {
    return 'Attempts left: $count';
  }

  @override
  String get lockLogout => 'Sign out';

  @override
  String get settingsMinVersion => 'Minimum app version';

  @override
  String get settingsMinVersionHint =>
      'Optional, e.g. 1.4.2. Older APKs will see an update notice.';

  @override
  String get settingsMinVersionInvalid => 'Use the 1.4.2 format';

  @override
  String updateRequired(String current, String minimum) {
    return 'Update the app: this device runs $current and the site requires $minimum or newer.';
  }

  @override
  String get helpTitle => 'Help';

  @override
  String get helpIntro => 'Quick guides for daily operations.';

  @override
  String get helpSearchLabel => 'Search help';

  @override
  String helpResults(int count) {
    return '$count articles';
  }

  @override
  String get helpNoResults => 'No articles match your search.';

  @override
  String get helpSectionStart => 'Getting started';

  @override
  String get helpSectionCash => 'Payments and cash';

  @override
  String get helpSectionVehicles => 'Vehicles';

  @override
  String get helpSectionOffline => 'Offline and security';

  @override
  String get helpOpenShiftTitle => 'Open a shift';

  @override
  String get helpOpenShiftBody =>
      'Go to Cash and tap Open shift. Count the opening float; it becomes the base for the reconciliation.';

  @override
  String get helpChargeTitle => 'Charge a check-out';

  @override
  String get helpChargeBody =>
      'In Check-out search the plate or scan the QR, review the breakdown and tap Charge. Pick the method and confirm.';

  @override
  String get helpReprintTitle => 'Reprint a ticket';

  @override
  String get helpReprintBody =>
      'Open the vehicle history or an open session and use Reprint ticket to generate the receipt again.';

  @override
  String get helpCloseShiftTitle => 'Close the shift (reconciliation)';

  @override
  String get helpCloseShiftBody =>
      'In Cash tap Close shift, count the cash (the denomination counter helps) and confirm any difference.';

  @override
  String get helpMovementTitle => 'Cash in and out';

  @override
  String get helpMovementBody =>
      'From Cash register a withdrawal or deposit with its reason. It appears in the shift history and reports.';

  @override
  String get helpCheckInTitle => 'Register a check-in';

  @override
  String get helpCheckInBody =>
      'In Check-in type the plate, pick a category and bay if needed, and attach photos or a video of the vehicle condition.';

  @override
  String get helpReservationTitle => 'Capacity holds';

  @override
  String get helpReservationBody =>
      'In Reservations create one with plate, category and deadline. From the hold you can check in the vehicle or cancel it.';

  @override
  String get helpPassTitle => 'Monthly passes';

  @override
  String get helpPassBody =>
      'In Monthly passes add the vehicle, period and amount. You can collect renewals and notify the customer by WhatsApp.';

  @override
  String get helpOfflineTitle => 'Working offline';

  @override
  String get helpOfflineBody =>
      'Check-ins, check-outs and vehicle edits are queued and sync when the network returns. Cash and pass actions require a connection.';

  @override
  String get helpAutoLockTitle => 'Auto-lock';

  @override
  String get helpAutoLockBody =>
      'If the app is idle it asks for the PIN. Change the timeout in Menu → Auto-lock (or the sidebar).';

  @override
  String get helpUpdateTitle => 'Update notice';

  @override
  String get helpUpdateBody =>
      'If a version notice appears, install the latest APK from your administrator; basic work keeps running until then.';

  @override
  String get diagnosticsClientNetwork => 'Client network';

  @override
  String get diagnosticsTimeouts => 'Timed-out requests';

  @override
  String get diagnosticsRetries => 'Automatic retries';

  @override
  String get diagnosticsFailedRequests => 'Failed requests';

  @override
  String get evidenceDuration => 'Time parked';

  @override
  String get evidenceEstimatedAmount => 'Estimated amount';

  @override
  String get evidenceChargedAmount => 'Amount charged';

  @override
  String get evidencePassCovered => 'Covered by monthly pass';

  @override
  String get evidencePriceMayChange => 'May change until check-out';

  @override
  String get evidenceCall => 'Call the lot';

  @override
  String get evidenceWhatsApp => 'Message on WhatsApp';

  @override
  String evidenceWhatsAppMessage(String plate) {
    return 'Hi, I am writing about vehicle $plate.';
  }

  @override
  String get preferencesTitle => 'Settings';

  @override
  String get preferencesHint => 'Language, appearance and auto-lock.';

  @override
  String get aboutTitle => 'About';

  @override
  String get aboutDevelopers => 'Developers';

  @override
  String get aboutJimmyRole => 'Developer';

  @override
  String monthlyPassUseTariff(String amount) {
    return 'Use monthly tariff ($amount)';
  }

  @override
  String get emergencyTitle => 'Emergency';

  @override
  String get emergencyBody =>
      'Report the emergency to the nearest police quadrant.';

  @override
  String get emergencyDrawerHint => 'Call the police quadrant';

  @override
  String get emergencyNumberLabel => 'Nearest police quadrant';

  @override
  String get emergencyDefaultLabel => 'Emergency line';

  @override
  String get emergencyDefaultHint =>
      'No police quadrant number has been configured yet.';

  @override
  String get emergencyCallNow => 'Call now';

  @override
  String emergencyCallDefault(String phone) {
    return 'Call $phone';
  }

  @override
  String get emergencyGoToSettings => 'Configure in Settings';

  @override
  String get emergencyAskAdmin =>
      'Ask the administrator to configure the quadrant number in Settings.';

  @override
  String get emergencyCallFailed => 'Could not open the dialer.';

  @override
  String emergencyLocation(String location) {
    return 'Location: $location';
  }

  @override
  String get reportsPeriodTitle => 'Period comparison';

  @override
  String get reportsPeriodSubtitle =>
      'Each month against the previous month and the same month last year';

  @override
  String get reportsPeriodActiveLotOnly => 'Active site only';

  @override
  String reportsPeriodMonths(int count) {
    return '$count months';
  }

  @override
  String get reportsPeriodMetricLabel => 'Metric';

  @override
  String get reportsPeriodMetricRevenue => 'Revenue';

  @override
  String get reportsPeriodMetricEntries => 'Entries';

  @override
  String get reportsPeriodMetricExits => 'Exits';

  @override
  String get reportsPeriodMetricAvgTicket => 'Average ticket';

  @override
  String get reportsPeriodMetricAvgStay => 'Average stay';

  @override
  String get reportsPeriodMetricPassRevenue => 'Monthly pass revenue';

  @override
  String get reportsPeriodMetricReservations => 'Reservations';

  @override
  String reportsPeriodReservationsUsed(int count) {
    return '$count used';
  }

  @override
  String reportsPeriodPartial(int days, int total) {
    return 'Month in progress · $days of $total days';
  }

  @override
  String get reportsPeriodPartialChip => 'Partial';

  @override
  String reportsPeriodPartialHint(int days) {
    return 'Compared with the first $days days of each month';
  }

  @override
  String reportsPeriodVsMonth(String delta) {
    return '$delta vs previous month';
  }

  @override
  String reportsPeriodVsYear(String delta) {
    return '$delta vs last year';
  }

  @override
  String get reportsPeriodFlatMonth => 'Same as the previous month';

  @override
  String get reportsPeriodFlatYear => 'Same as last year';

  @override
  String get reportsPeriodNoBase => 'No comparison base';

  @override
  String get reportsPeriodLegendCurrent => 'Month';

  @override
  String get reportsPeriodLegendLastYear => 'Same month last year';

  @override
  String get reportsPeriodEmptyTitle => 'No history yet';

  @override
  String get reportsPeriodEmpty =>
      'Once the site has activity the monthly comparison will appear here.';

  @override
  String get reportsPeriodUnavailable => 'The comparison could not be loaded.';

  @override
  String reportsPeriodBarSemantics(
    String month,
    String value,
    String previous,
  ) {
    return '$month: $value; last year: $previous';
  }

  @override
  String reportsPeriodPdfPartial(String month, String days) {
    return '$month ($days)';
  }

  @override
  String get reportsPeriodPdfNoBase => 'n/a';

  @override
  String get navSatisfaction => 'Satisfaction';

  @override
  String get feedbackTitle => 'Your feedback';

  @override
  String get feedbackGateTitle => 'Enter the plate to rate your visit';

  @override
  String get feedbackGateHint =>
      'The plate printed on the receipt is the access key.';

  @override
  String get feedbackUnlock => 'Continue';

  @override
  String feedbackHeroTitle(String lot) {
    return 'How was your visit to $lot?';
  }

  @override
  String get feedbackHeroSubtitle =>
      'Your opinion helps us improve the service. It takes less than a minute.';

  @override
  String get feedbackRateLabel => 'Your rating';

  @override
  String feedbackStarLabel(int rating) {
    return 'Rate $rating stars';
  }

  @override
  String get feedbackRating1 => 'Very poor';

  @override
  String get feedbackRating2 => 'Poor';

  @override
  String get feedbackRating3 => 'Fair';

  @override
  String get feedbackRating4 => 'Good';

  @override
  String get feedbackRating5 => 'Excellent';

  @override
  String get feedbackCommentLabel => 'Comment (optional)';

  @override
  String get feedbackCommentHint => 'Tell us what we can improve';

  @override
  String get feedbackSubmit => 'Send rating';

  @override
  String get feedbackThanksTitle => 'Thanks for your feedback!';

  @override
  String get feedbackThanksBody =>
      'Your rating helps the service improve every day.';

  @override
  String get feedbackCloseHint => 'You can close this page.';

  @override
  String get feedbackAlreadyTitle => 'You already rated this visit';

  @override
  String get feedbackAlreadyBody =>
      'Thanks. Only one rating per visit is accepted.';

  @override
  String get feedbackInvalidTitle => 'We could not find this visit';

  @override
  String get feedbackInvalidBody =>
      'Check the link or the code on the receipt. If the problem continues, ask at the reception.';

  @override
  String get feedbackPendingTitle => 'Your visit is still in progress';

  @override
  String get feedbackPendingBody => 'You can rate it once you check out.';

  @override
  String get feedbackReportTitle => 'Customer satisfaction';

  @override
  String get feedbackReportSubtitle =>
      'Your customers\' opinions for the period';

  @override
  String feedbackPeriodSummary(int total, int days) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: '$total answers',
      one: '1 answer',
    );
    return '$_temp0 · last $days days';
  }

  @override
  String get feedbackAverage => 'Average rating';

  @override
  String feedbackAverageValue(int whole, int decimal) {
    return '$whole.$decimal';
  }

  @override
  String feedbackAverageCaption(int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'Based on $total answers',
      one: 'Based on 1 answer',
      zero: 'No answers yet',
    );
    return '$_temp0';
  }

  @override
  String get feedbackResponses => 'Answers';

  @override
  String feedbackResponseRate(int percent) {
    return '$percent% of check-outs';
  }

  @override
  String get feedbackLowRatings => 'Low ratings';

  @override
  String get feedbackLowCaption => '1 to 3 stars';

  @override
  String get feedbackLowEmpty => 'None';

  @override
  String get feedbackDistribution => 'Distribution';

  @override
  String feedbackDistributionRow(int rating) {
    return '$rating stars';
  }

  @override
  String feedbackDistributionSemantics(int rating, int count) {
    return '$rating stars: $count answers';
  }

  @override
  String get feedbackRecent => 'Latest comments';

  @override
  String get feedbackRecentEmpty => 'No comments in the period';

  @override
  String get feedbackNoComment => 'No comment';

  @override
  String get feedbackEmptyTitle => 'No ratings yet';

  @override
  String get feedbackEmptyBody =>
      'When your customers rate a visit from the receipt, you will see the average and their comments here.';

  @override
  String get feedbackRefresh => 'Refresh';

  @override
  String get errorFeedbackAlready =>
      'You already rated this visit. Only one rating per visit is accepted.';

  @override
  String get receiptFeedbackHint => 'Rate your visit: scan the code';

  @override
  String vehicleWhatsappFeedback(String url) {
    return 'Rate your visit: $url';
  }

  @override
  String feedbackPeriodDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String get paymentOnline => 'Online';

  @override
  String get onlinePayTitle => 'Pay from your phone';

  @override
  String get onlinePayDue => 'Amount due';

  @override
  String get onlinePayAction => 'Pay online';

  @override
  String onlinePayHint(int minutes) {
    return 'Card, PSE or Nequi. After paying you have $minutes minutes to leave.';
  }

  @override
  String get onlinePayChecking => 'Confirming your payment…';

  @override
  String get onlinePayApproved =>
      'Payment received. Show this screen at the exit.';

  @override
  String get onlinePayDeclined =>
      'The payment was not approved. You can try again.';

  @override
  String get onlinePayPending =>
      'We have not confirmed your payment yet. If you already paid, wait a moment.';

  @override
  String onlinePayGraceUntil(String time) {
    return 'Leave before $time';
  }

  @override
  String get onlinePayLate =>
      'If you stay past that time, you pay the difference at the desk.';

  @override
  String get onlinePayNothingDue => 'You have nothing to pay.';

  @override
  String get checkOutPaidOnline => 'Paid online';

  @override
  String get checkOutBalanceDue => 'Balance at the desk';

  @override
  String get checkOutNoCashDue => 'Nothing to collect: paid online';

  @override
  String get checkOutGraceExpired =>
      'The exit window is over; the difference is due';

  @override
  String get checkOutOnlineUnknownOffline =>
      'Offline: we cannot confirm whether this vehicle paid online';

  @override
  String get shiftOnlineSales => 'Online payments';

  @override
  String get receiptPaidOnline => 'Paid online';

  @override
  String get settingsOnlinePayments => 'Online payments';

  @override
  String get settingsOnlinePaymentsHint =>
      'Lets customers pay from the receipt QR. Requires Wompi credentials on the server.';

  @override
  String get settingsOnlineGraceMinutes => 'Minutes to leave after paying';

  @override
  String get settingsOnlineMinAmount => 'Minimum online amount';

  @override
  String get settingsOnlineCopOnly =>
      'Only available for sites in Colombia using pesos (COP)';

  @override
  String get settingsOnlineGraceHelper =>
      'Minutes the customer has to exit after paying online.';

  @override
  String get settingsOnlineMinHelper =>
      'Smallest amount accepted online, in the site currency.';

  @override
  String get settingsOnlineDisabledHint =>
      'Turn on online payments to edit these values.';

  @override
  String get notifTypeOnlinePayment => 'Online payment';

  @override
  String get notifTypeOnlinePaymentReview => 'Online payment to review';

  @override
  String get reportOnlinePayments => 'Online payments';

  @override
  String get reportOnlineReference => 'Reference';

  @override
  String get errorOnlinePaymentsDisabled =>
      'Online payments are not enabled at this site';

  @override
  String get errorNothingToPay => 'There is nothing to pay';

  @override
  String get errorAmountTooLow =>
      'The amount is below the online minimum; pay at the desk';

  @override
  String get errorPaymentsNotConfigured =>
      'Online payment is unavailable right now; pay at the desk';

  @override
  String get errorPaymentThrottled =>
      'Too many payment attempts. Try again in an hour or pay at the desk';

  @override
  String get errorPaymentEventFailed =>
      'The payment could not be recorded; try again later';

  @override
  String get errorInvalidLink => 'The link is invalid or incomplete';

  @override
  String get checkOutConfirmExit => 'Confirm exit';

  @override
  String get passRenewalTitle => 'Renew your monthly pass';

  @override
  String passRenewalPlate(String plate) {
    return 'Vehicle $plate';
  }

  @override
  String passRenewalPeriod(String from, String to) {
    return 'New period: $from to $to';
  }

  @override
  String get passRenewalAmount => 'Amount';

  @override
  String get passRenewalPay => 'Pay and renew';

  @override
  String get passRenewalChecking => 'Confirming your payment…';

  @override
  String passRenewalPaid(String date) {
    return 'Pass renewed until $date.';
  }

  @override
  String get passRenewalUnavailable =>
      'This link is no longer available. Contact the parking lot.';

  @override
  String get passRenewalPayAtDesk =>
      'Online payment is unavailable right now; renew at the desk.';

  @override
  String get passRenewalLinkSent => 'Link sent';

  @override
  String get passRenewalRenewedOnline => 'Renewed online';

  @override
  String get passRenewalSendLink => 'Send renewal link';

  @override
  String get passRenewalLinkQueued => 'Link queued on WhatsApp';

  @override
  String get settingsPassRenewal => 'Pass renewal';

  @override
  String get settingsPassRenewalHint =>
      'Sends WhatsApp reminders before a pass ends.';

  @override
  String get settingsPassRenewalLinks => 'Include payment link';

  @override
  String get settingsPassRenewalLinksHint =>
      'Requires online payments and Wompi credentials.';

  @override
  String get settingsPassRenewalCadence => 'Reminder days (e.g. 7,3,1)';

  @override
  String get settingsPassRenewalCadenceInvalid =>
      'Use up to 5 numbers from 0 to 30 separated by commas';

  @override
  String get notifTypePassRenewalPaid => 'Pass renewed online';

  @override
  String get errorPassRenewalNotFound => 'Invalid renewal link';

  @override
  String get errorPassRenewalPaid => 'This pass was already renewed';

  @override
  String get errorPassRenewalExpired => 'The renewal link has expired';

  @override
  String get errorPassRenewalDisabled =>
      'Online renewal is not enabled at this site';

  @override
  String get errorMissingOwnerPhone => 'The vehicle has no owner phone';

  @override
  String get errorPassAlreadyRenewed => 'The pass already has a renewal';

  @override
  String get errorPassNotFound => 'Pass not found';

  @override
  String get navMerchants => 'Agreements';

  @override
  String get merchantsTitle => 'Merchant agreements';

  @override
  String get merchantsEmpty =>
      'No agreements yet. Create one to give a neighbouring business\'s customers a discount.';

  @override
  String get merchantsAdd => 'New agreement';

  @override
  String get merchantFormName => 'Business name';

  @override
  String get merchantFormKind => 'Benefit type';

  @override
  String get merchantKindFreeMinutes => 'Free minutes';

  @override
  String get merchantKindPercentage => 'Percentage';

  @override
  String get merchantKindFixedAmount => 'Fixed amount';

  @override
  String get merchantFormValueMinutes => 'Free minutes (1-1440)';

  @override
  String get merchantFormValuePercent => 'Percentage (1-100)';

  @override
  String get merchantFormValueAmount => 'Discount amount';

  @override
  String get merchantFormMaxAmount => 'Cap per validation (optional)';

  @override
  String get merchantFormBilling => 'Who pays for the benefit?';

  @override
  String get merchantBillingMerchantPaid => 'The merchant pays';

  @override
  String get merchantBillingCourtesy => 'Parking lot courtesy';

  @override
  String get merchantFormDailyCap => 'Daily maximum (optional)';

  @override
  String get merchantFormMonthlyCap => 'Monthly maximum (optional)';

  @override
  String get merchantFormActive => 'Active';

  @override
  String merchantUsage(int today, int month) {
    return 'Today $today · Month $month';
  }

  @override
  String merchantPending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pending',
      one: '1 pending',
      zero: 'None pending',
    );
    return '$_temp0';
  }

  @override
  String get merchantLocked => 'Locked by PIN';

  @override
  String get merchantCredentialsTitle => 'Merchant credentials';

  @override
  String get merchantCredentialsHint =>
      'Shown only once. Give the link and PIN to the merchant\'s cashier.';

  @override
  String get merchantCredentialsLink => 'Link';

  @override
  String get merchantCredentialsPin => 'PIN';

  @override
  String get merchantCredentialsCopy => 'Copy';

  @override
  String merchantCredentialsNoAppUrl(String path) {
    return 'APP_URL is not configured: copy the path $path only.';
  }

  @override
  String get merchantResetPin => 'Generate new PIN';

  @override
  String get merchantRotateToken => 'Generate new link and PIN';

  @override
  String merchantDeleteConfirm(String name) {
    return 'Delete the agreement $name?';
  }

  @override
  String get merchantPolicyTitle => 'Agreements per vehicle';

  @override
  String get merchantPolicyMax => 'Maximum agreements per vehicle (0 = off)';

  @override
  String get merchantSettlementTitle => 'Settlement';

  @override
  String get merchantSettlementEmpty =>
      'No agreements were used in this range.';

  @override
  String get merchantSettlementValidations => 'Validations';

  @override
  String get merchantSettlementApplied => 'Applied';

  @override
  String get merchantSettlementForfeited => 'Forfeited';

  @override
  String get merchantSettlementRevoked => 'Revoked';

  @override
  String get merchantSettlementDiscounted => 'Discount granted';

  @override
  String get merchantSettlementOwed => 'Owed by the merchant';

  @override
  String get merchantSettlementCourtesy => 'Parking lot courtesy';

  @override
  String get merchantSettlementPdfTitle => 'Agreement settlement';

  @override
  String get validateTitle => 'Validate parking';

  @override
  String get validatePlateLabel => 'Customer\'s plate';

  @override
  String get validateScanQr => 'Scan the receipt QR';

  @override
  String get validatePinLabel => 'Merchant PIN';

  @override
  String get validateSubmit => 'Validate';

  @override
  String validateBenefitMinutes(int minutes) {
    return '$minutes free minutes';
  }

  @override
  String validateBenefitPercent(int percent) {
    return '$percent% discount';
  }

  @override
  String validateBenefitAmount(String amount) {
    return '$amount discount';
  }

  @override
  String validateSuccess(String benefit) {
    return 'Agreement registered: $benefit';
  }

  @override
  String validateWrongPin(int left) {
    return 'Wrong PIN. Attempts left: $left';
  }

  @override
  String validateLocked(String time) {
    return 'Too many attempts. Try again at $time.';
  }

  @override
  String get validateInvalidLink =>
      'This link is not valid. Ask the parking lot for a new one.';

  @override
  String get validateAnother => 'Validate another plate';

  @override
  String get deskMerchantTitle => 'Agreement';

  @override
  String get deskMerchantPick => 'Choose a business';

  @override
  String get deskMerchantApply => 'Apply agreement';

  @override
  String get deskMerchantRevoke => 'Remove agreement';

  @override
  String get deskMerchantRevokeReason => 'Reason (at least 3 characters)';

  @override
  String get deskMerchantOffline => 'Needs a connection';

  @override
  String get fareGross => 'Fare';

  @override
  String fareAdjustmentMerchant(String name) {
    return 'Agreement $name';
  }

  @override
  String get fareAmountDue => 'Amount due';

  @override
  String get errorMerchantNotFound => 'Business not found.';

  @override
  String get errorMerchantInactive => 'This agreement is disabled.';

  @override
  String get errorDuplicateMerchant =>
      'A business with that name already exists.';

  @override
  String get errorMerchantInUse =>
      'The agreement has validations: disable it instead of deleting it.';

  @override
  String get errorAlreadyValidated =>
      'This business already validated that vehicle.';

  @override
  String get errorMerchantLimit =>
      'The vehicle reached the maximum number of agreements.';

  @override
  String get errorMerchantCap => 'The business reached its validation limit.';

  @override
  String get errorSessionNotEligible =>
      'This vehicle has a monthly pass: it does not need an agreement.';

  @override
  String get errorValidationNotFound => 'Validation not found.';

  @override
  String get errorValidationNotRevocable =>
      'Only a pending validation of a vehicle still inside can be removed.';

  @override
  String get errorRevokeReasonRequired =>
      'Write a reason of 3 to 200 characters.';

  @override
  String get navPricing => 'Dynamic pricing';

  @override
  String get pricingTitle => 'Dynamic pricing';

  @override
  String get pricingEnabled => 'Enable dynamic pricing';

  @override
  String get pricingEnabledHint =>
      'While off, the normal tariff is always charged.';

  @override
  String get pricingFloor => 'Floor (% of the tariff)';

  @override
  String get pricingCeiling => 'Ceiling (% of the tariff)';

  @override
  String get pricingRoundTo => 'Round to';

  @override
  String get pricingSettingsSaved => 'Settings saved';

  @override
  String get pricingRulesTitle => 'Rules';

  @override
  String get pricingNoRules => 'No rules yet';

  @override
  String get pricingNoRulesHint =>
      'Create a rule to raise or lower the tariff by occupancy or schedule.';

  @override
  String get pricingAddRule => 'Add rule';

  @override
  String get pricingEditRule => 'Edit rule';

  @override
  String get pricingRuleName => 'Name';

  @override
  String get pricingRulePriority => 'Priority (higher wins)';

  @override
  String get pricingRuleGroup => 'Vehicle type';

  @override
  String get pricingRuleGroupAll => 'All';

  @override
  String get pricingRuleOccupancyFrom => 'Occupancy from (%)';

  @override
  String get pricingRuleOccupancyTo => 'Occupancy to (%)';

  @override
  String get pricingRuleWeekdays => 'Days';

  @override
  String get pricingRuleFromTime => 'From';

  @override
  String get pricingRuleToTime => 'To';

  @override
  String get pricingRuleMultiplier => 'Multiplier (%)';

  @override
  String get pricingRuleSurcharge => 'Flat surcharge';

  @override
  String get pricingRuleActive => 'Active';

  @override
  String pricingRuleSummary(String group, String when, String effect) {
    return '$group, $when: $effect';
  }

  @override
  String get pricingRuleSaved => 'Rule saved';

  @override
  String get pricingRuleDeleted => 'Rule deleted';

  @override
  String get pricingRuleDeleteConfirm =>
      'Vehicles already inside keep their rate. Delete this rule?';

  @override
  String get pricingSimulate => 'Simulate';

  @override
  String pricingSimulateDays(int days) {
    return 'Last $days days';
  }

  @override
  String get pricingSimIncludeDraft => 'Include the unsaved rule';

  @override
  String get pricingSimBase => 'Charged at the normal tariff';

  @override
  String get pricingSimTotal => 'Simulated total';

  @override
  String get pricingSimDelta => 'Difference';

  @override
  String pricingSimAffected(int count) {
    return '$count sessions affected';
  }

  @override
  String pricingSimAtLimits(int floor, int ceiling) {
    return '$floor at the floor, $ceiling at the ceiling';
  }

  @override
  String get pricingSimByRule => 'By rule';

  @override
  String get pricingSimByHour => 'By entry hour';

  @override
  String get pricingSimEmpty => 'No charged sessions in that period.';

  @override
  String get pricingSimNote =>
      'Uses current tariffs and capacity and ignores holds.';

  @override
  String get pricingReportTitle => 'Dynamic pricing impact';

  @override
  String get pricingReportLocked => 'Sessions with a locked rate';

  @override
  String get pricingReportExtra => 'Extra revenue';

  @override
  String get pricingReportDiscount => 'Rate discounts';

  @override
  String get pricingReportNet => 'Net effect';

  @override
  String priceQuoteNow(String amount) {
    return 'Rate now: $amount/h';
  }

  @override
  String priceQuoteUsually(String amount) {
    return 'Usual: $amount/h';
  }

  @override
  String get priceQuoteHigher => 'Higher';

  @override
  String get priceQuoteLower => 'Lower';

  @override
  String get priceQuoteOffline => 'The rate is confirmed when synced.';

  @override
  String publicPriceNow(String amount) {
    return 'Now $amount/h';
  }

  @override
  String publicPriceUsually(String amount) {
    return 'Usual price $amount/h';
  }

  @override
  String publicRateLocked(String amount) {
    return 'Locked rate: $amount/h until you arrive';
  }

  @override
  String farePricingRule(String name, String percent) {
    return 'Dynamic rate: $name ($percent)';
  }

  @override
  String receiptRateLine(String name) {
    return 'Rate: $name';
  }

  @override
  String get fareRateLocked => 'Rate locked at entry';

  @override
  String get errorInvalidPricingRule =>
      'Check the rule: some values are out of range.';

  @override
  String get errorDuplicatePricingRule =>
      'A rule with that name already exists.';

  @override
  String get errorPricingRuleNotFound => 'The rule no longer exists.';

  @override
  String get errorInvalidPricingSettings =>
      'Floor, ceiling or rounding out of range.';

  @override
  String get errorPricingSimulationTooLarge =>
      'Too many sessions: pick fewer days.';

  @override
  String get loyaltyTitle => 'Loyalty';

  @override
  String get loyaltyTabProgram => 'Program';

  @override
  String get loyaltyTabMembers => 'Members';

  @override
  String get loyaltyTabReport => 'Report';

  @override
  String get loyaltyEnabled => 'Program enabled';

  @override
  String get loyaltyVisitsRequired => 'Visits to earn';

  @override
  String get loyaltyRewardKind => 'Reward type';

  @override
  String get loyaltyKindFreeStay => 'Free stay';

  @override
  String get loyaltyKindFixed => 'Fixed discount';

  @override
  String get loyaltyRewardMax => 'Free stay cap';

  @override
  String get loyaltyRewardFixed => 'Discount value';

  @override
  String get loyaltyMinAmount => 'Minimum paid per visit';

  @override
  String get loyaltyMinMinutes => 'Minimum minutes per visit';

  @override
  String get loyaltyRedeemMode => 'Redemption';

  @override
  String get loyaltyModeAuto => 'Automatic';

  @override
  String get loyaltyModeOperator => 'Operator decides';

  @override
  String get loyaltyStackMerchant => 'Combine with merchant benefits';

  @override
  String get loyaltyValidDays => 'Reward validity (days)';

  @override
  String get loyaltySave => 'Save program';

  @override
  String get loyaltySaved => 'Program saved';

  @override
  String loyaltyVisitOf(int current, int total) {
    return 'Visit $current of $total';
  }

  @override
  String get loyaltyRewardAvailable => 'Reward available';

  @override
  String get loyaltyRewardEarned => 'Reward earned!';

  @override
  String get loyaltyUseReward => 'Use reward';

  @override
  String get loyaltyDontUseNow => 'Do not use now';

  @override
  String get loyaltyRewardLine => 'Loyalty reward';

  @override
  String loyaltyRewardExpires(String date) {
    return 'Expires $date';
  }

  @override
  String get loyaltyMembersEmpty => 'No members with visits yet';

  @override
  String get loyaltyEnableCta => 'Enable the program';

  @override
  String get loyaltySearchPlate => 'Search plate';

  @override
  String get loyaltyAdjust => 'Adjust progress';

  @override
  String get loyaltyAdjustDelta => 'Change (+/-)';

  @override
  String get loyaltyAdjustReason => 'Reason (required)';

  @override
  String get loyaltyReportMembers => 'Members';

  @override
  String get loyaltyReportCounted => 'Counted visits';

  @override
  String get loyaltyReportSkipped => 'Skipped visits';

  @override
  String get loyaltyReportEarned => 'Rewards earned';

  @override
  String get loyaltyReportRedeemed => 'Rewards redeemed';

  @override
  String get loyaltyReportDiscount => 'Discount given';

  @override
  String get loyaltyReportTopPlates => 'Top plates';

  @override
  String get loyaltySkip_pass => 'Monthly pass';

  @override
  String get loyaltySkip_lost_ticket => 'Lost ticket';

  @override
  String get loyaltySkip_exempt => 'Exempt';

  @override
  String get loyaltySkip_below_amount => 'Below minimum paid';

  @override
  String get loyaltySkip_below_minutes => 'Stay too short';

  @override
  String get loyaltySkip_same_day => 'Already counted today';

  @override
  String get loyaltySkip_reward_redeemed => 'Used a reward';

  @override
  String get loyaltySkip_error => 'Internal error';

  @override
  String get loyaltyRefreshReport => 'Refresh report';

  @override
  String get loyaltyCopyCsv => 'Copy CSV';

  @override
  String get loyaltyCsvCopied => 'CSV copied';

  @override
  String get loyaltySharePdf => 'Share PDF';

  @override
  String get errorLoyaltyDisabled => 'The loyalty program is disabled';

  @override
  String get errorLoyaltySettings => 'Check the program values';

  @override
  String get errorLoyaltyChoice => 'Invalid redemption option';

  @override
  String get errorNoRewardAvailable => 'This plate has no reward available';

  @override
  String get errorLoyaltyReason => 'Write a reason of 3 to 200 characters';

  @override
  String get errorLoyaltyAdjustRange =>
      'The adjustment would leave progress out of range';

  @override
  String get errorLoyaltyAccountNotFound => 'That plate has no loyalty account';

  @override
  String get loyaltyReportEmpty => 'No data in that period';

  @override
  String get navLoyalty => 'Loyalty';

  @override
  String get navInvoicing => 'Invoicing';

  @override
  String get invoicingTitle => 'Electronic invoicing';

  @override
  String get invoicingMode => 'Mode';

  @override
  String get invoicingModeOff => 'Off';

  @override
  String get invoicingModeOnRequest => 'On request';

  @override
  String get invoicingModeAlways => 'Always';

  @override
  String get invoicingSettings => 'Issuer data';

  @override
  String get invoicingNit => 'Issuer NIT';

  @override
  String get invoicingLegalName => 'Legal name';

  @override
  String get invoicingMunicipality => 'Municipality code';

  @override
  String get invoicingTaxRate => 'Tax rate (basis points)';

  @override
  String get invoicingPricesIncludeTax => 'Prices already include tax';

  @override
  String get invoicingResolutions => 'Numbering resolutions';

  @override
  String get invoicingResolutionAdd => 'Add resolution';

  @override
  String invoicingResolutionRemaining(int count) {
    return '$count numbers left';
  }

  @override
  String get invoicingDocuments => 'Documents';

  @override
  String get invoicingEmpty =>
      'No documents yet. Set up a resolution to begin.';

  @override
  String get invoicingStatusPending => 'Pending';

  @override
  String get invoicingStatusSent => 'Sent';

  @override
  String get invoicingStatusAccepted => 'Accepted';

  @override
  String get invoicingStatusRejected => 'Rejected';

  @override
  String get invoicingStatusFailed => 'Failed';

  @override
  String get invoicingRetry => 'Retry sending';

  @override
  String get invoicingCreditNote => 'Credit note';

  @override
  String get invoicingCreditReason => 'Credit note reason';

  @override
  String get invoicingIssue => 'Issue electronic invoice';

  @override
  String invoicingIssued(String number) {
    return 'Document created: $number';
  }

  @override
  String get invoicingNotConfigured =>
      'The invoicing provider is not configured; documents stay pending.';

  @override
  String get invoicingOnlineOnly => 'Requires a connection';

  @override
  String get fiscalCustomerSection => 'Invoice details (optional)';

  @override
  String get fiscalDocType => 'Document type';

  @override
  String get fiscalDocNumber => 'Document number';

  @override
  String get fiscalName => 'Name or company';

  @override
  String get fiscalEmail => 'Email';

  @override
  String get fiscalInvalidCustomer => 'Check the customer details';

  @override
  String get fiscalNotIssuedTitle =>
      'The payment is saved. The electronic invoice was not issued.';

  @override
  String get fiscalUnconfirmedTitle =>
      'The payment is saved. We could not confirm whether the electronic invoice was issued.';

  @override
  String get fiscalQueuedTitle =>
      'The payment is saved on this device. The electronic invoice was not issued.';

  @override
  String fiscalCustomerIgnoredTitle(String number) {
    return 'The payment is saved. Document $number was issued without the customer\'s data.';
  }

  @override
  String get fiscalRetryAction => 'Retry invoice';

  @override
  String get fiscalRetrying => 'Sending the electronic invoice again…';

  @override
  String get fiscalRetrySafe =>
      'You can retry here with the same data: it never creates two documents.';

  @override
  String get fiscalLaterSession =>
      'You can also issue it later: search the plate in History and tap \"Issue electronic invoice\".';

  @override
  String get fiscalLaterQueued =>
      'Once the payment syncs, search the plate in History and tap \"Issue electronic invoice\".';

  @override
  String get fiscalLaterPass =>
      'You can also issue it later in Monthly passes, under \"Payments without an invoice\".';

  @override
  String get fiscalServerPos =>
      'About 10 minutes after the payment, if there is no invoice, the system creates a POS document. From then on, invoicing with the customer\'s data needs a credit note.';

  @override
  String get fiscalServerPosOnly =>
      'If you do not issue it, the system creates the POS document about 10 minutes after the payment.';

  @override
  String get fiscalIgnoredSession =>
      'This payment already had that document. Ask an administrator for a credit note in Invoicing; then search the plate in History and tap \"Issue electronic invoice\".';

  @override
  String get fiscalIgnoredPass =>
      'This payment already had that document. Ask an admin for a credit note in Invoicing; then issue the invoice in Monthly passes, under \"Payments without an invoice\".';

  @override
  String fiscalCustomerData(String data) {
    return 'Customer data: $data';
  }

  @override
  String get fiscalServerPosUnlessSent =>
      'If the connection is not back in about 10 minutes, the system may first create a POS document without this data. An admin will get a notice.';

  @override
  String get fiscalKeptServer =>
      'The customer\'s data was saved. The system will try to issue the invoice with it for 30 days and will tell an admin if it fails.';

  @override
  String get fiscalKeptDevice =>
      'The customer\'s data was saved on this device. It will be sent with your user when there is a connection, and the system will issue the invoice with it.';

  @override
  String get fiscalNoticeTitle => 'Electronic invoice';

  @override
  String get fiscalUninvoicedTitle => 'Payments without an invoice';

  @override
  String fiscalUninvoicedPaid(String date) {
    return 'Paid on $date';
  }

  @override
  String get fiscalUninvoicedRequested => 'Customer data saved';

  @override
  String get fiscalConfigUnavailable =>
      'Invoicing is not available. Check the connection and try again.';

  @override
  String get entityFiscalRequest => 'Invoice data';

  @override
  String get fiscalPassNoticeTitle => 'Monthly pass invoice';

  @override
  String get receiptFiscalPending => 'Electronic document in process';

  @override
  String get notifTypeFiscalFailed => 'Electronic document problem';

  @override
  String get notifTypeFiscalResolutionLow => 'Numbering resolution running out';

  @override
  String get errorFiscalNotEnabled => 'Electronic invoicing is not enabled';

  @override
  String get errorFiscalResolutionMissing =>
      'There is no active numbering resolution';

  @override
  String get errorFiscalResolutionExpired =>
      'The numbering resolution has expired';

  @override
  String get errorFiscalResolutionExhausted =>
      'The authorized numbering is exhausted';

  @override
  String get errorFiscalSourceNotFound => 'The sale to invoice was not found';

  @override
  String get errorFiscalSourceNotBillable => 'This sale cannot be invoiced';

  @override
  String get errorInvalidFiscalCustomer => 'Invalid customer details';

  @override
  String get errorFiscalDocumentNotFound => 'Document not found';

  @override
  String get errorFiscalDocumentNotAccepted =>
      'Only an accepted document can be credited';

  @override
  String get errorFiscalDocumentAlreadyCredited =>
      'The document already has a credit note';

  @override
  String get errorInvalidFiscalStatus =>
      'The document is not in a retryable state';

  @override
  String get errorFiscalSettingsIncomplete =>
      'Complete NIT, legal name and municipality';

  @override
  String get errorFiscalDocumentImmutable =>
      'The document is already numbered and cannot be changed';

  @override
  String get fiscalInvoiceTitle => 'ELECTRONIC SALES INVOICE';

  @override
  String get fiscalPosTitle => 'POS EQUIVALENT DOCUMENT';

  @override
  String get fiscalCufe => 'CUFE';

  @override
  String get assistantTitle => 'Report assistant';

  @override
  String get assistantOpenTooltip => 'Ask the assistant';

  @override
  String get assistantInputHint => 'Ask about revenue, traffic or reservations';

  @override
  String get assistantSend => 'Send';

  @override
  String get assistantClear => 'New conversation';

  @override
  String get assistantEmptyTitle => 'Ask in plain language';

  @override
  String get assistantEmptyMessage =>
      'Figures come from your reports and each one shows its source.';

  @override
  String get assistantSuggestionsTitle => 'Try';

  @override
  String get assistantSuggestRevenueMonth =>
      'How much did motorcycles make last month?';

  @override
  String get assistantSuggestBusiestHour => 'What hour has the most entries?';

  @override
  String get assistantSuggestReservations =>
      'How many web bookings turned into a stay this month?';

  @override
  String get assistantSuggestCompare =>
      'How is revenue this week compared with last week?';

  @override
  String get assistantSuggestCash =>
      'Were there cash differences in the latest shift closes?';

  @override
  String get assistantSuggestFull => 'How full is the lot right now?';

  @override
  String get assistantPrivacyNote =>
      'Your question and aggregated report data are sent to the AI provider. Do not type plates or names.';

  @override
  String get assistantRedacted =>
      'We removed personal data from your question before sending it.';

  @override
  String assistantBudgetLeft(int count) {
    return '$count questions left today';
  }

  @override
  String get assistantThinking => 'Checking your reports…';

  @override
  String get assistantStop => 'Stop answer';

  @override
  String get assistantStopped => 'You stopped this answer.';

  @override
  String assistantToolRunning(String report) {
    return 'Checking $report…';
  }

  @override
  String assistantToolDone(String report) {
    return '$report: done';
  }

  @override
  String get assistantStatusNeedsClarification => 'I need one more detail';

  @override
  String get assistantStatusOutOfScope => 'Out of scope';

  @override
  String get assistantStatusNoData => 'No data for the period';

  @override
  String get assistantFigures => 'Figures';

  @override
  String get assistantSourceTitle => 'Where this figure comes from';

  @override
  String assistantSourceReport(String rpc) {
    return 'Report: $rpc';
  }

  @override
  String assistantSourceArgs(String args) {
    return 'Parameters: $args';
  }

  @override
  String assistantSourcePath(String path) {
    return 'Field: $path';
  }

  @override
  String assistantSourceRaw(String value) {
    return 'Value in the report: $value';
  }

  @override
  String get assistantVerified => 'Figure verified against the report';

  @override
  String get assistantUnverified => 'This figure could not be verified';

  @override
  String get assistantUndefinedValue => '—';

  @override
  String get assistantCopyAnswer => 'Copy answer';

  @override
  String get assistantCopyFigures => 'Copy figures (CSV)';

  @override
  String get assistantCopied => 'Copied to clipboard';

  @override
  String get assistantDisclaimer =>
      'AI-generated answer based on your reports. Check figures at their source.';

  @override
  String get assistantNotConfiguredTitle => 'The assistant is not enabled';

  @override
  String get assistantNotConfiguredMessage =>
      'The AI API key is missing on the server. See the secrets runbook.';

  @override
  String assistantPeriod(String start, String end) {
    return 'Period: $start to $end';
  }

  @override
  String get errorAiBudget => 'The assistant\'s daily limit was reached';

  @override
  String get errorAiUnavailable => 'The assistant is not available right now';

  @override
  String get errorAiTimeout => 'The assistant took too long. Try again';

  @override
  String get errorAiUpstream => 'The AI service did not respond. Try again';

  @override
  String get errorAiRefused => 'The assistant could not answer this question';

  @override
  String get errorAiAnswerInvalid => 'The answer failed figure verification';

  @override
  String get errorAiLimit => 'The question is too broad. Try a shorter period';

  @override
  String get errorAiQuestionInvalid => 'Write a valid question';

  @override
  String get damageTitle => 'Damage comparison';

  @override
  String get damageAdvisoryTitle => 'Advisory AI analysis';

  @override
  String get damageAdvisoryBody =>
      'It can miss damage or mistake reflections and dirt for damage. Verify each point on the vehicle: a person decides.';

  @override
  String get damageVerdictNone =>
      'No new damage detected in the compared photos';

  @override
  String get damageVerdictPossible => 'Possible new damage: verify';

  @override
  String get damageVerdictInsufficient => 'Not enough evidence to compare';

  @override
  String get damageClassPre => 'Pre-existing';

  @override
  String get damageClassNew => 'Possible new damage: verify';

  @override
  String get damageClassUncertain => 'Uncertain';

  @override
  String get damageRun => 'Compare with entry photos';

  @override
  String get damageRerun => 'Run again';

  @override
  String get damageRunning => 'Analyzing photos…';

  @override
  String get damageEmptyTitle => 'No comparison yet';

  @override
  String get damageEmptyNeedExit => 'Take exit photos at check-out to compare.';

  @override
  String get damageEmptyNeedEntry => 'This entry has no photos to compare.';

  @override
  String get damageNotConfigured => 'AI analysis is not enabled on the server.';

  @override
  String get damageReviewConfirm => 'Confirm';

  @override
  String get damageReviewDismiss => 'Dismiss';

  @override
  String get damageReviewNoteLabel => 'Note (required)';

  @override
  String get damageReviewAudited =>
      'The decision and note are recorded in the audit log.';

  @override
  String get damageExitSection => 'Exit photos (optional)';

  @override
  String get damageExitHint =>
      'They help settle damage claims. Use the same angles as at entry.';

  @override
  String get damageExitOffline => 'Exit photos need a connection.';

  @override
  String get damageExitSaved => 'Exit photos saved';

  @override
  String get damageExitFailed => 'Exit photos could not be saved';

  @override
  String get damageExitSkippedOffline =>
      'Exit registered offline: exit photos were not saved.';

  @override
  String get damageAddPhoto => 'Take photo';

  @override
  String damagePhotosMaxReached(int max) {
    return 'Maximum $max exit photos';
  }

  @override
  String damagePhotosCount(int count) {
    return '$count photo(s)';
  }

  @override
  String get errorInsufficientEvidence =>
      'Entry or exit photos are missing for the comparison';

  @override
  String get errorComparisonInProgress =>
      'An analysis is already running for this vehicle';

  @override
  String get errorComparisonExists =>
      'This exit was already analyzed; an admin can run it again';

  @override
  String get errorEvidenceUnreadable => 'The photos could not be read';

  @override
  String get errorEvidenceLimit => 'At most 5 exit photos per vehicle';

  @override
  String get errorFindingNotFound => 'Finding not found';

  @override
  String get errorComparisonNotFound => 'Comparison not found';

  @override
  String get navDevices => 'Devices';

  @override
  String get devicesTitle => 'Devices';

  @override
  String get devicesEmpty => 'No devices yet';

  @override
  String get devicesEmptyHint =>
      'Register a camera, barrier or hub to connect it.';

  @override
  String get devicesAdd => 'Register device';

  @override
  String get devicesKind => 'Type';

  @override
  String get devicesName => 'Name';

  @override
  String get devicesRate => 'Requests per minute';

  @override
  String get devicesStatusOnline => 'Online';

  @override
  String get devicesStatusOffline => 'Offline';

  @override
  String get devicesStatusNeverSeen => 'Never seen';

  @override
  String get devicesStatusDisabled => 'Disabled';

  @override
  String get devicesRotate => 'Rotate key';

  @override
  String get devicesKeyTitle => 'Save this key';

  @override
  String get devicesKeyHint =>
      'It will not be shown again. Configure it on the device.';

  @override
  String get devicesCopied => 'Copied';

  @override
  String get devicesEnable => 'Enable';

  @override
  String get devicesDisable => 'Disable';

  @override
  String get devicesRename => 'Rename';

  @override
  String get devicesDelete => 'Delete';

  @override
  String get devicesEvents => 'History';

  @override
  String get devicesOfflineMinutes => 'Minutes before offline';

  @override
  String get devicesSaved => 'Saved';

  @override
  String get devicesDeleteConfirm =>
      'The device will stop authenticating. Delete it?';

  @override
  String devicesLastSeen(String when) {
    return 'Last seen: $when';
  }

  @override
  String get devicesCameraDown => 'Online, but the camera gives no image';

  @override
  String devicesFirmware(String version) {
    return 'Firmware: $version';
  }

  @override
  String get errorInvalidDeviceKind => 'Invalid device type';

  @override
  String get errorInvalidDeviceName => 'Invalid device name';

  @override
  String get errorDeviceNameTaken => 'A device with that name already exists';

  @override
  String get errorDeviceLimit => 'At most 50 devices per lot';

  @override
  String get errorDeviceNotFound => 'Device not found';

  @override
  String get errorDeviceUnauthorized => 'Invalid device key';

  @override
  String get errorDeviceDisabled => 'The device is disabled';

  @override
  String get errorDeviceClockSkew => 'Device clock is off';

  @override
  String get errorDeviceReplay => 'Replayed request';

  @override
  String get errorDeviceRateLimited => 'Too many requests from the device';

  @override
  String get evidenceSectionEntry => 'Entry photos';

  @override
  String get evidenceSectionExit => 'Exit photos';

  @override
  String get damageCompareAction => 'Compare with entry photos';

  @override
  String guideNextPhoto(String slot) {
    String _temp0 = intl.Intl.selectLogic(slot, {
      'frontLeft': 'front-left corner',
      'frontRight': 'front-right corner',
      'rearRight': 'rear-right corner',
      'rearLeft': 'rear-left corner',
      'detail': 'close-up of any damage',
      'other': 'any',
    });
    return 'Next photo: $_temp0';
  }

  @override
  String get guideRules =>
      'About 3 m away, whole vehicle in frame, no backlight; repeat the same corners at exit.';

  @override
  String guideSlotChip(String slot) {
    String _temp0 = intl.Intl.selectLogic(slot, {
      'frontLeft': 'Front L',
      'frontRight': 'Front R',
      'rearRight': 'Rear R',
      'rearLeft': 'Rear L',
      'detail': 'Detail',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String get guideShowIllustration => 'See example';

  @override
  String get navGate => 'Gate';

  @override
  String get gateTitle => 'Detected plates';

  @override
  String get gateEmptyTitle => 'No plates to review';

  @override
  String get gateEmptyBody =>
      'When the camera reads a plate that needs your confirmation, it will appear here.';

  @override
  String get gateGoToCheckIn => 'Register entry';

  @override
  String get gateConfirmEntry => 'Confirm entry';

  @override
  String get gateDismiss => 'Dismiss';

  @override
  String get gateOpenCheckOut => 'Open check-out';

  @override
  String get gateConfirmTitle => 'Confirm plate';

  @override
  String get gateConfirmBody => 'Review the plate before opening the session.';

  @override
  String gateConfidence(int percent) {
    return 'Confidence $percent%';
  }

  @override
  String gateVotes(int count) {
    return '$count reads';
  }

  @override
  String gateDevice(String name) {
    return 'Camera $name';
  }

  @override
  String get gateSnapshotMissing => 'No image';

  @override
  String get gateNeedsConnection => 'Confirming needs a connection';

  @override
  String get gateConfirmed => 'Entry confirmed';

  @override
  String get gateDismissed => 'Read dismissed';

  @override
  String get gateDismissTitle => 'Dismiss read';

  @override
  String get gateDismissBody => 'Dismiss this read without opening a session?';

  @override
  String get gateReasonAssist => 'Assist mode';

  @override
  String get gateReasonLowConfidence => 'Low confidence';

  @override
  String get gateReasonUnknownPlate => 'Unregistered plate';

  @override
  String get gateReasonNoSystemOperator => 'No system operator';

  @override
  String get gateReasonDuplicateSession => 'Already has an open session';

  @override
  String get gateReasonLotFull => 'Lot full';

  @override
  String get gateReasonError => 'Could not register';

  @override
  String get gateReasonBlacklisted => 'Blacklisted vehicle';

  @override
  String get gateReasonExitUnpaid => 'Leaving with an unpaid session';

  @override
  String get gateReasonNoOpenSession => 'Leaving without an open session';

  @override
  String get gateReasonExitPaid => 'Exit already paid';

  @override
  String get gateSettingsTitle => 'Plate camera';

  @override
  String get gateModeLabel => 'Mode';

  @override
  String get gateModeAssist => 'Assist: the operator confirms every entry';

  @override
  String get gateModeAuto => 'Automatic: the camera registers the entry';

  @override
  String get gateModeAutoConfirm =>
      'In automatic mode a spoofed plate can open a session without anyone reviewing it. Enable it?';

  @override
  String get gateMinConfidence => 'Minimum confidence';

  @override
  String get gateAutoConfidence => 'Confidence for automatic mode';

  @override
  String get gateMinVotes => 'Minimum reads';

  @override
  String get gateVoteWindow => 'Read window (s)';

  @override
  String get gateCooldown => 'Pause between events of the same plate (s)';

  @override
  String get gateDefaultCategory => 'Category for new plates';

  @override
  String get gateActingUser => 'System operator';

  @override
  String get gateCameraDirection => 'Camera direction';

  @override
  String get gateDirectionEntry => 'Entry';

  @override
  String get gateDirectionExit => 'Exit';

  @override
  String get gateDirectionMissing => 'No direction assigned';

  @override
  String get gateSave => 'Save';

  @override
  String get gateSaved => 'Settings saved';

  @override
  String get gateNoCamerasTitle => 'No cameras registered';

  @override
  String get gateNoCamerasBody =>
      'Register a camera in Devices and assign it entry or exit.';

  @override
  String get gateGoToDevices => 'Go to Devices';

  @override
  String get gateSelectOption => 'Unassigned';

  @override
  String get gateModeAssistShort => 'Assist';

  @override
  String get gateModeAutoShort => 'Automatic';

  @override
  String get navBarrier => 'Barrier';

  @override
  String get barrierTitle => 'Barriers';

  @override
  String get barrierEmptyTitle => 'No barriers registered';

  @override
  String get barrierEmptyBody =>
      'Register a barrier under Devices to control it from here.';

  @override
  String get barrierOpen => 'Open barrier';

  @override
  String barrierOpenTitle(String name) {
    return 'Open $name';
  }

  @override
  String get barrierReasonLabel => 'Reason (required)';

  @override
  String get barrierReasonHint => 'e.g. Customer without ticket';

  @override
  String get barrierReasonInvalid => 'Enter a reason of 3 to 200 characters';

  @override
  String get barrierOpenConfirm =>
      'Who opened it and why will be recorded, and admins will be notified.';

  @override
  String get barrierOpening => 'Opening…';

  @override
  String get barrierOpened => 'Barrier opened';

  @override
  String barrierAlreadyOpened(String time) {
    return 'This opening was already done at $time. To open again, press Open barrier once more.';
  }

  @override
  String barrierOpenFailed(String reason) {
    return 'Could not open: $reason';
  }

  @override
  String get barrierOffline => 'Offline: use the barrier\'s key or remote';

  @override
  String get barrierDirectionEntry => 'Entry';

  @override
  String get barrierDirectionExit => 'Exit';

  @override
  String barrierLastCommand(String source, String when) {
    return 'Last command: $source · $when';
  }

  @override
  String get barrierSourceCheckin => 'Check-in';

  @override
  String get barrierSourcePaidExit => 'Paid exit';

  @override
  String get barrierSourcePass => 'Pass recognised';

  @override
  String get barrierSourceManual => 'Manual';

  @override
  String get barrierSourceOnlinePayment => 'Online payment';

  @override
  String get barrierStatusQueued => 'Queued';

  @override
  String get barrierStatusDelivered => 'Sent';

  @override
  String get barrierStatusExecuted => 'Executed';

  @override
  String get barrierStatusRejected => 'Rejected';

  @override
  String get barrierStatusExpired => 'Expired';

  @override
  String get barrierConfigTitle => 'Barrier settings';

  @override
  String get barrierConfigCamera => 'Paired camera';

  @override
  String get barrierConfigOpenOnCheckin => 'Open on check-in';

  @override
  String get barrierConfigOpenOnPaidExit => 'Open on paid exit';

  @override
  String get barrierConfigRuleNever => 'Never';

  @override
  String get barrierConfigRuleLpr => 'Camera only';

  @override
  String get barrierConfigRuleAlways => 'Always';

  @override
  String get barrierConfigPass => 'Open for pass holders at the entry';

  @override
  String get barrierConfigPassWarning =>
      'A spoofed plate with a valid pass could open it.';

  @override
  String get barrierConfigHold => 'Pulse length (ms)';

  @override
  String get barrierConfigMaxOpen => 'Maximum open time (s)';

  @override
  String get barrierConfigPostClear => 'Close delay after passing (ms)';

  @override
  String get barrierConfigTtl => 'Command lifetime (s)';

  @override
  String get barrierHistory => 'History';

  @override
  String get barrierHistoryEmpty => 'No commands recorded';

  @override
  String get barrierNeedsConnection => 'Opening the barrier needs a connection';

  @override
  String get notifTypeBarrierManual => 'Barrier opened manually';

  @override
  String get notifTypeBarrierFailed => 'Barrier did not open';

  @override
  String get notifTypeBarrierFault => 'Barrier alert';

  @override
  String get errorBarrierReason => 'Enter a reason of 3 to 200 characters';

  @override
  String get errorBarrierOffline => 'The barrier is offline';

  @override
  String get errorBarrierBusy =>
      'A command is already in progress for this barrier';

  @override
  String get errorBarrierRate => 'Too many manual openings; wait a moment';

  @override
  String get errorBarrierCommandNotFound => 'The command no longer exists';

  @override
  String get barrierSave => 'Save';

  @override
  String get barrierSaved => 'Settings saved';

  @override
  String get baySensorsTitle => 'Bay sensors';

  @override
  String get baySensorFree => 'Sensor: bay free';

  @override
  String get baySensorOccupied => 'Sensor: bay occupied';

  @override
  String get baySensorStale => 'Sensor: no recent data';

  @override
  String get baySensorFault => 'Sensor: fault';

  @override
  String get baySensorFlapping => 'Sensor: unstable readings';

  @override
  String get baySensorUnmapped => 'Sensor: no bay assigned';

  @override
  String get baySensorUnknown => 'Sensor: no reading';

  @override
  String get bayAlertsTitle => 'Bay discrepancies';

  @override
  String get bayAlertsHint =>
      'The sensor disagrees with the system. Informational: it never changes sessions or capacity.';

  @override
  String get bayAlertsEmpty => 'The sensors agree with the system.';

  @override
  String get bayAlertOccupiedUnassigned => 'Occupied without a session';

  @override
  String get bayAlertAssignedEmpty => 'Session without a vehicle';

  @override
  String get bayAlertOutOfService => 'Occupied while out of service';

  @override
  String get bayAlertDismiss => 'Dismiss';

  @override
  String get bayAlertDismissed => 'Discrepancy dismissed';

  @override
  String get baySensorSection => 'Bay sensor';

  @override
  String get baySensorNone => 'No sensor mapped';

  @override
  String get baySensorNoneHint =>
      'Map a hub channel to see the real occupancy.';

  @override
  String get baySensorMap => 'Map';

  @override
  String get baySensorUnmap => 'Unmap';

  @override
  String get baySensorUnmapTitle => 'Unmap the sensor';

  @override
  String get baySensorSelectTitle => 'Free sensors';

  @override
  String get baySensorSelectEmpty =>
      'No free sensors. Connect a hub or unmap another channel.';

  @override
  String get baySensorThreshold => 'Occupancy threshold';

  @override
  String get baySensorHysteresis => 'Hysteresis';

  @override
  String get baySensorSaveThreshold => 'Save threshold';

  @override
  String get baySensorSaved => 'Sensor updated';

  @override
  String get baySensorNoReport => 'No reports yet';

  @override
  String get baySensorTypeUltrasonic => 'Ultrasonic';

  @override
  String get baySensorTypeMagnetic => 'Magnetic';

  @override
  String get baySensorTypeContact => 'Contact';

  @override
  String get baySensorHealthOk => 'Healthy';

  @override
  String get baySensorHealthStale => 'Stale';

  @override
  String get baySensorHealthFault => 'Fault';

  @override
  String get baySensorHealthFlapping => 'Flapping';

  @override
  String get baySensorHealthUnmapped => 'Unmapped';

  @override
  String get baySensorHealthNeverSeen => 'Never seen';

  @override
  String get baySettingsTitle => 'Sensor settings';

  @override
  String get baySettingsDebounce => 'Debounce (s)';

  @override
  String get baySettingsStale => 'Stale after (min)';

  @override
  String get baySettingsFlap => 'Changes per hour to alert';

  @override
  String get baySettingsGrace => 'Mismatch grace (min)';

  @override
  String get baySettingsCooldown => 'Alert cooldown (min)';

  @override
  String get baySettingsHint =>
      'Sensors are advisory: they never change capacity or close sessions.';

  @override
  String get baySettingsSaved => 'Settings saved';

  @override
  String get baySensorAdminOnly => 'Only an administrator can map sensors';

  @override
  String bayAlertSince(int minutes) {
    return 'Open for $minutes min';
  }

  @override
  String baySensorUnmapBody(String code) {
    return 'The sensor will stop reporting bay $code. The bay keeps working without it.';
  }

  @override
  String baySensorChannel(int channel) {
    return 'Channel $channel';
  }

  @override
  String baySensorHub(String name) {
    return 'Hub $name';
  }

  @override
  String baySensorLastReport(String when) {
    return 'Last report $when';
  }

  @override
  String baySensorRaw(String value) {
    return 'Last value $value';
  }

  @override
  String baySensorFlaps(int count) {
    return '$count changes in the last hour';
  }

  @override
  String baySensorThresholdHint(String unit) {
    return '$unit; 0 uses the default';
  }

  @override
  String get errorSensorNotFound => 'The sensor no longer exists';

  @override
  String get errorSensorAlreadyMapped =>
      'That sensor is already mapped to another bay';

  @override
  String get errorSpotHasSensor => 'The bay already has a mapped sensor';

  @override
  String get errorMismatchNotFound => 'The discrepancy no longer exists';

  @override
  String get errorMismatchResolved => 'The discrepancy is already resolved';

  @override
  String get errorChannelLimit => 'The hub reached its limit of 64 channels';

  @override
  String get bayStateFree => 'Free';

  @override
  String get bayStateOccupied => 'Occupied';

  @override
  String get bayStateUnknown => 'No reading';

  @override
  String get errorInvalidTemplate => 'That message template is not valid';

  @override
  String get errorWhatsappRateLimit =>
      'The WhatsApp message limit was reached. Try again later';

  @override
  String get errorUsernameTaken => 'That username is already taken';

  @override
  String get errorLotRequired => 'Select a parking lot to continue';

  @override
  String get errorInvalidRole => 'The selected role is not valid';

  @override
  String get errorLotAccessDenied =>
      'You do not have access to this parking lot';

  @override
  String get errorReservationExists =>
      'There is already an active reservation for this plate';

  @override
  String get errorReservationLimit =>
      'The reservation limit was reached. Try again later';

  @override
  String get checkInOfflineHint =>
      'Offline: the check-in will be saved and sent when the network returns.';

  @override
  String get checkOutOfflineHint =>
      'Offline: the charge will be saved and sent when the network returns.';

  @override
  String checkOutQueued(String plate) {
    return 'Charge for $plate saved offline; it will sync when the network returns.';
  }

  @override
  String shellUnreadSemantics(int count) {
    return '$count unread';
  }

  @override
  String get shiftSurplus => 'Surplus';

  @override
  String get shiftShortfall => 'Shortfall';

  @override
  String shiftExpectedAfter(String amount) {
    return 'Expected cash after this movement: $amount';
  }

  @override
  String shiftWithdrawExceeds(String amount) {
    return 'The withdrawal exceeds the expected cash ($amount)';
  }

  @override
  String get shiftMoreActions => 'More actions';

  @override
  String get shiftCountHint =>
      'Count all the physical cash in the drawer, including the opening float.';

  @override
  String get settingsFixErrors => 'Fix the highlighted fields before saving';

  @override
  String get settingsSensitiveTitle => 'Confirm sensitive changes';

  @override
  String get settingsSensitiveCurrency =>
      'Changing the currency does not convert existing prices or records.';

  @override
  String settingsSensitiveMinVersion(String version) {
    return 'App versions older than $version will be blocked until they are updated.';
  }

  @override
  String get settingsSensitiveConfirm => 'Save anyway';

  @override
  String publicBookingChosenCategory(String name) {
    return 'Selected type: $name';
  }

  @override
  String get publicBookingPhoneHelper =>
      'We use it so you can look up or cancel your booking.';

  @override
  String publicBookingHoldUntil(String when) {
    return 'Your spot would be held until $when.';
  }

  @override
  String get publicBookingKeepCode =>
      'Keep this code: with your mobile number it lets you look up or cancel the booking.';

  @override
  String get publicBookingCopyCode => 'Copy code';

  @override
  String get publicBookingCodeCopied => 'Code copied';

  @override
  String get evidencePlateRequired =>
      'Enter the plate printed on the receipt to continue.';

  @override
  String get evidenceLoadFailed =>
      'We could not load the evidence. Check your connection and try again.';

  @override
  String evidencePhotoTaken(String when) {
    return 'Taken $when';
  }

  @override
  String evidencePhotoSemantics(int index, int total, String when) {
    return 'Photo $index of $total, taken $when. Tap to enlarge.';
  }

  @override
  String get evidenceViewerHint => 'Pinch to zoom';

  @override
  String get evidenceOpenOriginal => 'Open original';

  @override
  String get feedbackPickRating => 'Pick 1 to 5 stars to send your rating.';

  @override
  String get historySearchAction => 'Search plate';

  @override
  String get countryCo => 'Colombia';

  @override
  String get countryUs => 'United States';

  @override
  String get countryBr => 'Brazil';

  @override
  String get currencyBrl => 'Brazilian real (BRL)';

  @override
  String get settingsCountry => 'Country';

  @override
  String get settingsCountryHint =>
      'Sets the phone dialling code, plate formats and default time zone. Changing it proposes its currency.';

  @override
  String settingsCurrencyLocked(String reasons) {
    return 'The currency cannot change: this site already has $reasons. Stored amounts would lose their meaning.';
  }

  @override
  String get regionLockSessions => 'charges';

  @override
  String get regionLockShifts => 'cash shifts';

  @override
  String get regionLockPasses => 'monthly passes';

  @override
  String get regionLockTariffs => 'tariffs';

  @override
  String get regionLockPricingRules => 'pricing rules';

  @override
  String get regionLockMerchants => 'merchant agreements';

  @override
  String get regionLockLoyaltyRewards => 'loyalty rewards';

  @override
  String get settingsRegionOffline =>
      'Connect to change the country or currency.';

  @override
  String get settingsRegionFiscalOn =>
      'Electronic invoicing is on: turn it off to change the country or currency.';

  @override
  String get errorCurrencyLocked =>
      'The currency cannot change because this site already has activity or tariffs.';

  @override
  String get errorOnlinePaymentsUnavailable =>
      'Online payments are only available for sites in Colombia using pesos (COP).';

  @override
  String get errorFiscalUnavailable =>
      'Electronic invoicing (DIAN) is only available for sites in Colombia using pesos (COP).';

  @override
  String get errorInvalidCountry => 'Unsupported country.';

  @override
  String get errorInvalidCurrency => 'Unsupported currency.';

  @override
  String get invoicingColombiaOnly =>
      'Electronic invoicing (DIAN) is only available for sites in Colombia using pesos (COP).';

  @override
  String plateUnusualForCountry(String country) {
    return 'Unusual plate for $country. Double-check it; you can continue.';
  }

  @override
  String get bookingPhoneHintUs => '212 555 1234';

  @override
  String get bookingPhoneHintBr => '11 98765 4321';

  @override
  String get bookingErrorPhoneUs =>
      'Enter a valid US phone number (10 digits).';

  @override
  String get bookingErrorPhoneBr =>
      'Enter a valid Brazilian mobile: area code + 9 digits.';

  @override
  String bookingEstimate(int hours, String amount) {
    return 'Estimate for $hours h: $amount';
  }

  @override
  String get bookingEstimateNote =>
      'Reference price if you arrive now. The final charge depends on your actual stay.';

  @override
  String get notifTypeFeedbackLow => 'Low rating';

  @override
  String get settingsTimezone => 'Time zone';

  @override
  String get settingsTimezoneHint =>
      'Sets which day each record belongs to in reports, night rates and monthly passes.';

  @override
  String get settingsSensitiveTimezone =>
      'Changing the time zone moves the end of the business day: reports and night rates will use the new zone.';

  @override
  String get errorInvalidTimezone => 'Invalid time zone.';

  @override
  String get settingsBookingProtection => 'Web booking protection';

  @override
  String get settingsBookingCaptcha => 'Require a captcha to book';

  @override
  String get settingsBookingCaptchaHint =>
      'The customer completes a Cloudflare Turnstile check before booking online.';

  @override
  String get settingsBookingCaptchaMissingKey =>
      'It cannot be turned on: this version of the app has no Turnstile site key (TURNSTILE_SITE_KEY), so nobody could book online.';

  @override
  String get settingsBookingCaptchaBlocked =>
      'The captcha is on, but this version of the app has no Turnstile site key (TURNSTILE_SITE_KEY). Customers may be unable to book online: turn it off or ask for the key to be configured.';

  @override
  String get settingsBookingSecretMissing =>
      'It cannot be turned on: the server has no Turnstile secret key (TURNSTILE_SECRET_KEY), so it would refuse every web booking of this site. Ask for it to be configured and open Settings again.';

  @override
  String get settingsBookingSecretBlocked =>
      'The captcha is on, but the server has no Turnstile secret key (TURNSTILE_SECRET_KEY) and refuses every web booking of this site. Turn it off or ask for the key to be configured.';

  @override
  String get settingsBookingLimit => 'Web bookings per hour';

  @override
  String get settingsBookingLimitHint =>
      'Most online bookings the site accepts within one hour (1 to 1000).';

  @override
  String get settingsBookingLimitInvalid => 'Enter a number between 1 and 1000';

  @override
  String get settingsBookingSave => 'Save protection';

  @override
  String get settingsBookingSaved => 'Booking protection saved';

  @override
  String get settingsBookingEmpty =>
      'This site has no web booking settings yet.';

  @override
  String get settingsBookingConfirmTitle => 'Turn on the captcha?';

  @override
  String get settingsBookingConfirmBody =>
      'The app cannot check whether the server has the Turnstile secret key (TURNSTILE_SECRET_KEY). If it is missing or wrong, every online booking for this site will be blocked. Make a test booking after turning it on; you can turn it off here at any time.';

  @override
  String get settingsBookingConfirm => 'Turn on captcha';

  @override
  String errorWithdrawalExceedsCash(String amount) {
    return 'The withdrawal exceeds the cash of the shift. Available: $amount.';
  }

  @override
  String get errorExitMethodAdmin =>
      'Only an admin can close a stay as exempt, or as a monthly pass without a valid one. Choose another payment method or ask an admin for help.';

  @override
  String get checkoutAdminOnlyExempt =>
      'Only an admin can close a stay as exempt.';

  @override
  String get checkoutAdminOnlyNoPass =>
      'Only an admin can close a stay as exempt or as a monthly pass: no valid pass is on record. If the vehicle has one, it is applied when the exit is recorded.';

  @override
  String get syncExitNeedsAdmin =>
      'The exit was not recorded and the vehicle is still open: only an admin can close it as exempt, or as a monthly pass without a valid one. Ask an admin to close it in Check-out and discard this notice. If the customer paid, discard it and record the exit again with the payment method they used.';

  @override
  String get notifTypeExitBackdated => 'Back-dated exit';

  @override
  String get notifTypeExitFreeValidation => 'Free exit by validation';

  @override
  String get errorFiscalCustomerLost =>
      'The customer data typed for the invoice was not kept on this device. Ask for it again.';

  @override
  String checkOutLostTitle(String plate) {
    return 'Check the charge of $plate';
  }

  @override
  String get checkOutLostBody =>
      'The stay is already closed, but its receipt never reached this device.';

  @override
  String get checkOutLostAction => 'Get the receipt';

  @override
  String get alreadyStoredChangesLost =>
      'What you changed afterwards was not saved.';

  @override
  String checkInStoredTitle(String plate) {
    return '$plate was already registered';
  }

  @override
  String checkInStoredEntry(String time) {
    return 'The first attempt did get saved. Entry: $time';
  }

  @override
  String checkInStoredSpot(String spot) {
    return 'Spot: $spot';
  }

  @override
  String checkInStoredKeys(String answer) {
    return 'Left the keys: $answer';
  }

  @override
  String checkInStoredPhotos(String count) {
    return 'Photos saved: $count';
  }

  @override
  String get checkInStoredOpen => 'View the ticket';

  @override
  String get passPaymentStoredTitle => 'The payment was already registered';

  @override
  String passPaymentStoredBody(String amount, String method) {
    return 'The first attempt did get saved: $amount, $method.';
  }

  @override
  String get passReceiptTitle => 'Monthly pass receipt';

  @override
  String get passReceiptView => 'View receipt';

  @override
  String passReceiptViewOf(String plate) {
    return 'View the payment receipt of $plate';
  }

  @override
  String get passReceiptPlate => 'Plate';

  @override
  String get passReceiptHolder => 'Holder';

  @override
  String get passReceiptPeriod => 'Period';

  @override
  String get passReceiptCharge => 'Charge date';

  @override
  String get passReceiptPaidAt => 'Paid on';

  @override
  String get passReceiptNumber => 'Payment No.';

  @override
  String get passReceiptRegisteredBy => 'Registered by';

  @override
  String get passReceiptVoided =>
      'PAYMENT VOIDED: this receipt proves no payment';

  @override
  String get errorPassNotPaid => 'This monthly pass has no recorded payment';

  @override
  String get errorPassReceiptUnavailable =>
      'The server cannot reprint this receipt yet. Ask for it to be updated.';

  @override
  String get passFilters => 'Filters';

  @override
  String passFiltersCount(int count) {
    return 'Filters ($count)';
  }

  @override
  String passFiltersActive(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Filters, $count active',
      one: 'Filters, 1 active',
      zero: 'Filters',
    );
    return '$_temp0';
  }
}
