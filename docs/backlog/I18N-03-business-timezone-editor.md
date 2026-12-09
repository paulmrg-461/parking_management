# I18N-03: edit the business timezone from the app

Priority P3 | Size M | Depends on: none | Status: todo

## Goal
A lot admin can pick the lot's `business_timezone` (IANA name) in Ajustes.

## Context
- `parking_settings.business_timezone` drives business dates in SQL
  (`0145_business_date_jobs.sql`, billing/reports). Country changes move it
  only while it still equals the old country's default (`0161`).
- The settings page (`lib/features/settings/presentation/settings_page.dart`,
  region fields in `widgets/settings_region_fields.dart`) shows country and
  currency but not the timezone.

## Scope
Settings entity/DTO/mapper (check whether the field is already mapped),
settings page region section, l10n ES/EN, tests. Server: validate the name
(`pg_timezone_names`) if not already validated; new migration only if needed.

## Steps
1. Tests first: picker lists zones for the lot's country first (CO:
   America/Bogota; BR: America/Sao_Paulo, America/Manaus, ...; US:
   America/New_York, America/Chicago, America/Denver, America/Los_Angeles,
   ...), saving sends the value, an invalid name is rejected by the server.
2. Add the field to the region section with helper text explaining it
   changes business dates and reports.
3. Disable it offline like country/currency.

## Acceptance criteria
- [ ] Timezone editable, persisted and validated server-side.
- [ ] `flutter test test/features/settings` and SQL suite green.

## Commands to verify
```bash
flutter test test/features/settings
flutter analyze lib/features/settings
sh docs/backlog/run-sql-suite.sh
```
