Migration numbers: `0161`, `0162`. SQL tests go in `supabase/tests/rpc_test.sql` (block `-- 0161/0162: country and currency`), appended before the final `rollback;`. Every new or recreated function restates its grants (`0149`). Never add an overload.

## 1. Database: country, currency lock, Colombia-only gates (`0161`)

- [x] 1.1 SQL tests first. Success: `defaults CO/COP`, `format_money BRL/COP/USD/negative/zero`, `empty lot changes currency and resets settings amounts`, `country change with history allowed`, `timezone follows default, custom kept`, `region status lists lock reasons`. Failure: `unknown country -> InvalidCountryError`, `unknown currency -> InvalidCurrencyError`, `currency change with tariffs/sessions/shifts/passes -> CurrencyLockedError`, `online payments on BR or CO/USD lot -> OnlinePaymentsUnavailableError`, `leaving CO with online on -> OnlinePaymentsUnavailableError`, `fiscal mode on outside CO -> FiscalUnavailableError`, `leaving CO with invoicing on -> FiscalUnavailableError`. Security: `operator -> AdminRequiredError on lot_region_status`, `lot admin cannot change another lot's settings`, `anon cannot execute lot_region_status / lot_money_history`.
- [x] 1.2 `supabase/migrations/0161_lot_country_currency.sql`: column + constraints, `country_default_*`, `format_money` with BRL, `lot_money_history`, `lot_region_status`, `trg_parking_settings_region`, `trg_fiscal_settings_region`.

## 2. Database: country phone rules (`0162`)

- [x] 2.1 SQL tests first. Success: `phone_local_for_country` per country (with and without dial code), `BR lot books with +55 mobile, stored national`, `CO rule unchanged`, `waitlist join in a US lot`, `lot_phone_e164 prefixes only national mobiles of the lot country`, `public_availability returns country`. Failure: `CO mobile in a US lot -> InvalidPhoneError`, `BR landline -> InvalidPhoneError`. Security: `lookup with the wrong country form finds nothing`.
- [x] 2.2 `supabase/migrations/0162_country_phone_rules.sql`: helpers, relaxed stored-phone checks, redefined `public_create_reservation_verified`, `public_reservation_lookup`, `public_cancel_reservation`, `public_reservation_pricing`, `public_join_waitlist_verified`, `public_waitlist_lookup`, `public_leave_waitlist`, `waitlist_claim_entry`, `queue_pass_renewal_reminders`, `send_pass_renewal_link`, `public_availability`.
- [x] 2.3 Acceptance: fresh-container SQL suite green.

## 3. Flutter: money and region core

- [x] 3.1 Tests first: `test/core/money/money_test.dart` (COP/USD/BRL format, negatives, zero, large, BRL comma parsing, input/major), `test/core/region/*_test.dart` (country defaults, phone and plate rules per country, invalid inputs, fallback to CO).
- [x] 3.2 `Currency.brl`, per-currency separators; `Money.format/formatAs/parse/input`; `MoneyText` and `Formatters.money` call `Money.format`; `price_quote_chip` uses the ambient currency.
- [x] 3.3 `lib/core/region/` (`Country`, `LotRegion`, `PhoneRules`, `PlateRules`); `BrandingCubit` configures `LotRegion` with `Money`.

## 4. Flutter: settings

- [x] 4.1 Tests first: entity/DTO round-trip of `country`, `SettingsCubit` loads region status (success, offline → unknown), settings page (country picker proposes currency, locked currency disabled with reasons, online switch disabled outside CO).
- [x] 4.2 Entity/DTO/Hive field `country`; repository + remote `regionStatus()` (`lot_region_status`); `SettingsLoaded.region`; page pickers, lock text, online gate; error codes localized.

## 5. Flutter: country-driven validation and gates

- [x] 5.1 Tests first: public booking phone per country; plate hint per country; invoicing notice outside CO.
- [x] 5.2 `normalizeMobilePhone(raw, country)`; `PublicBookingAvailability.country`; `PlateInputField` hint + formatter; invoicing page gate; `passRenewalLinksEnabled` requires CO.

## 6. Docs and verification

- [x] 6.1 `docs/database.md` settings section; `docs/agent-memory.md` bullet.
- [x] 6.2 `flutter gen-l10n`, `flutter analyze` (0 errors/warnings), `flutter test`, SQL suite on a fresh container.

## Future work

- Portuguese (`pt_BR`) UI translation.
- Payment gateway and fiscal provider outside Colombia.
- Editing `business_timezone` from the app; reset of `anomaly_settings.shortage_min_amount` on a currency change.
