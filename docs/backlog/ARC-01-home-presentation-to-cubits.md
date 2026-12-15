# ARC-01: Home presentation must not import domain repositories

Priority P2 | Size M | Depends on: none | Status: todo

## Goal
Files under `lib/features/home/presentation` talk only to cubits/use cases,
never to `ReservationRepository` directly.

## Context
Layer rule (AGENTS.md section 2): presentation -> application -> domain. Today
these 11 home files import
`reservations/domain/repositories/reservation_repository.dart` (verified):
`home_page.dart`, and under `widgets/`: `hold_sheet.dart`, `holds_strip.dart`,
`slot_board_card.dart`, `slot_board_view.dart`, `slot_cell.dart`,
`slot_cells_grid.dart`, `slot_group_section.dart`, `slot_sheets.dart`,
`spot_cell.dart`, `spot_map.dart`. They pass the repository down the widget
tree and call it from sheets (create/release hold). That makes widgets hard to
test and breaks the layering. Find the live list with:
`grep -rln "reservation_repository.dart" lib/features/home/presentation`.

## Scope
Touch: files above; `lib/features/reservations/application/` (a cubit or use
cases such as `SpotHoldsCubit` / `CreateHold` / `ReleaseHold` if missing; check
what exists first with `ls lib/features/reservations/application`);
`lib/app/di/` registration; matching tests.
Out of scope: other features (ARC-02/ARC-03), any visual change, `check_in_page.dart`.

## Steps
1. List every call the home widgets make on the repository
   (`grep -rn "repository\.\|reservations\." lib/features/home/presentation`).
2. For each call, find or add a method on an existing cubit/use case in
   `reservations/application`. Cubits extend `ResilientCubit`. Max 2
   parameters per function (AGENTS.md); group extra args in a small value
   object.
3. Write a `bloc_test` per new method first (success, failure -> error state,
   and an unauthorized/other-lot case when applicable).
4. Make the widgets receive the cubit through `BlocProvider`/`context.read`
   instead of a repository constructor parameter. Remove the repository
   parameter from constructors, one widget at a time (leaf widgets first:
   `spot_cell`, `slot_cell`; then groups; then `slot_board_view`/`home_page`).
5. Register new cubits/use cases in `lib/app/di/` exactly like their siblings
   (`grep -rn "ReservationsCubit" lib/app/di`).
6. Update widget tests under `test/features/home` that built widgets with a
   repository: provide the cubit with a mocktail fake instead.
7. Confirm the grep from Context returns nothing.

## Acceptance criteria
- [ ] `grep -rn "domain/repositories" lib/features/home/presentation` has no hit.
- [ ] `grep -rn "serviceLocator" lib/features/home/presentation` has no hit.
- [ ] No behavior or visual change; all `test/features/home` tests pass.
- [ ] New cubit methods have success + failure tests.

## Tests to add
`test/features/reservations/application/*_test.dart` for each new method;
update `test/features/home/**` widget tests.

## Commands to verify
```bash
flutter analyze
flutter test test/features/home test/features/reservations
```

## Pitfalls
- Do not move logic into widgets "to simplify". Logic goes down into cubits.
- Do not rename public widgets: `dashboard_widgets.dart` and
  `slot_board_card.dart` are barrels imported by tests.
- Keep every touch target at least `Layout.minTouch` (48 dp).
