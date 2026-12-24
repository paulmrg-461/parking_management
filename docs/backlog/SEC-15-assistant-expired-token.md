# SEC-15: Assistant reports an expired session as an AI error

Priority P2 | Size S | Depends on: none | Status: done

## Goal
An expired staff session in the report assistant answers 401
`InvalidTokenError`, not 502 `AiUpstreamError`.

## Context
`fromPostgrest` in `supabase/volumes/functions/_shared/ai/errors.ts` maps only
known error names. PostgREST answers an expired JWT with status 401 and its own
message, so it falls through to `AiUpstreamError`. It shows with the default
`FUNCTIONS_VERIFY_JWT=false`. Found by reading the code on 2026-12-24.

## Scope
Touch: `_shared/ai/errors.ts` and its Deno tests. Check the other callers of
`fromPostgrest`. Out of scope: Flutter, the gateway.

## Steps
1. Failing Deno test: status 401 with an unknown message gives
   `InvalidTokenError` / 401. Unknown 4xx and 5xx keep `AiUpstreamError` / 502.
2. Map it, and check what the app shows for `InvalidTokenError`.

## Acceptance criteria
- [x] No upstream message or key reaches the client.
- [ ] The app shows its session message. True for a question. Opening the page
      (`mode: status`) goes through `mapSupabaseError`, which drops the code of
      a function's 401 and shows "wrong username or PIN"; that is Flutter, out
      of this scope, and still open.

## Tests to add
Deno tests from step 1.

## Commands to verify
```bash
deno test --allow-env --allow-read supabase/volumes/functions
```

## Pitfalls
- A 401 from the AI provider is a server configuration error, not the user's
  session: do not route it through this mapping.
