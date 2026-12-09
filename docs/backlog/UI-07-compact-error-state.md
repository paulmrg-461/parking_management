# UI-07: Compact inline `ErrorState`

Priority P2 | Size S | Depends on: none | Status: todo

## Goal
`ErrorState` gets a compact variant for card-sized areas, so bespoke failure
views can be deleted.

## Context
`lib/core/widgets/error_state.dart` (69 lines) is page-sized. The home
`OccupancyCard` has its own `_OccupancyFailure` (message + labelled
"Reintentar" button, live region) in
`lib/features/home/presentation/widgets/occupancy_card.dart`.

## Scope
Touch: `error_state.dart`, `occupancy_card.dart`, tests, `docs/ui-kit.md`.
Out of scope: other cards.

## Steps
1. Test first: `ErrorState.compact(message:, onRetry:)` renders one row/column
   with message and a `Reintentar` button (>= 48 dp), message in a live region.
2. Add a named constructor `ErrorState.compact` (no big icon, `Space.md` padding).
3. Replace `_OccupancyFailure` with it; delete the private widget.
4. Check other cards for the same pattern
   (`grep -rn "actionRetry" lib/features/home`) and migrate only if identical.

## Acceptance criteria
- [ ] `_OccupancyFailure` removed; occupancy tests green.
- [ ] Docs table in `ui-kit.md` mentions `compact`.

## Tests to add
`test/core/widgets/error_state_test.dart` (compact case).

## Commands to verify
```bash
flutter analyze
flutter test test/core/widgets test/features/home
```

## Pitfalls
- Keep the 4-state rule: error always has a retry action.
