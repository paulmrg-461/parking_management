import 'country.dart';

/// Mobile phone rules per lot country. Mirrors SQL `phone_local_for_country`
/// (0162): the national form is what the server stores and matches.
abstract final class PhoneRules {
  static final _patterns = {
    Country.co: RegExp(r'^3\d{9}$'),
    Country.us: RegExp(r'^[2-9]\d{2}[2-9]\d{6}$'),
    Country.br: RegExp(r'^[1-9]{2}9\d{8}$'),
  };

  /// National length, used to strip a leading dial code.
  static const _nationalLength = {
    Country.co: 10,
    Country.us: 10,
    Country.br: 11,
  };

  /// National mobile number of [country] in [raw] (dial code optional), or
  /// `null` when it is not a mobile of that country.
  static String? normalizeMobile(String raw, Country country) {
    var digits = raw.replaceAll(RegExp(r'\D'), '');
    final national = _nationalLength[country]!;
    if (digits.length == national + country.dialCode.length &&
        digits.startsWith(country.dialCode)) {
      digits = digits.substring(country.dialCode.length);
    }
    return _patterns[country]!.hasMatch(digits) ? digits : null;
  }

  /// International digits (no `+`) for WhatsApp: dial code + national.
  static String e164Digits(String national, Country country) =>
      '${country.dialCode}$national';
}
