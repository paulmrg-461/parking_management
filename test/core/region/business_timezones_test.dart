import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/region/business_timezones.dart';
import 'package:parking_management/core/region/country.dart';

void main() {
  test('Success: every country offers its default zone first', () {
    for (final country in Country.values) {
      expect(businessTimezonesFor(country).first, country.defaultTimezone);
    }
  });

  test('Success: a zone set on the server is kept, without duplicates', () {
    expect(businessTimezonesFor(Country.co, current: 'America/Lima'), [
      'America/Lima',
      'America/Bogota',
    ]);
    expect(businessTimezonesFor(Country.co, current: 'America/Bogota'), [
      'America/Bogota',
    ]);
  });
}
