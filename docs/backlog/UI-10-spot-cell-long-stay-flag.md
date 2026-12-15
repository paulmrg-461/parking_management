# UI-10: `SpotCellView` accepts a long-stay flag

Priority P3 | Size S | Depends on: none | Status: todo

## Goal
The bay map shows the long-stay (> 24 h) warning natively in `SpotCellView`
instead of an overlay.

## Context
`lib/features/home/presentation/widgets/spot_cell.dart` line ~75 wraps content
with `LongStayBadge(show: longStay, child: content)`
(`long_stay_badge.dart`, 44 lines). `SpotCellView` lives in the spots feature
(`grep -rn "class SpotCellView" lib`). The warning must never be colour-only
(icon + "Mas de 24 h" semantics).

## Scope
Touch: `SpotCellView` file, `spot_cell.dart`, `long_stay_badge.dart` (delete if
unused), tests.

## Steps
1. Test first: `SpotCellView(longStay: true)` exposes the warning icon and
   semantics label (reuse l10n `checkOutLongStay`).
2. Add `longStay` (default false) to `SpotCellView`, render icon inside it.
3. Replace the overlay in `spot_cell.dart`; remove `LongStayBadge` if no other
   user remains (`grep -rn LongStayBadge lib`).

## Acceptance criteria
- [ ] No overlay wrapper for the map; semantics unchanged.
- [ ] Tests green.

## Tests to add
`SpotCellView` widget test; adjust spot_cell tests.

## Commands to verify
```bash
flutter analyze
flutter test test/features/home test/features/spots
```

## Pitfalls
- Cells need >= 48 dp tap target and `FittedBox` with clamped text scaling.
