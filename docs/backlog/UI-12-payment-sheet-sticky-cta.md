# UI-12: Payment dialog as bottom sheet with sticky "Cobrar $X" on phones

Priority P3 | Size L | Depends on: design decision | Status: done

## Goal
On phones the payment flow scrolls less and the primary action is always
visible.

## Context
`lib/features/check_out/presentation/payment_method_dialog.dart` is an
`AlertDialog(scrollable: true)` that grows long on phones (method picker, cash
box with `Exacto` + bills chips, change, online box, offline hint). The UX
audit recommends a bottom sheet / full-screen layout with a sticky
`Cobrar $X` button. Rules in `docs/ui-kit.md`: the button names the amount,
shows a 20x20 progress while the server call runs, ignores re-entrant taps,
cash input autofocuses and confirms on keyboard done.

## Decisions (2026-12-15)
1. Phones only (`width < 600`); desktop keeps the centered `AlertDialog`.
2. `showModalBottomSheet(isScrollControlled: true, useSafeArea: true)` with
   the shared content column.
3. The change/cash summary stays in the scrollable content; the sticky bar
   only shows Cancel and the `Cobrar $X` primary action (with the same
   `checkout_confirm` key).

## Scope
Touch: `payment_method_dialog.dart`, widgets under `check_out/presentation/widgets/`
(`cash_payment_box`, `payment_method_picker`, `online_paid_box`), tests.
Out of scope: payment logic (ARC-04).

## Steps (after the decision)
1. Test first at 360x640 with 1.6x text: the primary button is visible without
   scrolling and shows the amount via `Money` (never hand-formatted).
2. Extract the content into `PaymentFlowContent` reused by both containers.
3. Add the sheet container with `viewInsetsOf(context).bottom` padding and a
   sticky bottom bar (`SafeArea` + `Space.md`).
4. Keep keys and semantics used by existing tests.

## Acceptance criteria
- [x] Decision recorded in this file.
- [x] Sticky action visible on 360x640; no overflow at 1.6x text.
- [x] Desktop behavior unchanged (if so decided).

## Tests to add
Widget test at 360x640 and at desktop width.

## Commands to verify
```bash
flutter analyze
flutter test test/features/check_out
```

## Pitfalls
- Offline hint ("guardada sin conexion") and cash disabled-offline rules stay.
