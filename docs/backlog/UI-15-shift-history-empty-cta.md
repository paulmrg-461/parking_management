# UI-15: Call to action on the empty shift history

Priority P3 | Size S | Depends on: none | Status: todo

## Goal
The empty shift-history view offers an explicit next action.

## Context
`lib/features/shifts/presentation/shift_page.dart` lines ~177-185 render
`EmptyState(icon: Icons.point_of_sale_outlined, message: l10n.shiftHistoryEmpty)`
with no action (AGENTS.md: the empty state needs a CTA). History is admin-only
and filterable by date range (`shiftHistoryClearFilter`).

## Scope
Touch: `shift_page.dart`, l10n if a new label is needed, tests.

## Steps
1. Decide the CTA by state: if a date filter is active -> "Clear filter"
   (`shiftHistoryClearFilter` exists) that resets the filter; if no filter
   and no shift open -> "Open shift" (reuse existing open-shift l10n/action).
2. Test first for both cases.
3. Pass `action:` to `EmptyState` accordingly.

## Acceptance criteria
- [ ] Both CTA cases tested; action target >= 48 dp.
- [ ] Open-shift CTA disabled offline (shift actions never run offline).

## Tests to add
Two widget tests in `test/features/shifts`.

## Commands to verify
```bash
flutter analyze
flutter test test/features/shifts
```

## Pitfalls
- Non-admins do not see the history; do not add a CTA to hidden UI.
