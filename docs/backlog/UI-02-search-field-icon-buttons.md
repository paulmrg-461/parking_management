# UI-02: SearchField clear/keypad buttons use `AppIconButton`

Priority P2 | Size S | Depends on: none | Status: todo

## Goal
The clear and keypad buttons in `SearchField` meet the 48 dp touch target.

## Context
`lib/core/widgets/search_field.dart` lines ~132-145 use raw `IconButton`
(40 dp default) for the keypad and clear actions; `PlateInputField` already
uses `AppIconButton` (`lib/core/widgets/app_icon_button.dart`, required
tooltip, 48 dp).

## Scope
Touch: `search_field.dart`, `test/core/widgets/search_field_test.dart`.
Out of scope: UI-03 (autofocus/Enter contract).

## Steps
1. Read `app_icon_button.dart` for the constructor.
2. Test first: with `tester.getSize(find.byTooltip(...))` both buttons are
   at least 48x48; also run `androidTapTargetGuideline`.
3. Swap the two `IconButton`s for `AppIconButton` keeping tooltips
   (`plateKeypadTooltip`, `MaterialLocalizations.deleteButtonTooltip`).
4. Make sure the `suffixIcon` Row does not overflow at 360 dp.

## Acceptance criteria
- [ ] No `IconButton(` left in `search_field.dart`.
- [ ] Both buttons >= 48x48 in a test.
- [ ] No overflow at 360 dp width.

## Tests to add
Size + guideline test above.

## Commands to verify
```bash
flutter analyze
flutter test test/core/widgets
```

## Pitfalls
- Check all pages that embed `SearchField` still lay out (run
  `flutter test test/features/check_out test/features/records`).
