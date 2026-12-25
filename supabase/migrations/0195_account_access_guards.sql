-- A deactivated or deleted account stays out.
--
-- * `handle_auth_user` set `is_active = true` on every change of the email or
--   the app metadata, so renaming a deactivated user (or changing their role)
--   gave the access back. Only the creation of an account activates it now;
--   `admin-users` writes `is_active` itself when a person turns it on.
-- * Deleting an account removes the GoTrue user, but the profile stays when it
--   has sessions, shifts or movements (foreign keys). It kept `is_active` and
--   its memberships: the access token worked until it expired, and the ghost
--   counted as "another active admin". A trigger deactivates the profile in the
--   transaction that deletes the account. History keeps its author.
-- * `set_lot_member` counted deactivated admins as the last admin of a lot, and
--   two demotions at once could both pass. It locks the admin rows of the lot.
--
-- Data: profiles whose account no longer exists are deactivated. Nobody can
-- sign in with them. Profiles that never had an account are not touched.
-- Locks: rows only. Bodies: 0172 and 0154, same signatures and grants.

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
    initial_lot text := coalesce(new.raw_app_meta_data ->> 'initial_lot_id', '');
    -- 'new:<id>' or 'claimed:<id>' while GoTrue is still creating that account.
    creating text := coalesce(current_setting('app.creating_auth_user', true), '');
    known_profile boolean;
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

    -- Bootstrap: the first admin of an installation owns it. Only while the
    -- account is being created: promoting an operator later never does this.
    if desired_role = 'admin'
       and (tg_op = 'INSERT' or creating in ('new:' || new.id, 'claimed:' || new.id))
       and not exists (
        select 1 from public.users u
         where (u.role = 'admin' or u.is_platform_admin)
           and u.auth_user_id is distinct from new.id
    ) then
        platform := true;
    end if;

    if exists (select 1 from public.users where auth_user_id = new.id) then
        update public.users
           set username = uname,
               display_name = display,
               role = desired_role,
               is_platform_admin = is_platform_admin or platform,
               updated_at = now()
         where auth_user_id = new.id;
        if creating = 'new:' || new.id then
            -- The insert had no metadata yet: replace its default membership.
            delete from public.lot_members lm
             using public.users u
             where u.id = lm.user_id and u.auth_user_id = new.id;
            insert into public.lot_members (user_id, lot_id, role)
            select u.id, coalesce(nullif(initial_lot, '')::integer, 1), u.role
              from public.users u where u.auth_user_id = new.id;
        end if;
        return new;
    end if;

    -- The profile trigger reads this instead of the default lot. Transaction
    -- local (`true`) so it never leaks to another statement or session.
    perform set_config('app.initial_lot_id', initial_lot, true);
    known_profile := exists (select 1 from public.users where username = uname);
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
    perform set_config(
        'app.creating_auth_user',
        case when known_profile then 'claimed:' else 'new:' end || new.id,
        true
    );
    return new;
end;
$$;

revoke all on function public.handle_auth_user() from public, anon, authenticated;

create or replace function public.handle_auth_user_deleted()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    update public.users
       set is_active = false,
           updated_at = now()
     where auth_user_id = old.id
       and is_active;
    return old;
end;
$$;

revoke all on function public.handle_auth_user_deleted() from public, anon, authenticated;

drop trigger if exists on_auth_user_deleted on auth.users;
create trigger on_auth_user_deleted
    after delete on auth.users
    for each row execute function public.handle_auth_user_deleted();

update public.users u
   set is_active = false,
       updated_at = now()
 where u.is_active
   and u.auth_user_id is not null
   and not exists (select 1 from auth.users a where a.id = u.auth_user_id);

CREATE OR REPLACE FUNCTION public.set_lot_member(p_user_id integer, p_lot_id integer, p_role text DEFAULT 'operator'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    role_value text := coalesce(p_role, 'operator');
    existing_role text;
begin
    perform public.require_platform_admin();
    if role_value not in ('operator', 'admin') then
        raise exception 'InvalidDataError';
    end if;
    if not exists (select 1 from public.parking_lots l where l.id = p_lot_id) then
        raise exception 'LotNotFoundError';
    end if;
    if not exists (select 1 from public.users u where u.id = p_user_id) then
        raise exception 'UserNotFoundError';
    end if;

    select lm.role into existing_role
      from public.lot_members lm
     where lm.user_id = p_user_id and lm.lot_id = p_lot_id;

    if existing_role = 'admin' and role_value <> 'admin' then
        -- Two demotions at once wait here, so both cannot see the other admin.
        perform 1 from public.lot_members lm
          where lm.lot_id = p_lot_id and lm.role = 'admin'
          order by lm.user_id
            for update;
        if not exists (
            select 1 from public.lot_members lm
              join public.users u on u.id = lm.user_id and u.is_active
             where lm.lot_id = p_lot_id
               and lm.role = 'admin'
               and lm.user_id <> p_user_id
        ) then
            raise exception 'LastAdminError';
        end if;
    end if;

    insert into public.lot_members (user_id, lot_id, role)
    values (p_user_id, p_lot_id, role_value)
    on conflict (user_id, lot_id) do update set role = excluded.role;

    return jsonb_build_object(
        'user_id', p_user_id,
        'lot_id', p_lot_id,
        'role', role_value
    );
end;
$function$;

revoke all on function public.set_lot_member(integer, integer, text) from public, anon;
grant execute on function public.set_lot_member(integer, integer, text)
    to authenticated, service_role;
