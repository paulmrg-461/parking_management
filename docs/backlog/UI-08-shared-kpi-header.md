# UI-08: Move `KpiHeader` to `core/widgets`

Priority P3 | Size S | Depends on: none | Status: todo

## Goal
The icon + title header repeated by dashboard cards is a shared widget.

## Context
`lib/features/home/presentation/widgets/kpi_header.dart` (63 lines) is used by
`capacity_card.dart`, `inside_card.dart`, `occupancy_card.dart`,
`today_card.dart`. Reports/shifts dashboards could reuse it. It overlaps with
`SectionHeader` (`lib/core/widgets/section_header.dart`): decide by reading both;
if `SectionHeader` can express it with a parameter, extend that instead and
delete `KpiHeader`.

## Scope
Touch: `kpi_header.dart` (move or delete), the 4 cards, `section_header.dart`
if extended, tests, `docs/ui-kit.md`.

## Steps
1. Read both widgets; write the difference in your answer.
2. Test first for the chosen widget (icon, title, optional trailing).
3. Move/extend; fix imports with `grep -rn "kpi_header" lib test`.
4. Add to the ui-kit table.

## Acceptance criteria
- [ ] One header widget for these cases; home cards unchanged visually.

## Tests to add
Widget test under `test/core/widgets`.

## Commands to verify
```bash
flutter analyze
flutter test test/core/widgets test/features/home
```

## Pitfalls
- Do not import from `features/` in core.
