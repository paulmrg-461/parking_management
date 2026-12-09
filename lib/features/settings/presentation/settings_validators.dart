import '../../../core/l10n/l10n.dart';

/// Pure field validators for the settings form (null means valid).
final websitePattern = RegExp(
  r'^(https?://)?[\w-]+(\.[\w-]+)+(:\d+)?(/.*)?$',
  caseSensitive: false,
);

/// Zero-capacity means "no limit", so an out-of-service count only makes
/// sense (and is only bounded) when the group has a configured capacity.
String? outOfServiceError(
  String? value,
  String capacityText,
  AppLocalizations l10n,
) {
  final spaces = int.tryParse((value ?? '0').trim());
  if (spaces == null || spaces < 0 || spaces > 10000) {
    return l10n.invalidAmount;
  }
  final capacity = int.tryParse(capacityText.trim()) ?? 0;
  if (capacity > 0 && spaces > capacity) {
    return l10n.settingsOutOfServiceTooMany;
  }
  return null;
}

String? capacityError(String? value, AppLocalizations l10n) {
  final spaces = int.tryParse((value ?? '0').trim());
  return spaces == null || spaces < 0 || spaces > 10000
      ? l10n.invalidAmount
      : null;
}

String? passCadenceError(String? value, AppLocalizations l10n) {
  final text = (value ?? '').trim();
  if (text.isEmpty) {
    return null;
  }
  final parts = text.split(',');
  final valid =
      parts.length <= 5 &&
      parts.every((part) {
        final days = int.tryParse(part);
        return days != null && days >= 0 && days <= 30;
      });
  return valid ? null : l10n.settingsPassRenewalCadenceInvalid;
}

String? emergencyPhoneError(String? value, AppLocalizations l10n) {
  final text = (value ?? '').trim();
  if (text.isEmpty) {
    return null;
  }
  final digits = text.replaceAll(RegExp(r'\D'), '');
  return digits.length >= 3 && digits.length <= 15
      ? null
      : l10n.errorInvalidEmergencyPhone;
}

String? minVersionError(String? value, AppLocalizations l10n) {
  final text = (value ?? '').trim();
  if (text.isEmpty) {
    return null;
  }
  return RegExp(r'^\d+\.\d+(\.\d+)?$').hasMatch(text)
      ? null
      : l10n.settingsMinVersionInvalid;
}
