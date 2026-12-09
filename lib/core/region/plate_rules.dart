import 'country.dart';

/// Licence-plate conventions per lot country. Advisory only: the desk is
/// never blocked (trailers, diplomatic and old plates exist), and the server
/// keeps accepting any 3-20 character plate.
abstract final class PlateRules {
  static final _typical = {
    // Cars ABC123; motorcycles ABC12D (and the older ABC12).
    Country.co: RegExp(r'^[A-Z]{3}\d{3}$|^[A-Z]{3}\d{2}[A-Z]?$'),
    // Mercosur ABC1D23 and the previous ABC1234.
    Country.br: RegExp(r'^[A-Z]{3}\d[A-Z]\d{2}$|^[A-Z]{3}\d{4}$'),
    // States differ: 2 to 8 letters or digits.
    Country.us: RegExp(r'^[A-Z0-9]{2,8}$'),
  };

  /// Upper case without whitespace; BR/US also drop hyphens and dots (they
  /// are decoration there). CO keeps today's exact behaviour.
  static String normalize(String raw, Country country) {
    final compact = raw.replaceAll(RegExp(r'\s'), '').toUpperCase();
    return country == Country.co
        ? compact
        : compact.replaceAll(RegExp(r'[-.·]'), '');
  }

  static bool isTypical(String plate, Country country) =>
      _typical[country]!.hasMatch(plate);
}
