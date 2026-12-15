# SEC-07: Remove the legacy evidence/feedback id+plate path

Priority P3 | Size M | Depends on: retention window | Status: blocked: wait until old receipts' links have expired (ask the human for the date)

## Goal
Public evidence and feedback work only with the random per-session token
(`?t=`), not with session id + plate.

## Context
`0148_session_access_token.sql` added `public_evidence_lookup(p_token)` and
kept the legacy id+plate path for already-printed receipts; `public-evidence`
has a per-IP rate limit. `0157` did the same for feedback (access token). The
legacy path is guessable (sequential ids + plate).

## Scope
Touch: new migration dropping/replacing the legacy RPCs, `public-evidence` and
the feedback Edge Function, Flutter public pages and resolvers
(`lib/features/evidence/...`, `lib/features/feedback/...`), tests, docs
(`docs/database.md`, CHANGELOG).

## Steps
1. Confirm with the human that the retention window passed. STOP otherwise.
2. List legacy entry points: `grep -rn "p_plate\|plate" supabase/migrations/0148*.sql supabase/migrations/0157*.sql`,
   Edge Function handlers, Flutter data sources.
3. Tests first: legacy request now returns the invalid-link error; token path
   unchanged.
4. Remove legacy code in the SQL (new migration, copy latest bodies), the
   Edge Functions, and the Flutter paths; keep the plate gate UI only if the
   plate is still a second factor with the token (see UI-04).
5. Update the receipt URL builders so they never emit the legacy form.

## Acceptance criteria
- [ ] Legacy URLs fail with the dead-link EmptyState, token URLs work.
- [ ] SQL, Deno and Flutter suites green.

## Tests to add
SQL: legacy RPC gone or raises; Deno: legacy params rejected; Flutter: dead link.

## Commands to verify
```bash
sh docs/backlog/run-sql-suite.sh
deno test --allow-env --allow-read supabase/volumes/functions
flutter test test/features/evidence test/features/feedback
```

## Pitfalls
- Drop grants with the function (`drop function ...`) and update the anon
  allowlist test in `rpc_test.sql`.
