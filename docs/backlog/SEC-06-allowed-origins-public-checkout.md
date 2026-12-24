# SEC-06: `ALLOWED_ORIGINS` for payment-intent and pass-renewal-intent

Priority P3 | Size S | Depends on: none | Status: done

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

## Decision (2026-12-24): B
The owner chose B: only their own web origin may start payments. As built:
- Unset `PUBLIC_ALLOWED_ORIGINS` uses the origin of `PAYMENT_REDIRECT_BASE_URL`
  instead of `*` (this replaces the unset case in Steps). Both functions already
  need that variable, and it is the web that serves `/evidence` and `/renew`.
- An unknown origin gets no allow header and its POST gets 403
  `OriginNotAllowedError` before any RPC or gateway call. No `Origin` header
  (native app, curl) is accepted.
- A value that is set but has no valid origin refuses every browser.
- With both variables blank no payment can start, so the 503 is readable from
  any origin. Once an origin is known, only that origin can read the 503.
- Envoy echoed any origin and answered the preflight, which made the function
  headers useless. The `functions-v1-own-cors` route opts them out. The
  preflight therefore has to allow `x-lot-id` and `x-versioned-write`, which the
  app sends on every request.
- Follow-up in the same branch: Envoy also overrode `ALLOWED_ORIGINS`, so
  `admin-users` and `report-assistant` use the same route, and `functions/main`
  adds the policy headers to the errors it answers itself.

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
- [x] Decision recorded here (A or B).
- [x] (B) tests pass; `deno check` clean for touched files.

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
