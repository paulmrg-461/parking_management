# I18N-01: WhatsApp numbers must carry the lot's dial code

Priority P2 | Size M | Depends on: none | Status: todo

## Goal
Every queued WhatsApp message stores an E.164 number (`+57...`, `+1...`,
`+55...`) built from the lot's country, so the dispatcher can send it in any
country.

## Context
- Country per lot exists since `0161_lot_country_currency.sql`
  (`parking_settings.country` in `CO`/`US`/`BR`); phone rules per country are
  in `0162_country_phone_rules.sql` and `lib/core/region/phone_rules.dart`.
- Pass-renewal messages already prepend the lot's dial code (`0162`).
- Reservation, waitlist and reminder messages still store the NATIONAL
  number in `whatsapp_messages` (grep `insert into public.whatsapp_messages`
  across `supabase/migrations`, take the highest-numbered body of each
  function), and `supabase/volumes/functions/whatsapp-dispatch/index.ts`
  sends it as is. This predates the country work and affects Colombia too.

## Scope
New migration (next free number), SQL tests, `whatsapp-dispatch` only if the
dispatcher must normalize. Out of scope: Flutter.

## Steps
1. SQL tests first (append before the final `rollback;` in
   `supabase/tests/rpc_test.sql`, no trailing newline): a reservation in a CO
   lot queues `+57<national>`; BR lot `+55...`; US lot `+1...`; an already
   E.164 number is not double-prefixed.
2. Add `public.to_e164(p_lot_id bigint, p_phone text) returns text`
   (immutable logic: strip non-digits, keep a leading `+`, else prepend the
   lot's dial code). `revoke all ... from public, anon`; grant only to roles
   that call it (it is used inside definer functions: no grant needed for
   authenticated unless called directly).
3. Prefer a `before insert` trigger on `whatsapp_messages` that rewrites the
   phone with `to_e164(lot_id, phone)`, so every producer is covered at once.
   Check the table has `lot_id`; if not, derive it from the producer.
4. Update existing SQL tests that assert the stored national number.

## Acceptance criteria
- [ ] All new rows in `whatsapp_messages` are E.164.
- [ ] Existing rows untouched (no backfill unless the human asks).
- [ ] SQL suite green.

## Commands to verify
```bash
sh docs/backlog/run-sql-suite.sh
```

## Pitfalls
- 0149 closed default privileges: any new function needs an explicit grant
  decision; the anon allowlist test fails if anon can execute it.
- Do not change phone storage in `reservations`/`waitlist` (national form is
  intended there).
