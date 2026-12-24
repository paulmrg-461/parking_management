# OPS-04: Real smoke of the Wompi sandbox

Priority P3 | Size S | Depends on: Wompi sandbox keys | Status: todo (manual)

## Goal
Confirm that a real Wompi sandbox event passes the `payment-webhook`
signature check, and that the lookups the webhook and the reconcile job make
against Wompi answer as documented.

## Context
`supabase/volumes/functions/payment-webhook/` verifies the event checksum.
An event up to 10 minutes old that signs exactly `id`, `status`,
`amount_in_cents` is applied directly; any other signed event up to 48 hours old
is looked up with `GET /v1/transactions/{id}` first (see `docs/architecture.md`,
5b). Tests use synthetic vectors and a stubbed Wompi only. Docs: `docs/infrastructure.md`, `docs/runbook-secrets.md`.

## Scope
Touch: docs only, plus a fix + test in `payment-webhook` if the real payload
differs from the vectors.

## Steps
1. Ask the human for sandbox keys (never commit them) and set them in the
   functions environment of a non-production stack.
2. Create a payment intent (`payment-intent`), pay it in the Wompi sandbox
   widget, and let Wompi call the webhook (public URL or a tunnel).
3. Check the function log shows the event accepted and the session marked
   paid; replay the same event: it must be idempotent.
4. Send a tampered amount (edit body, keep the checksum): must be rejected.
5. If the signed properties list in the real event differs, add the real
   (anonymized) payload as a new Deno test vector first, then fix.
6. Direct path: the log of step 3 has no lookup. If every fresh event ends in
   `not_confirmed` or `PaymentLookupError`, write down the real
   `signature.properties` and the JSON types of `amount_in_cents` and
   `timestamp`: the direct path expects integers.
7. Lookup by id: with the private key, `GET /v1/transactions/{id}` returns the
   same id, reference, amount and currency as the event. Note whether
   `finalized_at` is present, here and in the event.
8. Late retry: answer the first delivery with an error (stop `functions`), start
   it again and wait for Wompi's retry (30 minutes; 3 hours; 24 hours). Write
   down whether `timestamp` is the original one or a new one, and check that the
   payment is credited once and the grace window starts at the payment time.
9. Second attempt: decline a payment, retry in the same checkout and approve it.
   Check that both transactions carry the same reference and that
   `GET /v1/transactions?reference=` lists both.
10. Lost webhook: repeat step 9 with the webhook URL disabled and run
    `supabase/jobs.sh`: the reconcile job must credit the approved attempt.
11. Link expiry: open a fresh checkout link; Wompi must accept its signature with
    `expiration-time`. Open it again after the intent expired: it must refuse to
    start a payment. Then start a payment just before the expiry and finish it
    after: it must still be credited.
12. Record date + result in `docs/agent-memory.md`.

## Acceptance criteria
- [ ] Real event accepted; tampered one rejected; replay idempotent.
- [ ] Fresh real event applied without a lookup; late retry applied after one.
- [ ] Lookups by id and by reference answer with the sandbox private key.
- [ ] Link with a signed `expiration-time` accepted, and refused once expired.
- [ ] Second attempt with the same reference credited, with and without webhook.

## Tests to add
Deno vector test if the payload shape differs.

## Commands to verify
```bash
deno test --allow-env --allow-read supabase/volumes/functions/_shared
```

## Pitfalls
- Never paste real keys/signatures in docs or tests.
