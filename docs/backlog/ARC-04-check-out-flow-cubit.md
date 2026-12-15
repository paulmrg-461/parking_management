# ARC-04: CheckOutFlowCubit

Priority P2 | Size L | Depends on: ARC-02 | Status: todo

## Goal
Move the check-out orchestration (preview, merchant validations, fiscal
document, exit evidence) out of `_CheckOutPageState` into a
`CheckOutFlowCubit`; the page only renders state and forwards events.

## Context
`lib/features/check_out/presentation/check_out_page.dart` (~636 lines) holds the
sequencing state in the `State` class: it loads the fare preview, applies
merchant/loyalty validation, issues the fiscal document and attaches exit
photos, using `serviceLocator` lookups (cleaned in ARC-02). A cubit makes the
order testable and gives the merchant idempotency slot (ARC-05) a home.
Existing pieces: `application/check_out_cubit.dart`, `check_out_vehicle.dart`;
widgets under `presentation/widgets/`.

## Scope
Touch: new `lib/features/check_out/application/check_out_flow_cubit.dart` (+
sealed `Equatable` state file), `check_out_page.dart`, `payment_method_dialog.dart`
only as needed, `lib/app/di`, tests.
Out of scope: UI redesign (UI-12), merchant slot move (ARC-05), receipt layout.

## Steps
1. Read `check_out_page.dart` top to bottom and list each async step and the
   state it keeps (`grep -n "setState\|await " check_out_page.dart`).
2. Define the state: one sealed class with `Loading`, `Ready(preview,
   merchants, evidence count, flags)`, `Paying`, `Done(receipt)`, `Failed(message)`
   (AGENTS.md 4-state rule). Use `Equatable`.
3. Write `bloc_test`s first for: preview success, preview failure, pay once
   (double tap ignored), offline -> queued result, exit evidence attach failure
   does not lose the payment, fiscal failure keeps the receipt.
4. Implement the cubit (extends `ResilientCubit`; functions <= 20 lines; max 2
   params). Generate the idempotency/`client_ref` once per logical attempt
   BEFORE the first call and reuse it on retry.
5. Replace the State fields and methods in the page with `BlocBuilder` /
   `BlocListener`. Keep text-editing controllers and focus nodes in the State.
6. Register the cubit in DI/route like `CheckOutCubit`.
7. Run the existing check-out widget tests; adapt only their setup.

## Acceptance criteria
- [ ] `_CheckOutPageState` has no `await` on repositories/use cases.
- [ ] Double-tap on "Cobrar" calls the server once (test).
- [ ] The state is a sealed `Equatable` hierarchy covering the 4 UI states.
- [ ] `check_out_page.dart` shrinks by at least 150 lines.

## Tests to add
`test/features/check_out/application/check_out_flow_cubit_test.dart` (cases in
step 3).

## Commands to verify
```bash
flutter analyze
flutter test test/features/check_out
```

## Pitfalls
- Cash/shift actions are disabled while offline and never queued (AGENTS.md).
- `client_exit_time` is captured at operator confirmation, not at sync.
- Keep the receipt print flow (`ReceiptSummaryDialog`) unchanged.
