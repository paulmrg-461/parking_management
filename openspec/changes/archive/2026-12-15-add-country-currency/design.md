## Context

Verified in the code (migration head `0160`):

- `parking_settings.currency text not null default 'COP' check (currency in ('COP','USD'))` (`0068`). Amounts everywhere are integers in the currency's minor unit (COP pesos, USD cents). `0068` does not guard changes: switching COP→USD turns a stored `5000` (five thousand pesos) into US$50.00.
- `parking_settings_online_payment_check` (`0112`) already forbids `online_payments_enabled` unless `currency = 'COP'`; `parking_settings_pass_renewal_check` (`0115`) requires online payments for renewal links. `fiscal_settings` (`0124`) has no currency/country guard; `fiscal_documents.currency` is checked `= 'COP'`.
- Settings are written by PostgREST `PATCH parking_settings` (RLS `settings_admin_write`, `0024`) with row versions (`0105`), optimistic and queued in the Hive outbox when offline. A server rule therefore has to be a trigger, not an RPC.
- `format_money(bigint, text)` (`0073`) mirrors Flutter `Money.format` for notifications (`close_shift`, `notify_session_event`, online-payment and pass-renewal WhatsApp texts).
- Phones: public booking (`public_create_reservation_verified`, latest `0147`), lookup/cancel/pricing (`0092`, `0091`, `0121`) and the waitlist (`0106`) normalize `+57` and require `^3[0-9]{9}$`; the stored form is the 10-digit local number (table checks in `0088` and `0106`). Pass renewal (`0116`) prefixes `57`. `whatsapp-dispatch` sends `to_phone` as stored, so reservation/waitlist/desk messages were queued without the country code.
- Flutter: `Money` (`lib/core/money/money.dart`) is ambient, configured by `BrandingCubit` from the cached settings; `Formatters.money` → `CopFormatter.format` → `Money.format`, so receipts, PDFs and `MoneyText` already follow the ambient currency. Public pages call `Money.formatAs(summary.currency, …)`. `price_quote_chip.dart` hard-codes `'COP'`.
- Plates: client and server only upper-case and strip whitespace; the only format rule is `^[A-Z0-9-]{3,20}$` in public booking. There is no CO format validation to preserve.

## Goals / Non-Goals

Goals: a lot can be configured for Colombia, the United States or Brazil, with COP, USD or BRL; amounts are always formatted in the lot currency; no stored amount can change meaning; Colombia-only integrations cannot be switched on elsewhere. Non-goals: see proposal.

## Decisions

### D1. Country and currency are two columns, defaulted not coupled

`country text not null default 'CO' check (country in ('CO','US','BR'))`; currency check widened to `('COP','USD','BRL')`. A Colombian lot billing in USD (tourist areas) stays possible, which is why the currency is not derived. The UI pre-selects the country's default currency when the admin changes the country and the currency is not locked. Existing lots keep `CO` (also USD lots; an admin switches them explicitly). Trade-off: two pickers instead of one; accepted for flexibility.

Unknown codes raise `InvalidCountryError` / `InvalidCurrencyError` from the trigger (before the check constraint) so the client gets a domain code instead of a constraint name.

### D2. Currency lock: any monetary history freezes the currency

`lot_money_history(lot)` returns the kinds of rows that hold amounts of the lot: `sessions` (charged or paid online), `shifts`, `passes`, `tariffs`, `pricing_rules`, `merchants`, `loyalty_rewards`. A `before update` trigger on `parking_settings` raises `CurrencyLockedError` when the currency changes and the list is not empty.

- Tariffs count: changing the currency of a lot with tariffs would reprice every stay by a factor of 100 (COP↔USD/BRL) or silently re-denominate it (USD↔BRL). The admin deletes the tariffs, changes the currency and re-enters them; on a brand-new lot (no tariffs yet) the change is free.
- When the change is allowed, the settings row's own amounts are reset: `lost_ticket_fee := null` (falls back to the daily tariff) and `online_payment_min_amount := 1500` for COP, `0` otherwise. `anomaly_settings.shortage_min_amount` is not reset (noted as a follow-up; it only tunes an advisory alert).
- Alternatives rejected: converting amounts (needs an FX rate and breaks closed shifts/receipts); allowing the change with a warning (the bug the owner would not notice until the reports are wrong).

`lot_region_status()` (lot admin, `security definer`, `stable`) returns `{country, currency, currency_locked, lock_reasons[], fiscal_enabled, online_payments_available}` for the active lot so the page can disable the picker and say why. Region changes need a connection: with no status (offline) both pickers are disabled, so a queued outbox replay can never hit `CurrencyLockedError`.

### D3. Colombia-only integrations

- Online payments: constraint becomes `not online_payments_enabled or (currency = 'COP' and country = 'CO')`; the trigger raises `OnlinePaymentsUnavailableError` first. Leaving CO/COP while enabled is rejected the same way (the admin switches online payments off first; the UI turns the switch off when another country is picked).
- Electronic invoicing: a `before insert or update` trigger on `fiscal_settings` raises `FiscalUnavailableError` when `mode <> 'off'` and the lot is not CO/COP; the settings trigger raises it when a lot with invoicing on leaves CO/COP. The invoicing page shows a notice and disables the mode selector outside Colombia.
- Pass-renewal links already require online payments, so they inherit the gate.

### D4. Money formatting per currency

`Currency` carries code, symbol, decimals, grouping separator, decimal separator and whether a space follows the symbol:

| Currency | Example | Decimals | Grouping | Decimal |
|---|---|---|---|---|
| COP | `$5.000` | 0 | `.` | `,` |
| USD | `US$1,234.56` | 2 | `,` | `.` |
| BRL | `R$ 1.234,56` | 2 | `.` | `,` |

