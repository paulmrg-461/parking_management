# UI-04: Shared `PlateGate` card

Priority P2 | Size M | Depends on: none | Status: todo

## Goal
One reusable card that asks the customer for the plate before showing evidence
or feedback, replacing the two near-duplicates.

## Context
`lib/features/evidence/presentation/widgets/evidence_plate_gate.dart` (151
lines, `EvidencePlateGate`) and
`lib/features/feedback/presentation/widgets/feedback_plate_gate.dart` (106
lines, `FeedbackPlateGate`) both render: title, helper, plate field, empty-plate
field error, submit button with progress, error banner. Note: the legacy plate
path may disappear (SEC-07); the gate stays useful as a second factor, so the
widget must not assume a path.

## Scope
Touch: new `lib/core/widgets/plate_gate.dart`, the two gate files (become thin
wrappers or are deleted), their pages (`public_evidence_page.dart`,
`public_feedback_page.dart`), tests. Out of scope: server contracts.

## Steps
1. Diff the two files (`diff` them) and list what differs (texts, button
   label, error mapping).
2. Test first: `PlateGate` shows a field error when submitted empty, shows a
   spinner and disables the button while `busy`, shows `errorMessage` in a
   live region, calls `onSubmit(plate)` with the normalized plate.
3. Implement `PlateGate({title, helper, submitLabel, busy, errorMessage,
   onSubmit})` using `PlateInputField`, tokens and `context.l10n` only.
4. Replace the two widgets; keep text strings via parameters from each page.
5. Delete dead code and the old widget tests (migrate their assertions).

## Acceptance criteria
- [ ] One gate implementation under `lib/core/widgets`.
- [ ] Both public pages work as before (existing page tests pass).
- [ ] Semantics: error is a live region; button >= 48 dp.

## Tests to add
`test/core/widgets/plate_gate_test.dart`.

## Commands to verify
```bash
flutter analyze
flutter test test/features/evidence test/features/feedback test/core/widgets
```

## Pitfalls
- Public pages have no account: do not import auth code.
- Keep autofill/`TextInputAction.done` behavior.
