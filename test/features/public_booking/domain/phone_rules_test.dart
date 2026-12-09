import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/region/country.dart';
import 'package:parking_management/features/public_booking/domain/entities/public_booking.dart';
import 'package:parking_management/features/public_booking/domain/phone_rules.dart';

void main() {
  test('Success: a 10-digit mobile is accepted as is', () {
    expect(normalizeMobilePhone('3001112233'), '3001112233');
    expect(normalizeMobilePhone('300 111 2233'), '3001112233');
  });

  test('Success: the +57 country code is stripped', () {
    expect(normalizeMobilePhone('+57 300 111 2233'), '3001112233');
    expect(normalizeMobilePhone('573001112233'), '3001112233');
  });

  test('Failure: landlines, short numbers and foreign codes are rejected', () {
    expect(normalizeMobilePhone(''), isNull);
    expect(normalizeMobilePhone('300111223'), isNull);
    expect(normalizeMobilePhone('6011234567'), isNull);
    expect(normalizeMobilePhone('123'), isNull);
    expect(normalizeMobilePhone('+1 305 555 1234'), isNull);
    expect(normalizeMobilePhone('30011122334'), isNull);
  });

  countryRules();
}

void countryRules() {
  test('Success: Brazilian and US mobiles in their lots', () {
    expect(
      normalizeMobilePhone('+55 11 98765-4321', Country.br),
      '11987654321',
    );
    expect(normalizeMobilePhone('(212) 555-1234', Country.us), '2125551234');
  });

  test('Failure: a Colombian mobile is not valid in a Brazilian lot', () {
    expect(normalizeMobilePhone('3001112233', Country.br), isNull);
  });

  test('Security: availability without a country falls back to Colombia', () {
    final availability = PublicBookingAvailability.fromJson(const {
      'lot': {'id': 1, 'name': 'Lot'},
    });
    final brazilian = PublicBookingAvailability.fromJson(const {
      'lot': {'id': 2, 'name': 'Lote', 'country': 'BR', 'currency': 'BRL'},
    });

    expect(availability.country, Country.co);
    expect(brazilian.country, Country.br);
    expect(brazilian.currency, 'BRL');
  });
}
