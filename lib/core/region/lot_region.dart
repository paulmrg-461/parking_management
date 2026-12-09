import 'country.dart';

/// Ambient country of the active lot, configured next to `Money` by the
/// branding cubit (the app has one active lot at a time).
class LotRegion {
  LotRegion._();

  static Country _country = Country.co;

  static Country get country => _country;

  static void configure(Country country) {
    _country = country;
  }
}
