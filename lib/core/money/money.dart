import 'currency.dart';

/// Ambient money formatting for the active site. The app has exactly one
/// active lot at a time, so the currency is configured when its settings load
/// (and after saving Ajustes); every amount in the UI/PDF/thermal receipts goes
/// through these helpers.
class Money {
  Money._();

  static Currency _currency = Currency.cop;

  static Currency get currency => _currency;

  /// Called by [BrandingCubit] whenever the site settings are (re)loaded.
  static void configure(Currency currency) {
    _currency = currency;
  }

  /// `$5.000` (COP) / `US$50.00` (USD) / `R$ 50,00` (BRL). Minor units.
  static String format(int minor) => formatAs(_currency.code, minor);

  /// Same as [format] but for an explicit site currency (public pages that do
  /// not load the admin settings, receipts from another lot, ...).
  static String formatAs(String? currencyCode, int minor) {
    final currency = Currency.fromCode(currencyCode);
    final sign = minor < 0 ? '-' : '';
    return '$sign${currency.prefix}${_digits(currency, minor.abs())}';
  }

  /// Editable text for a money input: `5000` / `50.00` / `50,50` (no symbol
  /// or grouping; the currency's own decimal separator).
  static String input(int minor) {
    if (_currency.decimals == 0) {
      return '$minor';
    }
    return _plain(minor, _currency.decimalSeparator);
  }

  /// Parses operator input (accepts `.`/`,` decimals and thousands grouping)
  /// into minor units of the ambient currency. `null` when there is no number.
  static int? parse(String? value) => parseAs(_currency.code, value);

  /// [parse] for an explicit currency. The currency's decimal separator wins
  /// (`1.234,56` is BRL cents); otherwise the last separator followed by at
  /// most [Currency.decimals] digits is the decimal one.
  static int? parseAs(String? currencyCode, String? value) {
    final currency = Currency.fromCode(currencyCode);
    var text = (value ?? '').trim();
    final negative = text.startsWith('-');
    text = text.replaceAll(RegExp(r'[^0-9.,]'), '');
    if (!RegExp(r'[0-9]').hasMatch(text)) {
      return null;
    }
    final parts = currency.decimals == 0
        ? (_onlyDigits(text), '')
        : _split(text, currency);
    final major = int.tryParse(parts.$1.isEmpty ? '0' : parts.$1);
    if (major == null) {
      return null;
    }
    final fraction = int.tryParse(parts.$2.padRight(currency.decimals, '0'));
    final minor = major * currency.scale + (fraction ?? 0);
    return negative ? -minor : minor;
  }

  /// Whole major units, for CSV/spreadsheet exports (`50.50` for USD/BRL).
  static String major(int minor) {
    if (_currency.decimals == 0) {
      return '$minor';
    }
    return _plain(minor, '.');
  }

  /// (integer digits, fraction digits) of a decimal currency input.
  static (String, String) _split(String text, Currency currency) {
    final own = _fractionAfter(
      text,
      text.lastIndexOf(currency.decimalSeparator),
    );
    if (own != null) {
      return own;
    }
    final lastDot = text.lastIndexOf('.');
    final lastComma = text.lastIndexOf(',');
    return _fractionAfter(text, lastDot > lastComma ? lastDot : lastComma) ??
        (_onlyDigits(text), '');
  }

  /// Splits at [index] when 1..2 digits follow it; `null` means "grouping".
  static (String, String)? _fractionAfter(String text, int index) {
    if (index < 0) {
      return null;
    }
    final tail = _onlyDigits(text.substring(index + 1));
    if (tail.isEmpty || tail.length > 2) {
      return null;
    }
    return (_onlyDigits(text.substring(0, index)), tail);
  }

  static String _onlyDigits(String value) =>
      value.replaceAll(RegExp(r'[^0-9]'), '');

  static String _plain(int minor, String decimalSeparator) {
    final negative = minor < 0;
    final abs = minor.abs();
    return '${negative ? '-' : ''}${abs ~/ 100}$decimalSeparator'
        '${(abs % 100).toString().padLeft(2, '0')}';
  }

  /// Grouped digits with the currency's separators (no sign, no symbol).
  static String _digits(Currency currency, int abs) {
    if (currency.decimals == 0) {
      return _group('$abs', currency.groupSeparator);
    }
    final cents = (abs % 100).toString().padLeft(2, '0');
    return '${_group('${abs ~/ 100}', currency.groupSeparator)}'
        '${currency.decimalSeparator}$cents';
  }

  static String _group(String integer, String separator) {
    final buffer = StringBuffer();
    for (var i = 0; i < integer.length; i++) {
      if (i > 0 && (integer.length - i) % 3 == 0) {
        buffer.write(separator);
      }
      buffer.write(integer[i]);
    }
    return buffer.toString();
  }
}
