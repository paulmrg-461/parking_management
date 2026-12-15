# SEC-11: `open_shift` idempotency key

Priority P1 | Size M | Depends on: none | Status: todo

## Goal
A retried "open shift" after a lost response returns the shift that was
opened, instead of `ShiftAlreadyOpenError`.

## Context
`open_shift(p_opening_float integer default 0)` (latest body
`0024_lot_scope.sql:946-968`) has no `p_idempotency_key`, unlike
`add_cash_movement`, `close_shift`, `adjust_shift`
(`0151_shift_money_idempotency.sql`, which uses `claim_idempotent` /
`remember_idempotent`). A timeout on a successful open makes the operator see
"shift already open". The client: `lib/features/shifts/infrastructure/shift_remote_data_source.dart:52-60`
(`open(int openingFloat)`), cubit in `lib/features/shifts/application/`.
Shift actions are never queued offline (AGENTS.md), so only the online retry
matters.

## Scope
Touch: new migration (drop + recreate `open_shift` with
`p_idempotency_key text default null`), SQL tests, data source, repository
port, cubit, tests, `docs/database.md`.

## Steps
1. SQL tests first: same key twice returns the same shift and creates one row;
   different key while open -> `ShiftAlreadyOpenError`; null key keeps the old
   behavior.
2. Migration: `drop function if exists public.open_shift(integer);` then
   `create function public.open_shift(p_opening_float integer default 0,
   p_idempotency_key text default null)`. Copy the 0024 body and wrap it like
   `add_cash_movement` in 0151: `response := public.claim_idempotent(key, uid,
   'rpc/open_shift'); if response is not null then return response; end if;`
   ... and `remember_idempotent(...)` before returning.
3. `revoke all ... from public, anon; grant execute ... to authenticated;`.
4. Flutter: generate the key BEFORE the first attempt in the cubit and reuse it
   on retry of the same logical attempt (never inside a catch); pass
   `'p_idempotency_key': ?idempotencyKey` like the other calls.
5. Double-submit guard already exists in the shift cubit: keep it.

## Acceptance criteria
- [ ] Retry with the same key returns the original shift.
- [ ] Old signature gone; callers updated; SQL + Dart tests green.

## Tests to add
SQL (3 cases), cubit (retry reuses key; new attempt new key), data source
(param sent).

## Commands to verify
```bash
sh docs/backlog/run-sql-suite.sh
flutter analyze
flutter test test/features/shifts
```

## Pitfalls
- Edge/other callers of `open_shift` (`grep -rn open_shift supabase lib test`).
- Keep `p_idempotency_key` as the LAST parameter.
