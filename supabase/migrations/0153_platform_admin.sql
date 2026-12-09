-- Security: split the PLATFORM admin from the LOT admin.
--
-- Until now `users.role = 'admin'` was global: `is_admin()` answered true and
-- `is_lot_admin(p)` short-circuited on it, so an admin created for one lot
-- administered every lot (cash, reports, users, settings of all sites).
--
-- From here on:
--   * `users.is_platform_admin` marks the installation owner(s): lot
--     management, cross-lot reports/history, diagnostics, firmware releases,
--     user deletion. Only the service role / SQL can set it (guard trigger).
--   * A lot admin is a `lot_members` row with `role = 'admin'`; it is admin
--     of THAT lot only. `users.role` stays as the profile's headline role
--     (UI hint, mirrored from GoTrue `app_metadata.role`); no server check
--     reads it as an authority any more.
--   * `is_admin()`        := platform admin OR admin of the request's lot
--                            (x-lot-id header, validated membership).
--   * `is_lot_admin(p)`   := platform admin OR lot_members admin of p.
--   * `require_admin()`   := lot-context admin (same as is_admin()).
--   * `require_platform_admin()` (new) for platform-only RPCs (0154).
--
-- Upgrade backfill (behaviour unchanged for existing installs): every user
-- whose role is 'admin' today acted as a global admin, so all of them become
-- platform admins AND their existing memberships are raised to lot admin
-- (notifications in 0155 now pick recipients by lot role). Admins created
-- after this migration are lot-scoped.
--
-- Fresh installs (bootstrap): the first `admin` profile created while no
-- platform admin exists becomes the platform admin (create-operator.sh
-- keeps working); GoTrue `app_metadata.platform_admin = true` (service role
-- only) promotes further ones. See handle_auth_user in 0156.

alter table public.users
    add column if not exists is_platform_admin boolean not null default false;

comment on column public.users.is_platform_admin is
    'Installation-wide admin (all lots). Set only by the service role/SQL; '
    'lot admins are lot_members.role = ''admin''.';

-- ---------------------------------------------------------------------------
-- Backfill: current admins keep working exactly as before.
-- ---------------------------------------------------------------------------
update public.users
   set is_platform_admin = true
 where role = 'admin'
   and not is_platform_admin;

update public.lot_members lm
   set role = 'admin'
  from public.users u
 where u.id = lm.user_id
   and u.role = 'admin'
   and lm.role <> 'admin';

-- ---------------------------------------------------------------------------
-- Guard: the flag can never be changed through PostgREST (table-level UPDATE
-- is granted to authenticated for the legacy admin screens). Definer
-- functions and the service role run as their owner and pass.
-- ---------------------------------------------------------------------------
create or replace function public.guard_platform_admin_flag()
returns trigger
language plpgsql
set search_path = public
as $$
begin
    if current_user in ('authenticated', 'anon')
       and new.is_platform_admin is distinct from
           (case when tg_op = 'INSERT' then false else old.is_platform_admin end)
    then
        raise exception 'AdminRequiredError';
    end if;
    return new;
end;
$$;

revoke all on function public.guard_platform_admin_flag() from public, anon, authenticated;

drop trigger if exists trg_guard_platform_admin_flag on public.users;
create trigger trg_guard_platform_admin_flag
    before insert or update of is_platform_admin on public.users
    for each row execute function public.guard_platform_admin_flag();

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------
create or replace function public.is_platform_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select coalesce((
        select u.is_platform_admin
          from public.users u
         where u.auth_user_id = auth.uid()
           and u.is_active
    ), false)
$$;

-- Lot-context admin. Never raises: without a (valid) lot header only a
-- platform admin is an admin, so RLS policies and Storage stay safe.
create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select public.is_platform_admin() or exists (
        select 1
          from public.lot_members lm
         where lm.user_id = public.current_app_user_id()
           and lm.lot_id = public.lot_from_header()
           and lm.role = 'admin'
    )
$$;

-- No global-role short-circuit any more: only a platform admin or a
-- lot_members admin row for that lot.
create or replace function public.is_lot_admin(p_lot_id integer default null)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select public.is_platform_admin() or exists (
        select 1 from public.lot_members lm
         where lm.user_id = public.current_app_user_id()
           and lm.lot_id = coalesce(p_lot_id, public.current_lot_id())
           and lm.role = 'admin'
    );
$$;

create or replace function public.require_admin()
returns integer
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    uid integer := public.require_app_user();
begin
    if not public.is_admin() then
        raise exception 'AdminRequiredError';
    end if;
    return uid;
end;
$$;

create or replace function public.require_platform_admin()
returns integer
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    uid integer := public.require_app_user();
begin
    if not public.is_platform_admin() then
        raise exception 'AdminRequiredError';
    end if;
    return uid;
end;
$$;

-- True when the caller may see/manage the profile [p_user_id]: platform
-- admins always; a lot admin when the target belongs to a lot they
-- administer. (Credential changes are stricter, in the admin-users Edge
-- Function: every lot of the target must be administered by the caller.)
create or replace function public.administers_user(p_user_id integer)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select public.is_platform_admin() or exists (
        select 1
          from public.lot_members target
          join public.lot_members mine
            on mine.lot_id = target.lot_id
           and mine.role = 'admin'
         where target.user_id = p_user_id
           and mine.user_id = public.current_app_user_id()
    )
$$;

-- RLS helpers keep the anon allowlist of 0149 (they answer false for anon);
-- the new ones are staff-only.
revoke all on function public.is_admin() from public;
grant execute on function public.is_admin() to anon, authenticated, service_role;
revoke all on function public.is_lot_admin(integer) from public;
grant execute on function public.is_lot_admin(integer) to anon, authenticated, service_role;

revoke all on function public.is_platform_admin() from public, anon;
grant execute on function public.is_platform_admin() to authenticated, service_role;
revoke all on function public.require_admin() from public, anon;
grant execute on function public.require_admin() to authenticated, service_role;
revoke all on function public.require_platform_admin() from public, anon;
grant execute on function public.require_platform_admin() to authenticated, service_role;
revoke all on function public.administers_user(integer) from public, anon;
grant execute on function public.administers_user(integer) to authenticated, service_role;
