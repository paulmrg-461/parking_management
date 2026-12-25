# EDG-06: Idempotency key for manual barrier openings

Priority P2 | Size M | Depends on: none | Status: done

## Goal
Retrying a manual opening after a lost response never opens the barrier twice.

## Context
`OpenBarrierRequest` (`lib/features/barrier/domain/commands/`) carries no key.
`BarrierCubit` already drops double taps, but a retry after a timeout creates a
second command. Found by reading the code on 2026-12-24; not reproduced.

## Scope
Touch: new migration for the manual-open RPC, the command, data source and
cubit, tests. Out of scope: firmware, gateway delivery, automatic openings.

## Steps
1. SQL tests first: same key + same payload returns the first command; same
   key + other payload raises `IdempotencyKeyReusedError`.
2. Add `p_idempotency_key text default null` with `claim_idempotent` /
   `remember_idempotent` and `p_hash` (pattern: `0175`). Drop the old signature.
3. Hold the key in the cubit with `AttemptKey` (`lib/core/sync/attempt_key.dart`).

## Acceptance criteria
- [x] A retry of the same request creates one command.
- [x] A new request after a success creates a new command.

## Tests to add
SQL as in step 1; cubit test for key reuse and renewal.

## Commands to verify
```bash
sh docs/backlog/run-sql-suite.sh
flutter analyze
flutter test test/features/barrier
```

## Pitfalls
- A replayed command may already be expired: the operator must be able to ask
  for a new opening, so do not reuse the key once a command is terminal.
