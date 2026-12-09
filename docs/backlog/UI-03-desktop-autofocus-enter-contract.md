# UI-03: `isDesktopLike` in core + shared Enter-to-submit / autofocus contract

Priority P2 | Size M | Depends on: UI-02 | Status: todo

## Goal
One definition of "keyboard-first platform" and one contract for
`PlateInputField` and `SearchField`: autofocus on desktop, Enter submits.

## Context
- `isDesktopLike` lives in `lib/features/check_in/presentation/widgets/check_in_helpers.dart`
  (line ~39; used by `check_in_page.dart`).
- `SearchField` re-implements it as `static bool get _desktop` (line ~74) and
  uses `autofocus: _desktop` (line ~120).
- `PlateInputField` has `autofocus` (default false) and `onSubmitted`, but no
  documented Enter contract; callers wire it by hand.

## Scope
Touch: new `lib/core/utils/platform_hints.dart` (or similar) exporting
`isDesktopLike`; `check_in_helpers.dart` (re-export or delete the getter),
`search_field.dart`, `plate_input_field.dart`, `check_in_page.dart`, tests.
Out of scope: changing which screens autofocus.

## Steps
1. Test first for the new getter using `debugDefaultTargetPlatformOverride`
   (linux/macos/windows -> true, android/ios -> false); `kIsWeb` cannot be
   overridden in tests, so keep it as a separate param-free branch.
2. Create the core file; move the getter; update imports (`grep -rn "isDesktopLike" lib`).
3. `SearchField`: delete `_desktop`, use `isDesktopLike`.
4. `PlateInputField`: add `autofocusOnDesktop` (bool, default false) so callers
   do not need `autofocus: isDesktopLike`; document in the class comment that
   Enter calls `onSubmitted`. Keep `autofocus` working.
5. Add a widget test: Enter key on each field calls `onSubmitted` once.
6. Document the contract in `docs/ui-kit.md` (one bullet).

## Acceptance criteria
- [ ] Exactly one `isDesktopLike` definition (`grep -rn "bool get isDesktopLike" lib`).
- [ ] Enter-to-submit test passes for both fields.
- [ ] Check-in behavior unchanged.

## Tests to add
`test/core/utils/platform_hints_test.dart`, field tests in `test/core/widgets`.

## Commands to verify
```bash
flutter analyze
flutter test test/core test/features/check_in
```

## Pitfalls
- core must not import from `features/`.
- Reset `debugDefaultTargetPlatformOverride` to null in the test (a pending
  override fails the test).
