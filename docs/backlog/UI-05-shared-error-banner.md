# UI-05: Shared live-region `ErrorBanner`

Priority P2 | Size S | Depends on: none | Status: todo

## Goal
One banner widget for errors that have no field of their own, announced by
screen readers.

## Context
Duplicates: `lib/features/public_booking/presentation/widgets/booking_error_banner.dart`
(47 lines, `BookingErrorBanner`: `Semantics(liveRegion: true)`, errorContainer,
icon + text) and `lib/features/feedback/presentation/widgets/feedback_inline_error.dart`
(38 lines, `FeedbackInlineError`).

## Scope
Touch: new `lib/core/widgets/error_banner.dart`, both files above (delete or
make them typedef-free), their call sites, tests. Out of scope: `ErrorState`
(UI-07).

## Steps
1. Test first: banner renders message, has `liveRegion` semantics, uses
   `onErrorContainer` for contrast (`textContrastGuideline`).
2. Create `ErrorBanner(message)` from the booking version.
3. Replace the two widgets and update imports
   (`grep -rn "BookingErrorBanner\|FeedbackInlineError" lib test`).
4. Add a row to the building-blocks table in `docs/ui-kit.md`.

## Acceptance criteria
- [ ] Old classes removed; no dead code.
- [ ] A test asserts the live region.

## Tests to add
`test/core/widgets/error_banner_test.dart`.

## Commands to verify
```bash
flutter analyze
flutter test test/core/widgets test/features/public_booking test/features/feedback
```

## Pitfalls
- No literal sizes: use `Space`/`Radii` tokens.
