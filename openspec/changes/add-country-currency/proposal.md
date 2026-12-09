## Why

The owner wants to run lots outside Colombia: "poder poner el País y la moneda. Al menos cubrir Pesos Colombianos y USD y posiblemente reales de Brasil".

Today a lot has a currency (`parking_settings.currency`, `0068`, COP or USD) and nothing else. Every other regional rule is hard-coded for Colombia: phone numbers must be a Colombian mobile (`^3[0-9]{9}$`, `0088`/`0106`/`0147`), pass-renewal WhatsApp numbers get a `57` prefix (`0116`), and the business timezone defaults to Bogotá. Money formatting in Flutter decides the grouping separator with `currency == Currency.cop ? '.' : ','`, so a third currency would be formatted wrong. Changing the currency of a lot with history silently changes the meaning of every stored amount (COP has no decimals, USD/BRL store cents), and `0068` enforces nothing about that.

## What Changes

- NEW per-lot `parking_settings.country` ∈ `CO`, `US`, `BR` (ISO 3166-1 alpha-2), default `CO`. `currency` accepts `COP`, `USD`, `BRL` and stays independent; the settings page proposes the country's default currency (CO→COP, US→USD, BR→BRL).
- NEW server rule: the currency of a lot with monetary history (charged sessions, shifts, monthly passes, tariffs, pricing rules, merchants, loyalty rewards) cannot change (`CurrencyLockedError`). A lot with no such rows can change it; per-lot amounts in the settings row are reset because their unit changed. Country can always change (subject to the two rules below).
- NEW `lot_region_status()` RPC (lot admin): country, currency, whether the currency is locked and why, and whether electronic invoicing is on, so the UI explains the lock before the admin tries.
- Online payments (Wompi) and electronic invoicing (DIAN) are Colombia-only: they cannot be enabled unless the lot is `CO` + `COP` (`OnlinePaymentsUnavailableError`, `FiscalUnavailableError`), and the country/currency cannot leave `CO`/`COP` while either is on. The UI disables and explains both outside Colombia.
- Country drives defaults and validation: phone numbers of public booking and the waitlist (`+57` 10-digit mobiles starting with 3, `+1` NANP 10 digits, `+55` 11-digit mobiles with area code), the dial code pass-renewal WhatsApp numbers get (was always `57`), and the business timezone follows the country while it still holds the previous country's default (`America/Bogota`, `America/New_York`, `America/Sao_Paulo`); a custom timezone is kept.
- Licence plates: a country-aware plate rule (CO `ABC123` cars, `ABC12D` motorcycles; BR Mercosur `ABC1D23` and old `ABC1234`; US 2–8 alphanumerics) shown as a non-blocking hint at the plate field; BR and US plates are normalized without hyphens. Server-side plate acceptance is unchanged.
- Money formatting per currency (symbol, decimals, grouping and decimal separators) in Flutter (`Money`, `MoneyText`, PDFs, thermal receipts, public pages) and SQL (`format_money`, used by notifications and WhatsApp texts). `Money.parse` reads the BRL decimal comma.
- UI language stays Spanish/English. Number formatting of amounts follows the lot currency; texts follow the app locale.

## Capabilities

### Modified Capabilities

- `parking-settings`: country setting, currency lock, region status, country-driven timezone default.
- `billing`: per-currency money formatting and parsing (client and server).
- `online-payments`: Colombia-only gate (country and currency).
- `electronic-invoicing`: Colombia-only gate.
- `public-booking-protection`: country-aware phone rule for public booking and the waitlist; WhatsApp recipients in international form.
- `check-in`: country-aware plate hint and normalization.

## Impact

- **Database**: `0161_lot_country_currency.sql` (column, constraints, `format_money`, `lot_money_history`, `lot_region_status`, settings and fiscal triggers), `0162_country_phone_rules.sql` (phone helpers, relaxed stored-phone constraints, redefined public booking/waitlist/pass-renewal functions with the country rule, `public_availability` exposes `country`).
- **Flutter**: `lib/core/money/**`, NEW `lib/core/region/**`, `lib/core/widgets/money_text.dart`, `lib/core/widgets/plate_input_field.dart`, `lib/core/utils/formatters.dart`, `lib/features/settings/**` (entity, DTO, Hive adapter field, repository, cubit, page), `lib/features/public_booking/**` (phone rule per country), `lib/features/invoicing/presentation/invoicing_page.dart`, `lib/features/pricing/presentation/price_quote_chip.dart`, l10n (ES/EN).
- **Edge Functions**: none (they pass amounts through; Wompi stays COP).
- **Docs**: `docs/database.md`, `docs/agent-memory.md`.
- **Breaking**: public booking/waitlist phones of a non-CO lot follow that country's rule. A lot whose currency already has history can no longer change it (it silently could before).

## Non-Goals

- Portuguese UI translation (future work; Brazilian lots see Spanish or English texts with BRL amounts).
- Converting stored amounts between currencies or a multi-currency lot.
- Payment gateways or fiscal providers for the US or Brazil (Stripe, Pix, NF-e).
- Server-side plate format enforcement (plates stay permissive server-side; the hint is advisory).
- Editing `business_timezone` from the app (still a backend setting; only its default follows the country).
