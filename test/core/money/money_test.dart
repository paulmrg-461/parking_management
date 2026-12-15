import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/money/currency.dart';
import 'package:parking_management/core/money/money.dart';
import 'package:parking_management/core/utils/cop_formatter.dart';

void main() {
  tearDown(() => Money.configure(Currency.cop));

  test('Success: COP formats and parses whole pesos', () {
    Money.configure(Currency.cop);

    expect(Money.format(5000), r'$5.000');
    expect(Money.format(1500000), r'$1.500.000');
    expect(Money.format(-2500), r'-$2.500');
    expect(Money.parse('5.000'), 5000);
    expect(Money.parse('5,000'), 5000);
    expect(Money.input(5000), '5000');
    expect(CopFormatter.format(5000), r'$5.000');
  });

  test('Success: USD formats cents with US grouping', () {
    Money.configure(Currency.usd);

    expect(Money.format(5000), r'US$50.00');
    expect(Money.format(5050), r'US$50.50');
    expect(Money.format(123456789), r'US$1,234,567.89');
    expect(Money.format(-5050), r'-US$50.50');
    expect(Money.parse('50.50'), 5050);
    expect(Money.parse('50,50'), 5050);
    expect(Money.parse('1,234.56'), 123456);
    expect(Money.parse('1.234,56'), 123456);
    expect(Money.parse('50'), 5000);
    expect(Money.input(5050), '50.50');
    expect(Money.major(5050), '50.50');
    // Public pages format with the summary currency, not the ambient one.
    expect(Money.formatAs('usd', 5050), r'US$50.50');
    expect(Money.formatAs('EUR', 5000), r'$5.000');
  });

  test('Success: BRL formats reais with Brazilian separators', () {
    Money.configure(Currency.brl);

    expect(Money.format(123456), r'R$ 1.234,56');
    expect(Money.format(123456789), r'R$ 1.234.567,89');
    expect(Money.format(0), r'R$ 0,00');
    expect(Money.format(5), r'R$ 0,05');
    expect(Money.format(-1250), r'-R$ 12,50');
    expect(Money.formatAs('brl', 5050), r'R$ 50,50');
    expect(Money.input(5050), '50,50');
    expect(Money.input(-5), '-0,05');
    // Exports stay machine-readable.
    expect(Money.major(5050), '50.50');
  });

  test('Success: BRL parses the decimal comma and dot grouping', () {
    Money.configure(Currency.brl);

    expect(Money.parse('1.234,56'), 123456);
    expect(Money.parse(r'R$ 1.234,56'), 123456);
    expect(Money.parse('12,5'), 1250);
    expect(Money.parse('1.234'), 123400);
    expect(Money.parse('1.234.567'), 123456700);
    expect(Money.parse('50'), 5000);
    expect(Money.parse('-12,50'), -1250);
    expect(Money.parse('0,00'), 0);
    // A typed dot with two decimals still reads as cents.
    expect(Money.parse('12.50'), 1250);
  });

  test(
    'Success: explicit currency formats independently of the ambient one',
    () {
      Money.configure(Currency.cop);

      expect(Money.formatAs('BRL', 123456), r'R$ 1.234,56');
      expect(Money.formatAs('USD', 123456), r'US$1,234.56');
      expect(Money.formatAs('COP', 1234567), r'$1.234.567');
      expect(Money.parseAs('BRL', '1.234,56'), 123456);
      expect(Money.parseAs('USD', '1,234.56'), 123456);
      expect(Money.parseAs('COP', '1.234'), 1234);
    },
  );

  test('Failure: empty or symbol-only input has no amount', () {
    Money.configure(Currency.usd);

    expect(Money.parse(''), isNull);
    expect(Money.parse(r'US$'), isNull);
  });

  test('Failure: BRL input without digits has no amount', () {
    Money.configure(Currency.brl);

    expect(Money.parse(r'R$'), isNull);
    expect(Money.parse(',,'), isNull);
    expect(Money.parse(null), isNull);
  });

  test('Success: each currency declares its separators and cash', () {
    expect(Currency.brl.symbol, r'R$');
    expect(Currency.brl.decimals, 2);
    expect(Currency.brl.groupSeparator, '.');
    expect(Currency.brl.decimalSeparator, ',');
    expect(Currency.usd.groupSeparator, ',');
    expect(Currency.cop.groupSeparator, '.');
    expect(Currency.brl.denominations.first, 20000);
    expect(Currency.brl.denominations.last, 5);
  });

  test('Security: the currency code falls back to COP', () {
    expect(Currency.fromCode('brl'), Currency.brl);
    expect(Currency.fromCode('usd'), Currency.usd);
    expect(Currency.fromCode('EUR'), Currency.cop);
    expect(Currency.fromCode(null), Currency.cop);
  });
}
