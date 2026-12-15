# ARC-10: Split `settings_page.dart` (~930 lines)

Priority P2 | Size L | Depends on: none (coordinate with the currency agent: it edits settings) | Status: todo

## Goal
`settings_page.dart` becomes a thin shell; each section is its own widget with
a controller holder, no function over 20 lines.

## Context
`lib/features/settings/presentation/settings_page.dart` is 929 lines; the form
body is one method. Already extracted: `settings_validators.dart`,
`widgets/{settings_branding_cards, settings_save_bar, settings_section_index,
map_maintenance_note}`. It still imports `SpotRepository` (see ARC-03). The
currency/country agent is modifying settings in parallel: re-read the file
and the git log immediately before starting, and do this task only after
their change is merged.

## Scope
Touch: `settings_page.dart`, new files under `lib/features/settings/presentation/`
and `widgets/`, tests. Out of scope: new settings fields, behavior changes,
restyling.

## Steps
1. Read the file; list sections (billing, grace, online payments, notifications,
   map, branding, ...) by `grep -n "SectionHeader" settings_page.dart`.
2. Create `SettingsControllers` (one class holding every `TextEditingController`
   and toggle, with `dispose()` and `load(ParkingSettings)` and `toSettings()`).
   Test it first (round-trip load -> toSettings equals input).
3. For each section create `widgets/settings_<section>_section.dart` receiving
   `SettingsControllers` and callbacks. Move one section per commit; run the
   settings tests after each.
4. Keep the validators, save bar, leave-confirm and "invalid field" snack
   behavior untouched.
5. Reduce `settings_page.dart` to scaffold + form key + section list.

## Acceptance criteria
- [ ] `settings_page.dart` under 300 lines; no new file over 300 lines.
- [ ] `settings_page_test.dart` incl. "the whole form fits 360 dp" passes.
- [ ] No visual change.

## Tests to add
`settings_controllers_test.dart`; keep the page tests.

## Commands to verify
```bash
flutter analyze
flutter test test/features/settings
```

## Pitfalls
- Every `DropdownButtonFormField` needs `isExpanded: true` (docs/ui-kit.md).
- Dispose all controllers exactly once.
- Do not break `ensureVisible` on the first invalid field.
