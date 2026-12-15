import '../money/currency.dart';

/// Supported lot countries (ISO 3166-1 alpha-2). The country drives defaults
/// and validation (currency proposal, phone dial code, plate formats,
/// business timezone); the UI language is independent of it.
enum Country {
  co('CO', '57', Currency.cop, 'America/Bogota'),
  us('US', '1', Currency.usd, 'America/New_York'),
  br('BR', '55', Currency.brl, 'America/Sao_Paulo');

  const Country(
    this.code,
    this.dialCode,
    this.defaultCurrency,
    this.defaultTimezone,
  );

  final String code;

  /// International dialling prefix without `+` (`57`, `1`, `55`).
  final String dialCode;
  final Currency defaultCurrency;
  final String defaultTimezone;

  /// Electronic invoicing (DIAN) and the Wompi gateway exist only here.
  bool get isColombia => this == Country.co;

  static Country fromCode(String? code) => switch (code?.toUpperCase()) {
    'US' => Country.us,
    'BR' => Country.br,
    _ => Country.co,
  };
}
