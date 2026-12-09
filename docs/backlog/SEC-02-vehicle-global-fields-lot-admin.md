# SEC-02: Lot admins must not edit global vehicle fields

Priority P1 | Size M | Depends on: none | Status: todo

## Goal
A lot admin cannot change `color`, `brand`, `category` or `notes` of a vehicle
that is shared across lots, except through a lot-scoped, audited path.

## Context
`vehicles` rows are global (a plate exists once). Policy
`vehicles_admin_write` (`0002_auth_and_rls.sql:172`) lets `is_admin()` UPDATE,
and `0075_vehicle_update_grant.sql` grants UPDATE to `authenticated`; since
`0153` `is_admin()` is true for a lot admin of the request lot. So any lot
admin can PATCH the global vehicle via PostgREST and change what every other
lot sees. `0158`/`0159` already fixed the blacklist flag (guard trigger on
`is_blacklisted`; `update_vehicle_flags` checks `vehicle_in_current_lot`).
`0144` made reads lot-scoped, so editing is only legitimate for vehicles the
lot has served: function `public.vehicle_in_current_lot(integer, text)`.
The Flutter editor PATCHes the table directly
(`lib/features/vehicles/infrastructure/*remote*.dart`, table `vehicles`).

## Scope
Touch: new migration (next free number), `supabase/tests/rpc_test.sql`,
the vehicle remote data source, `docs/database.md`. Out of scope: blacklist.

## Steps
1. Write the failing SQL tests first (see Tests).
2. New migration: add RPC `public.update_vehicle_details(p_id integer,
   p_color text, p_brand text, p_category_id integer, p_notes text)`
   (check real column names first: `\d vehicles` in the test DB or grep
   `0001`), `security definer`, `set search_path = public`, calls
   `require_admin()` and requires `vehicle_in_current_lot(...)`, else raises
   `VehicleNotFoundError` (use the existing error name; grep it). Platform
   admins pass the lot check.
3. Revoke the direct path: `revoke update on public.vehicles from authenticated;`
   and drop policy `vehicles_admin_write`; keep the guard trigger from 0158.
   Verify first that nothing else PATCHes `vehicles` (`grep -rn "from('vehicles')" lib`
   and `grep -rn "update public.vehicles" supabase/migrations`: definer RPCs
   run as owner and are unaffected).
4. `revoke all ... from public, anon; grant execute ... to authenticated;`
   (0149 rule).
5. Switch the Flutter update path to `rpc('update_vehicle_details', ...)`,
   test first with a mocked client.
6. Update `docs/database.md` RPC catalog.

## Acceptance criteria
- [ ] Lot-admin direct `UPDATE vehicles` fails (privilege or 0 rows).
- [ ] Lot admin of lot A cannot edit a plate only lot B served; can edit one A served.
- [ ] Platform admin can edit any.
- [ ] Flutter vehicle editor still works (tests green).

## Tests to add
SQL (before the final `rollback;`): direct UPDATE denied; RPC ok in-lot; RPC
denied out-of-lot; operator (non-admin) denied; anon cannot execute.
Dart: data-source test for the RPC call.

## Commands to verify
```bash
sh docs/backlog/run-sql-suite.sh
flutter analyze
flutter test test/features/vehicles
```

## Pitfalls
- Other code may rely on the 0075 grant (e.g. `row_versions` write helper
  `lib/core/network/versioned_write.dart` also patches tables with versions):
  check before revoking; if vehicles use versioned writes, keep the version
  check inside the RPC.
- Follow the migration rules in `docs/backlog/README.md`.
