# ARC-13: CheckInFormController

Priority P2 | Size M | Depends on: none (do after ARC-02 if both are open) | Status: todo

## Goal
Pull holds, photo capture and form fields out of `_CheckInPageState` into a
`CheckInFormController`, leaving the State to lifecycle and layout.

## Context
`lib/features/check_in/presentation/check_in_page.dart` is 750 lines; the
UX audit noted the State "still owns many concerns (holds, capture)".
Already extracted: `widgets/check_in_helpers.dart`, `plate_memory.dart`, the
submit bar and photo widgets.

## Scope
Touch: `check_in_page.dart`, new `check_in_form_controller.dart` in
`check_in/presentation/` (a `ChangeNotifier`, UI-local, no repositories),
tests. Out of scope: cubit logic, ARC-02 injection work, visuals.

## Steps
1. Test first (`check_in_form_controller_test.dart`): plate normalization,
   category selection, hold selection, photo add/remove, `canSubmit` rules,
   `reset()`.
2. Move fields and their mutators from the State to the controller; the State
   listens with `ListenableBuilder`.
3. Keep `TextEditingController`/`FocusNode` ownership in the controller with
   one `dispose()`.
4. Re-run page tests; fix setup only.

## Acceptance criteria
- [ ] `check_in_page.dart` under 500 lines.
- [ ] No behavior change (existing page tests green unchanged except setup).
- [ ] Controller disposed once; no leak warnings in tests.

## Tests to add
Controller unit tests (step 1).

## Commands to verify
```bash
flutter analyze
flutter test test/features/check_in
```

## Pitfalls
- Enter-to-register rules (never for unknown plate, plate already inside, or
  stale lookup) must stay exactly as they are.
- `client_entry_time` is captured at confirmation, not in the controller init.
