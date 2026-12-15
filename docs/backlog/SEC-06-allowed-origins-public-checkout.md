# SEC-06: `ALLOWED_ORIGINS` for payment-intent and pass-renewal-intent

Priority P3 | Size S | Depends on: none | Status: blocked: needs user decision

## Goal
Decide whether the public checkout functions should restrict CORS origins, and
implement the decision.

## Context
`supabase/volumes/functions/_shared/cors.ts` applies `ALLOWED_ORIGINS` to staff
functions (`staffCorsHeaders`); public functions (booking, merchant portal,
public evidence) keep `*`. `payment-intent` and `pass-renewal-intent` are
public checkout endpoints (customer pays from a link) and keep the
open policy. CORS is not authentication; the endpoints are protected by
tokens, throttling and Wompi signatures.

## Decision needed from the human
A) Keep `*` (public pages can be hosted anywhere, e.g. QR links to another
   domain). B) Restrict to a second env var `PUBLIC_ALLOWED_ORIGINS` (the
   public web origin). Recommend B only if the public pages are served from
   known origins.

## Scope
Touch (if B): `_shared/cors.ts` (a `publicCorsHeaders` using the new var),
`payment-intent/index.ts`, `pass-renewal-intent/index.ts`, `.env.example`,
`docs/infrastructure.md`, Deno tests. If A: add a comment + a line in
`docs/runbook-secrets.md`/`agent-memory.md` and close.

## Steps (B)
1. Deno test first: allowed origin gets `Access-Control-Allow-Origin: <origin>`
   and `Vary: Origin`; unknown origin gets no allow header; unset var keeps
   `*` with a one-time warning (same as staff).
2. Implement by reusing `staffCorsHeaders` logic (do not copy-paste; factor a
   shared function).
3. Apply to the two functions (read how they currently build headers first).
4. Document the variable.

## Acceptance criteria
- [ ] Decision recorded here (A or B).
- [ ] (B) tests pass; `deno check` clean for touched files.

## Tests to add
Deno tests under `supabase/volumes/functions/_shared/`.

## Commands to verify
```bash
deno test --allow-env --allow-read supabase/volumes/functions
deno check supabase/volumes/functions/payment-intent/index.ts supabase/volumes/functions/pass-renewal-intent/index.ts
```

## Pitfalls
- Wompi webhooks are server-to-server: CORS does not apply there; do not touch
  `payment-webhook`.
