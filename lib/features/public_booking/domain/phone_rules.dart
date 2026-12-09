import '../../../core/region/country.dart';
import '../../../core/region/phone_rules.dart';

/// Mobile number of the lot's [country] (Colombia when unknown), in the
/// national form `public_create_reservation` stores so the per-phone guard
/// counts a customer once: CO 10 digits starting with 3 (optional `+57`),
/// US NANP 10 digits (optional `+1`), BR 11 digits with area code (optional
/// `+55`). `null` when it is not a mobile of that country.
String? normalizeMobilePhone(String raw, [Country country = Country.co]) =>
    PhoneRules.normalizeMobile(raw, country);
