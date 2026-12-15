import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/money/currency.dart';
import 'package:parking_management/core/region/country.dart';
import 'package:parking_management/core/region/lot_region.dart';
import 'package:parking_management/core/region/phone_rules.dart';
import 'package:parking_management/core/region/plate_rules.dart';

void main() {
  tearDown(() => LotRegion.configure(Country.co));

  group('Country', () {
    test('Success: each country proposes its currency, dial code and zone', () {
      expect(Country.co.defaultCurrency, Currency.cop);
      expect(Country.us.defaultCurrency, Currency.usd);
      expect(Country.br.defaultCurrency, Currency.brl);
      expect(Country.co.dialCode, '57');
      expect(Country.us.dialCode, '1');
      expect(Country.br.dialCode, '55');
      expect(Country.br.defaultTimezone, 'America/Sao_Paulo');
      expect(Country.us.defaultTimezone, 'America/New_York');
    });

    test('Security: unknown or missing codes fall back to Colombia', () {
      expect(Country.fromCode('br'), Country.br);
      expect(Country.fromCode('AR'), Country.co);
      expect(Country.fromCode(null), Country.co);
    });

    test('Success: the ambient region follows the active lot', () {
      LotRegion.configure(Country.br);

      expect(LotRegion.country, Country.br);
    });
  });

  group('PhoneRules', () {
    test('Success: national mobiles with or without the dial code', () {
      expect(
        PhoneRules.normalizeMobile('+57 300 111 2233', Country.co),
        '3001112233',
      );
      expect(
        PhoneRules.normalizeMobile('3001112233', Country.co),
        '3001112233',
      );
      expect(
        PhoneRules.normalizeMobile('+1 (212) 555-1234', Country.us),
        '2125551234',
      );
      expect(
        PhoneRules.normalizeMobile('+55 11 98765-4321', Country.br),
        '11987654321',
      );
      expect(PhoneRules.e164Digits('11987654321', Country.br), '5511987654321');
    });

    test('Failure: numbers of another country or landlines are rejected', () {
      expect(PhoneRules.normalizeMobile('6011234567', Country.co), isNull);
      expect(PhoneRules.normalizeMobile('3001112233', Country.us), isNull);
      expect(PhoneRules.normalizeMobile('1133334444', Country.br), isNull);
      expect(PhoneRules.normalizeMobile('', Country.br), isNull);
    });

    test('Security: digits beyond the rule never pass as a valid mobile', () {
      expect(PhoneRules.normalizeMobile('573001112233999', Country.co), isNull);
      expect(
        PhoneRules.normalizeMobile('<script>3001112233', Country.co),
        '3001112233',
      );
    });
  });

  group('PlateRules', () {
    test('Success: usual plates of each country', () {
      expect(PlateRules.isTypical('ABC123', Country.co), isTrue);
      expect(PlateRules.isTypical('ABC12D', Country.co), isTrue);
      expect(PlateRules.isTypical('ABC1D23', Country.br), isTrue);
      expect(PlateRules.isTypical('ABC1234', Country.br), isTrue);
      expect(PlateRules.isTypical('7ABC123', Country.us), isTrue);
      expect(PlateRules.isTypical('AB', Country.us), isTrue);
    });

    test('Failure: unusual plates are flagged (advisory only)', () {
      expect(PlateRules.isTypical('R12345', Country.co), isFalse);
      expect(PlateRules.isTypical('ABC123', Country.br), isFalse);
      expect(PlateRules.isTypical('ABCDEFGHI', Country.us), isFalse);
      expect(PlateRules.isTypical('', Country.co), isFalse);
    });

    test('Security: normalization keeps CO hyphens, strips them for BR/US', () {
      expect(PlateRules.normalize(' abc 123 ', Country.co), 'ABC123');
      expect(PlateRules.normalize('abc-123', Country.co), 'ABC-123');
      expect(PlateRules.normalize('abc-1d23', Country.br), 'ABC1D23');
      expect(PlateRules.normalize('7ab.c-12', Country.us), '7ABC12');
    });
  });
}
