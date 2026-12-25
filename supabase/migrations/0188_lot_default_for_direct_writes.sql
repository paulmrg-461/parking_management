-- A direct insert lands in the lot of the request, not in lot 1.
--
-- 0023 gave every lot table `lot_id ... default 1`. The app inserts
-- categories, tariffs and monthly passes through PostgREST without a lot_id,
-- so with any other lot active the row was built for lot 1 and the write
-- policy (`lot_id = current_lot_id()`) refused it: only lot 1 could be
-- configured. The default now reads the `x-lot-id` header, which also fixes the
-- apps already installed.
--
-- The header is not trusted here: the write policies still compare the row
-- with `current_lot_id()`, which checks the membership.
--
-- Only the tables a client may insert into change. The other tables of 0023
-- (parking_sessions, shifts, monthly_pass_payments, category_reservations)
-- have no client insert, and every SECURITY DEFINER function that writes them
-- names the lot.
--
-- Lock: ACCESS EXCLUSIVE on the four tables until the commit, for a catalog
-- change only (no scan, no rewrite). Existing rows do not change.

-- The lot named by a client request, or null for any other writer: a seed, a
-- cron job, the service role or a SECURITY DEFINER function, where the header
-- may name another lot than the one being written. SECURITY INVOKER on purpose:
-- `current_user` is how it tells them apart.
create or replace function public.client_lot_id()
returns integer
language sql
stable
set search_path = public
as $$
    select case when current_user = 'authenticated'
                then public.lot_from_header() end
$$;

revoke all on function public.client_lot_id() from public, anon;
grant execute on function public.client_lot_id() to authenticated, service_role;

-- Without a client lot the default stays 1, as before.
alter table public.categories
    alter column lot_id set default coalesce(public.client_lot_id(), 1);
alter table public.tariffs
    alter column lot_id set default coalesce(public.client_lot_id(), 1);
alter table public.monthly_passes
    alter column lot_id set default coalesce(public.client_lot_id(), 1);
alter table public.parking_settings
    alter column lot_id set default coalesce(public.client_lot_id(), 1);
