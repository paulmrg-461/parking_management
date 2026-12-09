/// Supported site currencies. Amounts are integers in the currency's **minor
/// unit** (COP pesos, USD cents, BRL centavos); the currency decides how to
/// show/parse them. The format follows the lot currency, never the UI
/// language (`R$ 1.234,56` on an English UI too).
enum Currency {
  cop('COP', r'$', 0, groupSeparator: '.', decimalSeparator: ','),
  usd('USD', r'US$', 2, groupSeparator: ',', decimalSeparator: '.'),
  brl(
    'BRL',
    r'R$',
    2,
    groupSeparator: '.',
    decimalSeparator: ',',
    spacedSymbol: true,
  );

  const Currency(
    this.code,
    this.symbol,
    this.decimals, {
    required this.groupSeparator,
    required this.decimalSeparator,
    this.spacedSymbol = false,
  });

  final String code;
  final String symbol;
  final int decimals;
  final String groupSeparator;
  final String decimalSeparator;

  /// `R$ 10,00` (Brazilian convention) vs `$10.000` / `US$10.00`. A plain
  /// space, not U+00A0: thermal printer code pages mangle the latter.
  final bool spacedSymbol;

  int get scale => decimals == 0 ? 1 : 100;

  /// `R$ ` / `$` / `US$`: what precedes the digits.
  String get prefix => spacedSymbol ? '$symbol ' : symbol;

  /// Cash denominations in minor units, biggest first.
  List<int> get denominations => switch (this) {
    Currency.cop => const [
      100000,
      50000,
      20000,
      10000,
      5000,
      2000,
      1000,
      500,
      200,
      100,
    ],
    Currency.usd => const [
      10000,
      5000,
      2000,
      1000,
      500,
      200,
      100,
      25,
      10,
      5,
      1,
    ],
    Currency.brl => const [
      20000,
      10000,
      5000,
      2000,
      1000,
      500,
      200,
      100,
      50,
      25,
      10,
      5,
    ],
  };

  static Currency fromCode(String? code) => switch (code?.toUpperCase()) {
    'USD' => Currency.usd,
    'BRL' => Currency.brl,
    _ => Currency.cop,
  };
}
