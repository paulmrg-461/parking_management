# I18N-02: reset currency-dependent thresholds on currency change

Priority P3 | Size S | Depends on: none | Status: todo

## Goal
When a lot changes currency (only possible with no monetary history, see
`CurrencyLockedError` in `0161`), every amount-valued setting is reset to a
safe default for the new currency.

## Context
`0161_lot_country_currency.sql` (trigger `trg_parking_settings_region`)
resets `lost_ticket_fee` and `online_payment_min_amount`, but
`anomaly_settings.shortage_min_amount` (cash anomaly detection) keeps the old
minor-unit value: 5.000 COP becomes 50.00 USD/BRL.

## Steps
1. SQL test first: lot without history, set `shortage_min_amount`, change
   currency COP -> USD, expect the default for USD.
2. New migration: on currency change, reset `anomaly_settings` amounts for
   that lot (same trigger or an `after update` trigger). Grep other settings
   tables for integer money columns (`*_amount`, `*_fee`, `*_price`) and
   handle them the same way; list them in the migration header.

## Acceptance criteria
- [ ] No amount setting survives a currency change with the old value.
- [ ] SQL suite green.

## Commands to verify
```bash
sh docs/backlog/run-sql-suite.sh
```
