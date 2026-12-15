# ARC-11: Shorten the long build methods in home widgets

Priority P2 | Size M | Depends on: none | Status: todo

## Goal
`build` methods in the five widgets below are at most 20 lines, by extracting
private widgets (mechanical move only).

## Context
Clean Code rule: functions <= 20 lines (AGENTS.md). Files (line counts today):
`lib/features/home/presentation/widgets/trend_card.dart` (162),
`setup_checklist_card.dart` (175), `slot_cell.dart` (219), `session_sheet.dart`
(173), `slot_board_view.dart` (134).

## Scope
Touch: these 5 files (+ new sibling files if a widget is reused). Out of scope:
behavior, styling, tokens (UI-09).

## Steps
1. For each file, find `build` and other methods over 20 lines
   (`awk` or by eye).
2. Extract sub-trees into small `StatelessWidget` classes (not helper methods
   returning widgets) with `const` constructors.
3. Do not change widget keys, semantics labels or tap targets.
4. Run the file's tests after each file; commit per file.

## Acceptance criteria
- [ ] No method over 20 lines in the 5 files.
- [ ] Existing semantics tests (`androidTapTargetGuideline`,
      `labeledTapTargetGuideline`) still pass.
- [ ] Rendered output unchanged.

## Tests to add
None unless a widget gains a new public constructor.

## Commands to verify
```bash
flutter analyze
flutter test test/features/home
```

## Pitfalls
- Slot cells use `MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3)` +
  `FittedBox`; keep that wrapper.
- Do not rename the barrel files `dashboard_widgets.dart`/`slot_board_card.dart`.
