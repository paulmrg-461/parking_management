import 'country.dart';

/// Zones offered for a lot of [country], the usual one first. [current] is
/// always included, so a zone set on the server is never lost by the picker.
List<String> businessTimezonesFor(Country country, {String current = ''}) {
  final zones = _zones[country]!;
  return [
    if (current.isNotEmpty && !zones.contains(current)) current,
    ...zones,
  ];
}

const _zones = {
  Country.co: ['America/Bogota'],
  Country.us: [
    'America/New_York',
    'America/Chicago',
    'America/Denver',
    'America/Phoenix',
    'America/Los_Angeles',
    'America/Anchorage',
    'Pacific/Honolulu',
  ],
  Country.br: [
    'America/Sao_Paulo',
    'America/Bahia',
    'America/Fortaleza',
    'America/Recife',
    'America/Belem',
    'America/Cuiaba',
    'America/Campo_Grande',
    'America/Manaus',
    'America/Porto_Velho',
    'America/Boa_Vista',
    'America/Rio_Branco',
    'America/Noronha',
  ],
};
