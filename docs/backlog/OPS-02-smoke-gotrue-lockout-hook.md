# OPS-02: Real smoke test of the GoTrue lockout hook

Priority P3 | Size S | Depends on: a running stack | Status: todo (manual)

## Goal
Prove on a real GoTrue that 5 wrong PINs in 15 minutes lock the account.

## Context
`0143` adds the per-account lockout via the GoTrue
`password_verification_attempt` hook (5 failures / 15 min). It is covered by SQL
tests but never exercised through a real GoTrue (`docs/agent-memory.md`:
"Lockout hook ... still need a real GoTrue smoke").

## Scope
Touch: add a section "Lockout smoke" to
`docs/production-readiness.md` and, if useful, a script
`supabase/tests/smoke_lockout.sh`. Out of scope: changing the hook.

## Steps
1. Ask the human for a throwaway user and the stack URL (use the second stack
   from OPS-01, never production).
2. Script: 5 failed `POST $URL/auth/v1/token?grant_type=password` with a wrong
   PIN (use `curl`, header `apikey: $ANON_KEY`), then a 6th with the CORRECT
   PIN; expect HTTP 4xx and the lockout error body.
3. Check the hook's failure counter row (`docker exec <db> psql ... select`
   from the table named in `0143`) and that it clears after the window or a
   successful login on another account does not affect it.
4. Record results (date, GoTrue version, outcome) in `docs/agent-memory.md`.

## Acceptance criteria
- [ ] Sixth attempt (correct PIN) is rejected; after 15 min it works.
- [ ] Result recorded.

## Tests to add
The script itself (exit 1 on unexpected status).

## Commands to verify
```bash
SUPABASE_URL=http://localhost:18000 sh supabase/tests/smoke_lockout.sh
```

## Pitfalls
- Do not lock real accounts; create a test user.
- Never print the anon key or PINs in logs.
