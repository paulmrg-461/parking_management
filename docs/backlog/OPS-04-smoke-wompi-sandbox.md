# OPS-04: Real smoke of the Wompi sandbox event signature

Priority P3 | Size S | Depends on: Wompi sandbox keys | Status: todo (manual)

## Goal
Confirm that a real Wompi sandbox event passes the `payment-webhook`
signature check.

## Context
`supabase/volumes/functions/payment-webhook/` verifies the event checksum with
required signed properties (`id`, `status`, `amount_in_cents`) and a 10-minute
timestamp window (CHANGELOG "Wompi" entry, `0150`). Tests use synthetic
vectors only. Docs: `docs/infrastructure.md`, `docs/runbook-secrets.md`.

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
6. Record date + result in `docs/agent-memory.md`.

## Acceptance criteria
- [ ] Real event accepted; tampered one rejected; replay idempotent.

## Tests to add
Deno vector test if the payload shape differs.

## Commands to verify
```bash
deno test --allow-env --allow-read supabase/volumes/functions/payment-webhook
```

## Pitfalls
- Never paste real keys/signatures in docs or tests.
