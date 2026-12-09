-- Security: RLS and profile sync for platform vs lot admins (see 0153).
--
-- Policies that used the global `is_admin()` as "sees everything" now
-- distinguish the two:
--   * users: own row, platform admins, or a lot admin for the profiles of the
--     lots they administer (`administers_user`). Direct UPDATE/DELETE through
--     PostgREST is platform-only (the admin-users Edge Function does the lot
--     admin writes with its own checks).
--   * lot_members: own rows, or the admin of that lot.
--   * audit_log / whatsapp_messages: platform admins, or the admin of the
--     row's lot. Rows without a lot (user changes) are platform-only.
--   * client_error_reports: platform-only (installation diagnostics).
-- vehicles and the branding bucket keep `is_admin()`, which now means "admin
-- of the request's lot" (vehicles are shared across lots, as before).
--
-- handle_auth_user promotes a profile to platform admin when GoTrue
-- app_metadata carries `platform_admin: true` (service role only), or when it
-- is the very first admin of an installation (no admin or platform admin
-- profile exists yet), so a fresh `create-operator.sh <user> <pin> admin`
-- still yields an owner. The promotion is one-way: demotion is a SQL change.

create or replace function public.handle_auth_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
    uname text := lower(split_part(coalesce(new.email, ''), '@', 1));
    display text := coalesce(nullif(new.raw_user_meta_data ->> 'display_name', ''), initcap(uname));
    desired_role text := case
        when new.raw_app_meta_data ->> 'role' = 'admin' then 'admin'
        else 'operator'
    end;
    platform boolean := coalesce(new.raw_app_meta_data ->> 'platform_admin', '') = 'true';
begin
    if uname = '' then
        return new;
    end if;

    if exists (
        select 1 from public.users
         where username = uname
           and auth_user_id is not null
           and auth_user_id <> new.id
    ) then
        raise exception 'UsernameTakenError';
    end if;

    if exists (select 1 from public.users where auth_user_id = new.id) then
        update public.users
           set username = uname,
               display_name = display,
               role = desired_role,
               is_platform_admin = is_platform_admin or platform,
               is_active = true,
               updated_at = now()
         where auth_user_id = new.id;
        return new;
    end if;

    -- Bootstrap: the first admin of an installation owns it.
    if desired_role = 'admin' and not exists (
        select 1 from public.users u
         where u.role = 'admin' or u.is_platform_admin
    ) then
        platform := true;
    end if;

    insert into public.users (auth_user_id, username, display_name, role, is_active, is_platform_admin)
    values (new.id, uname, display, desired_role, true, platform)
    on conflict (username) do update
        set auth_user_id = excluded.auth_user_id,
            display_name = excluded.display_name,
            role = excluded.role,
            is_platform_admin = public.users.is_platform_admin or excluded.is_platform_admin,
            is_active = true,
            updated_at = now()
        where public.users.auth_user_id is null;
    if not found then
        -- Lost a race with a concurrent account for the same username.
        raise exception 'UsernameTakenError';
    end if;
    return new;
end;
$$;

revoke all on function public.handle_auth_user() from public, anon, authenticated;
grant execute on function public.handle_auth_user() to service_role;

-- ---------------------------------------------------------------------------
-- users
-- ---------------------------------------------------------------------------
drop policy if exists users_select_own_or_admin on public.users;
create policy users_select_own_or_admin on public.users
    for select to authenticated
    using (auth_user_id = auth.uid() or public.administers_user(id));

drop policy if exists users_admin_update on public.users;
create policy users_admin_update on public.users
    for update to authenticated
    using ((select public.is_platform_admin()))
    with check ((select public.is_platform_admin()));

drop policy if exists users_admin_delete on public.users;
create policy users_admin_delete on public.users
    for delete to authenticated
    using ((select public.is_platform_admin()));

-- ---------------------------------------------------------------------------
-- lot_members
-- ---------------------------------------------------------------------------
drop policy if exists lot_members_read_own_or_admin on public.lot_members;
create policy lot_members_read_own_or_admin on public.lot_members
    for select to authenticated
    using (user_id = public.current_app_user_id() or public.is_lot_admin(lot_id));

-- ---------------------------------------------------------------------------
-- audit_log / whatsapp_messages / client_error_reports
-- ---------------------------------------------------------------------------
drop policy if exists audit_log_admin_read on public.audit_log;
create policy audit_log_admin_read on public.audit_log
    for select to authenticated
    using (
        (select public.is_platform_admin())
        or (lot_id is not null and public.is_lot_admin(lot_id))
    );

drop policy if exists whatsapp_admin_read on public.whatsapp_messages;
create policy whatsapp_admin_read on public.whatsapp_messages
    for select to authenticated
    using (
        (select public.is_platform_admin())
        or (lot_id is not null and public.is_lot_admin(lot_id))
    );

drop policy if exists client_errors_admin_read on public.client_error_reports;
create policy client_errors_admin_read on public.client_error_reports
    for select to authenticated
    using ((select public.is_platform_admin()));
