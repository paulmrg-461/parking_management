# SEC-09: Price estimate in public booking from a public tariff RPC

Priority P3 | Size M | Depends on: none (coordinate with the currency agent: amounts format via `Money`) | Status: todo

## Goal
The booking form shows an estimated price for the chosen duration.

## Context
Public booking (no account) has no price estimate because the tariff is not
exposed publicly (UX audit "OPEN"). Public RPCs live in migrations
`0147_public_booking_limits.sql` and `public_lot_profile`
(`0076_min_app_version.sql`); anon execution is limited by the allowlist
in `0149_function_execute_lockdown.sql` (29 entries) and the test in
`supabase/tests/rpc_test.sql`.

## Scope
Touch: new migration with `public_booking_estimate(p_lot_id integer,
p_category_id integer, p_minutes integer)` returning minor units + currency
code (reuse the fare function used by check-out: `grep -rn "function public.calculate_fare\|compute_fare" supabase/migrations | tail -2`),
anon allowlist test, the public booking page (`lib/features/public_booking`),
l10n, tests. Out of scope: charging or reserving prices.

## Steps
1. SQL tests first: estimate equals the check-out fare for the same minutes
   and category (use the same function); inactive category or unknown lot
   raises the existing not-found error; minutes capped (e.g. 1..1440) else
   `InvalidDurationError`.
2. Implement the RPC as `security definer`, `stable`,
   `set search_path = public`, not lot-header based (public): take `p_lot_id`.
   Throttle: rely on the Edge/Envoy rate limit; add the function to the
   anon allowlist ONLY in the test and migration `grant execute ... to anon`.
3. Flutter: data source method, cubit state `estimate`, display
   "Estimado: <Money.formatAs(code, minor)>" under the duration control with a
   disclaimer string; failure hides the estimate (never blocks booking).
4. Document in `docs/database.md`.

## Acceptance criteria
- [ ] Estimate matches the server fare for 3 sample durations (hour, night, day).
- [ ] Anon allowlist test updated; no other anon grant added.
- [ ] Booking works when the estimate call fails.

## Tests to add
SQL (match, invalid input, anon allowed), Dart (cubit, widget).

## Commands to verify
```bash
sh docs/backlog/run-sql-suite.sh
flutter gen-l10n
flutter analyze
flutter test test/features/public_booking
```

## Pitfalls
- Use `Money.formatAs(currencyCode, minor)` for public pages (no admin
  settings loaded).
- The estimate is informational; do not store it.
