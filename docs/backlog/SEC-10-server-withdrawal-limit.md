# SEC-10: Server rule "withdrawal <= expected cash"

Priority P3 | Size S | Depends on: none | Status: done

## Goal
Decide and, if approved, enforce server-side that a cash withdrawal cannot
exceed the cash expected in the drawer.

## Context
The shift movement dialog validates `shiftWithdrawExceeds` on the client only
(`lib/features/shifts/presentation/widgets/shift_dialogs.dart`; expected cash
comes from `ShiftSummary`). `add_cash_movement` (latest body
`0151_shift_money_idempotency.sql:~55-110`) does not check it. A modified
client or a second device could create a negative drawer.

## Decision (owner, 2026-12-24)
**A: enforce always, for every role.** Done in `0191`; `adjustment` movements
keep their rules. The options were:
A) Enforce always. B) Enforce with an admin override (a reason is required).
C) Keep client-only (admins may need to record a withdrawal that exceeds the
expected figure after a counting mistake).

## Scope (if A or B)
Touch: new migration redefining `add_cash_movement` (copy the 0151 body), SQL
tests, `lib/core/l10n/failure_messages.dart` + mapper for the new error code,
l10n. Out of scope: close/adjust shift.

## Steps
1. SQL tests first: withdrawal above expected raises
   `WithdrawalExceedsCashError`; equal is allowed; deposit unaffected;
   idempotent replay of an already accepted movement still returns the stored
   response (the check must run AFTER `claim_idempotent`).
2. Compute expected cash with the same function the dialog data uses
   (`public.shift_totals(shift_id)->>'expected_cash'`; verify the key name).
3. Lock the shift row (`for update`) before the check to avoid a race with
   two parallel withdrawals.
4. Map the error in Flutter; the client validation message stays.
5. (B) add `p_override_reason` and admin check.

## Acceptance criteria
- [x] Decision recorded in this file.
- [x] Parallel-withdrawal race covered (two real connections in
  `supabase/tests/billing_races.sh`).

## Tests to add
SQL as above (`supabase/tests/cash_controls_test.sql`); mapper test.

## Commands to verify
```bash
sh docs/backlog/run-sql-suite.sh
flutter analyze
flutter test test/features/shifts test/core
```

## Pitfalls
- Changing the signature (new parameter) requires `drop function` of the old
  signature and re-granting (0149 rule); keep the trailing
  `p_idempotency_key` last.
