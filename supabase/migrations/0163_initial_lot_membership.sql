-- Initial lot membership: a user created for lot N is never a member of lot 1.
--
-- Until now the profile trigger always inserted lot 1 and `admin-users` deleted
-- that row after assigning the requested lot. Between both statements the new
-- user could read lot 1, and a failed delete left the stray membership forever.
--
-- Now `handle_auth_user` passes the lot from `app_metadata.initial_lot_id`
-- (service-role only: clients cannot write `app_metadata`) through a
-- transaction-local setting, and the profile trigger uses it instead of the
-- default. Without the setting the old behaviour is kept (lot 1), so direct
-- profile inserts and existing flows do not change.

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

    -- The profile trigger reads this instead of the default lot. Transaction
    -- local (`true`) so it never leaks to another statement or session.
    perform set_config(
        'app.initial_lot_id',
        coalesce(new.raw_app_meta_data ->> 'initial_lot_id', ''),
        true
    );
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
    -- `set_config` is a statement and would overwrite FOUND: reset it only
    -- after the insert result has been checked.
    perform set_config('app.initial_lot_id', '', true);
    return new;
end;
$$;
revoke all on function public.handle_auth_user() from public, anon, authenticated;
grant execute on function public.handle_auth_user() to service_role;

create or replace function public.add_default_lot_member()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
    requested text := nullif(current_setting('app.initial_lot_id', true), '');
    lot integer := coalesce(requested::integer, 1);
begin
    insert into public.lot_members (user_id, lot_id, role)
    values (new.id, lot, new.role)
    on conflict (user_id, lot_id) do nothing;
    return new;
end;
$$;
revoke all on function public.add_default_lot_member() from public, anon, authenticated;
grant execute on function public.add_default_lot_member() to service_role;
