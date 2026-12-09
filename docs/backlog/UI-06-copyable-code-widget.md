# UI-06: `CopyableCode` widget

Priority P2 | Size S | Depends on: none | Status: todo

## Goal
A single widget that shows a short code large, with a copy button and a hint,
reusable by booking confirmation and lookup.

## Context
`lib/features/public_booking/presentation/widgets/booking_confirmation.dart`
renders the booking code large with a copy button and a keep-this-code hint;
`booking_lookup_card.dart` also deals with the code. Other places that show
copyable tokens (pass codes, receipt links) can adopt it later.

## Scope
Touch: new `lib/core/widgets/copyable_code.dart`, `booking_confirmation.dart`,
tests, `docs/ui-kit.md`. Out of scope: other screens.

## Steps
1. Read `booking_confirmation.dart`; extract the code block.
2. Test first: tapping the copy button puts the code on the clipboard
   (`tester.binding.defaultBinaryMessenger` mock for `Clipboard.setData`) and
   shows a confirmation snack/announcement (existing l10n key; reuse it).
3. Implement `CopyableCode({code, hint})`: monospace tabular style via
   `PlateText.styleFor`-like token (never hand-set `fontFamily`), `AppIconButton`
   with tooltip, `Semantics(label: code)`.
4. Replace the inline code in `booking_confirmation.dart`.

## Acceptance criteria
- [ ] Booking confirmation looks/behaves the same.
- [ ] Copy test passes; target >= 48 dp.

## Tests to add
`test/core/widgets/copyable_code_test.dart`.

## Commands to verify
```bash
flutter analyze
flutter test test/core/widgets test/features/public_booking
```

## Pitfalls
- Do not log or send the code anywhere.
- New strings only through `.arb` + `flutter gen-l10n`.
