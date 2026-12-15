# UI-18: Slot group header says "N libres"

Priority P3 | Size S | Depends on: none | Status: todo (verify first)

## Goal
The slot-grid group header is unambiguous at a glance ("3 libres", not "3/10").

## Context
The audit flagged the "free / capacity" group header as ambiguous. The l10n
key `slotBoardFree` ("{count} libres") already exists and is used in
`lib/features/home/presentation/widgets/slot_board_view.dart:68`. Check
`slot_group_section.dart` (and `slot_cells_grid.dart`) for the group header:
`grep -n "capacity\|/" lib/features/home/presentation/widgets/slot_group_section.dart`.

## Scope
Touch: `slot_group_section.dart`, l10n only if a plural/total key is needed,
tests.

## Steps
1. If the group header already uses `slotBoardFree`, set status `done` and stop.
2. Test first: header text contains "3 libres" for 3 free bays; semantics label
   also says total ("de 10").
3. Show `slotBoardFree(free)` as the visible text; put the total in the
   semantics label only.

## Acceptance criteria
- [ ] Visible text "N libres" in es and the English equivalent.

## Tests to add
Widget test for the group header.

## Commands to verify
```bash
flutter gen-l10n
flutter analyze
flutter test test/features/home
```

## Pitfalls
- Zero free bays: say "Lleno" style (existing key `capacityFull` or similar,
  grep l10n) rather than "0 libres" only if the app already does so elsewhere.
