# SEC-13: Reject idempotency-key reuse with a different payload

Priority P2 | Size L (split: infrastructure, then one RPC per commit) | Depends on: none | Status: todo

## Goal
Reusing an `Idempotency-Key` with different parameters raises an error instead
of silently returning the first response.

## Context
`idempotency_keys(key, user_id, endpoint, status_code, response_body,
created_at)` (`0001`, lines ~125-134); helpers `claim_idempotent`,
`replay_idempotent`, `remember_idempotent` (`0005_business_rpcs.sql:215`,
`0151_shift_money_idempotency.sql`). They key on (key, user, endpoint) only, so
a buggy client reusing a key for another amount gets the old success and the
new amount is lost without a trace.

## Scope
Touch: new migration (add `request_hash text` column, new helper signatures),
the RPCs that use the helpers (`add_cash_movement`, `close_shift`,
`adjust_shift`, `add_merchant_validation`, `register_pass_payment`, plus
check-in/out RPCs if they use them: `grep -ln "claim_idempotent" supabase/migrations/*.sql`),
SQL tests, error mapping. Out of scope: Edge Function idempotency.

## Steps
1. Design in your answer first: hash = `md5(jsonb_build_object(...)::text)` (or
   `sha256` via `encode(digest(...))` if pgcrypto exists: check) of the RPC
   parameters except the key.
2. SQL tests first: same key + same params -> replay; same key + different
   params -> `IdempotencyKeyReusedError`; old rows with null hash still
   replay (backward compatible).
3. Migration: `alter table ... add column if not exists request_hash text`;
   new `claim_idempotent(p_key, p_user_id, p_endpoint, p_hash text default null)`
   and `remember_idempotent(..., p_hash)`; keep the old signatures working or
   drop them with all callers updated in the SAME migration (copy each RPC's
   LATEST body).
4. Update ONE RPC per commit to pass its hash; start with `add_cash_movement`.
5. Map `IdempotencyKeyReusedError` in
   `lib/core/network/supabase_error_mapper.dart` + `failure_messages.dart`.
6. Grants: helpers stay `postgres, service_role` only (0149).

## Acceptance criteria
- [ ] Mismatch test passes for each updated RPC.
- [ ] Legacy rows (null hash) unaffected.

## Tests to add
SQL per RPC; mapper test.

## Commands to verify
```bash
sh docs/backlog/run-sql-suite.sh
flutter analyze
flutter test test/core
```

## Pitfalls
- The hash must be independent of key order and whitespace (use jsonb).
- Timestamps generated server-side must NOT be in the hash.
- Large task: do not redefine all RPCs in one migration if the diff gets
  unreadable; one migration per RPC group is fine.