COP and USD keep today's exact output (no space) so existing receipts, notifications and tests do not change; BRL follows the Brazilian convention with a regular space (not U+00A0, which some ESC/POS code pages print as garbage). Negative amounts put the sign first (`-R$ 12,50`). `Money.parse` reads the currency's decimal separator first (BRL `1.234,56` → 123456, `12,5` → 1250) and keeps the current heuristic as a fallback (USD `1.234,56` still parses). `Money.input` writes the editable value with the currency's decimal separator (`50,50` for BRL); `Money.major` stays machine-readable (`.`) for CSV. CLDR/`intl` `NumberFormat.currency` was not used: its output depends on the locale (es vs en) while the rule here is "amounts follow the lot currency, not the UI language", and it would change the existing COP/USD strings.

`format_money` in SQL gets the same BRL branch. `MoneyText` and `Formatters.money` call `Money.format` directly; `price_quote_chip` uses the ambient currency.

### D5. Region rules in Dart (`lib/core/region`)

- `Country` enum (`co`, `us`, `br`): `code`, `dialCode` (`57`, `1`, `55`), `defaultCurrency`, `defaultTimezone`. `Country.fromCode` falls back to `co`.
- `LotRegion` is the ambient country, configured next to `Money` by `BrandingCubit` (one active lot at a time).
- `PhoneRules.normalizeMobile(raw, country)` returns the national number or `null`: CO `^3\d{9}$` (optional `57`), US `^[2-9]\d{2}[2-9]\d{6}$` (optional `1`), BR `^[1-9]{2}9\d{8}$` (optional `55`). `e164Digits` prepends the dial code. Mirrors SQL `phone_local_for_country` / `phone_e164_for_country`.
- `PlateRules.normalize(raw, country)` upper-cases and strips whitespace (all countries) and hyphens/dots (BR, US only: CO keeps today's exact behaviour). `PlateRules.isTypical(plate, country)`: CO `^[A-Z]{3}\d{3}$` or `^[A-Z]{3}\d{2}[A-Z]?$`; BR `^[A-Z]{3}\d[A-Z]\d{2}$` or `^[A-Z]{3}\d{4}$`; US `^[A-Z0-9]{2,8}$`. Used only for a helper text under `PlateInputField` ("unusual plate for <country>"): Colombian trailers, diplomatic and old plates exist, so blocking would stop the desk.

### D6. Phones on the server

`phone_local_for_country(text, country)` and `phone_e164_for_country(local, country)` are `immutable`; `lot_phone_local(lot, raw)` reads the lot's country. The public booking, lookup, cancel, pricing and waitlist functions use them (the CO branch is byte-for-byte today's rule). Stored-phone checks relax to `^[0-9]{10,11}$` (the per-country rule lives in the functions, a check cannot read the lot's country). Pass renewal used to prefix `57` to any 10-digit number starting with 3 (a valid US area code); it now calls `lot_phone_e164(lot, digits)`, which prefixes the lot's dial code only to a national mobile of that country.

Not changed on purpose: reservation, waitlist and reminder WhatsApp rows keep storing the national number in `to_phone` (existing behaviour and SQL assertions). `whatsapp-dispatch` sends it as is, so those messages lack the country code for every country, CO included. A `before insert` trigger on `whatsapp_messages` (or the dispatcher) adding `lot_phone_e164` is the follow-up; it was left out because it changes the stored value existing reports and tests rely on.

### D7. Timezone follows the country while it is a default

On a country change the trigger sets `business_timezone` to the new country's default only when the current value is the old country's default; a custom zone is kept. `business_timezone` stays editable (backend). The US default is `America/New_York` (multi-zone country: lots elsewhere set it explicitly). Brazil likewise (`America/Sao_Paulo`).

### D8. UI language

Out of scope: Portuguese ARB. Amount formatting depends only on the lot currency; dates/numbers that are not money follow the app locale as today.

## Data model

```sql
alter table public.parking_settings add column if not exists country text not null default 'CO';
-- parking_settings_country_valid:   country in ('CO','US','BR')
-- parking_settings_currency_valid:  currency in ('COP','USD','BRL')
-- parking_settings_online_payment_check: ... and (not online_payments_enabled
--                                          or (currency = 'COP' and country = 'CO'))
-- category_reservations_public_contact_check / waitlist phone checks: ^[0-9]{10,11}$
```

Functions (all with explicit grants, `0149`): `country_default_currency`, `country_default_timezone`, `country_dial_code`, `phone_local_for_country`, `phone_e164_for_country` (immutable, `authenticated`/`service_role`), `lot_phone_local`, `lot_phone_e164`, `lot_money_history` (definer, `service_role` only), `lot_region_status` (definer, `authenticated`), trigger functions `trg_parking_settings_region`, `trg_fiscal_settings_region` (no client grants).

## Risks / Trade-offs

- Relaxing the stored-phone checks moves the country rule into functions only; direct inserts by staff into `category_reservations` with `source = 'public'` could store a 10/11-digit number that is invalid for the country. Staff cannot insert public holds through the API (RLS), so the risk is limited to the service role.
- WhatsApp reservation/waitlist recipients stay national (see D6): a latent issue for every country, tracked as follow-up.
- The currency lock also applies to legacy SQL fixtures: `supabase/tests/rpc_test.sql` pauses the trigger around three pre-existing blocks that flip the currency of a lot with history on purpose.
- USD lots created before this change stay `CO` until an admin edits them; their phone rules are Colombian, as today.

## Migration Plan

`0161` then `0162`; both idempotent (`if not exists`, `drop … if exists`, `create or replace`). Rollback: re-apply the previous function bodies (`0147`, `0106`, `0091`, `0092`, `0116`, `0121`) and drop the triggers; the `country` column can stay.
