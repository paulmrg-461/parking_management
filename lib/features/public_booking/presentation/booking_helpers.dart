import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/error/failure.dart';
import '../../../core/region/country.dart';
import '../../../core/l10n/failure_messages.dart';
import '../../../core/l10n/l10n.dart';

IconData groupIcon(String group) => switch (group) {
  'car' => Icons.directions_car_outlined,
  'moto' => Icons.two_wheeler_outlined,
  _ => Icons.local_shipping_outlined,
};

String categoryLabel(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) {
    return '—';
  }
  return trimmed[0].toUpperCase() + trimmed.substring(1);
}

/// Example number in the lot country's national format.
String bookingPhoneHint(AppLocalizations l10n, Country country) =>
    switch (country) {
      Country.co => l10n.bookingPhoneHint,
      Country.us => l10n.bookingPhoneHintUs,
      Country.br => l10n.bookingPhoneHintBr,
    };

/// What a valid mobile looks like in the lot country.
String bookingPhoneError(AppLocalizations l10n, Country country) =>
    switch (country) {
      Country.co => l10n.bookingErrorPhone,
      Country.us => l10n.bookingErrorPhoneUs,
      Country.br => l10n.bookingErrorPhoneBr,
    };

Future<void> callPhone(String phone) async {
  final digits = phone.replaceAll(RegExp(r'[^\d+]'), '');
  if (digits.isEmpty) {
    return;
  }
  try {
    await launchUrl(Uri.parse('tel:$digits'));
  } catch (_) {
    // A device without a dialer simply does nothing.
  }
}

/// One dialog for both cancel paths (confirmation screen and lookup).
Future<bool> confirmCancel(BuildContext context, String plate) async {
  final l10n = context.l10n;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(l10n.bookingCancelTitle),
      content: Text(l10n.bookingCancelBody(plate)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(l10n.bookingCancel),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

String bookingErrorText(AppLocalizations l10n, Failure? failure) {
  if (failure == null) {
    return l10n.errorUnknown;
  }
  return switch (failure.code) {
    'CategoryFullError' || 'ParkingFullError' => l10n.bookingErrorFull,
    'ReservationExistsError' => l10n.bookingErrorExists,
    'ReservationLimitError' => l10n.bookingErrorLimit,
    'ReservationNotFoundError' => l10n.bookingErrorNotFound,
    'VehicleAlreadyInsideError' => l10n.bookingErrorInside,
    'InvalidReservationWindowError' => l10n.bookingErrorWindow,
    'InvalidPhoneError' => l10n.bookingErrorPhone,
    'InvalidNameError' => l10n.bookingErrorName,
    'InvalidPlateError' => l10n.bookingErrorPlate,
    'LotNotFoundError' => l10n.bookingErrorLot,
    'BookingThrottledError' => l10n.bookingErrorThrottled,
    'CaptchaRequiredError' => l10n.bookingCaptchaRequired,
    'CaptchaExpiredError' => l10n.bookingCaptchaExpired,
    'CaptchaFailedError' => l10n.bookingCaptchaFailed,
    'CaptchaUnavailableError' ||
    'BookingUnavailableError' => l10n.bookingCaptchaUnavailable,
    _ => l10n.publicFailure(failure),
  };
}
