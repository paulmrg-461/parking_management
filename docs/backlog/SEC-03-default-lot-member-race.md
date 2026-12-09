# SEC-03: Close the default-lot-member trigger window

Priority P1 | Size S | Depends on: none | Status: todo

## Goal
A user created for lot N is never, even briefly, a member of lot 1.

## Context
Trigger `trg_add_default_lot_member` (`0023_parking_lots.sql:59-76`) inserts
membership in lot 1 for every new profile. `supabase/volumes/functions/admin-users/index.ts`
then writes the requested membership (`assignLot`, ~line 186) and removes
the default (`dropDefaultLot`, ~line 203). Between the trigger and the DELETE
(or forever, if the DELETE fails) the user can read lot 1. Profiles are
created by `handle_auth_user` (latest in `0156_platform_admin_policies.sql`).

## Scope
Touch: new migration, `admin-users/index.ts`, its Deno test, SQL tests, docs.
Out of scope: sign-up flow (disabled by default).

## Steps
1. Read the latest `handle_auth_user` and `add_default_lot_member` bodies
   (`grep -ln "function public.handle_auth_user" supabase/migrations/*.sql | tail -1`).
2. Write SQL tests first: a profile created with an initial lot in its
   metadata ends with exactly that membership (no lot-1 row at any point:
   assert inside one transaction after the insert); with no lot in metadata it
   still gets lot 1 (backward compatible).
3. Recommended design: `admin-users` creates the auth user with
   `app_metadata.initial_lot_id` (service-role only field, clients cannot
   set it). Change the trigger function to insert
   `(new.id, coalesce(initial_lot_id, 1), role)` and skip lot 1 otherwise.
   Read the value in `handle_auth_user`/the trigger from
   `auth.users.raw_app_meta_data` (check how 0156 reads `platform_admin`).
4. Remove `dropDefaultLot` from the Edge Function (keep `assignLot` for role
   changes). Update `index_test.ts`/handler tests.
5. `create or replace` keeps grants; if you recreate, add explicit grants.

## Acceptance criteria
- [ ] No transient lot-1 row for a user created for another lot.
- [ ] Failure of `assignLot` leaves no stray membership (test).
- [ ] Deno + SQL suites pass.

## Tests to add
SQL: initial lot respected; default when absent; stray lot-1 row absent.
Deno: createUser sends `app_metadata.initial_lot_id`.

## Commands to verify
```bash
sh docs/backlog/run-sql-suite.sh
deno test --allow-env --allow-read supabase/volumes/functions/admin-users
```

## Pitfalls
- Never trust `user_metadata` (clients can write it); use `app_metadata`.
- Existing users are untouched; no backfill needed.
