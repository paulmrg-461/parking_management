-- Accounts get their role, lot and ownership from GoTrue's SECOND write.
--
-- GoTrue creates a user in one transaction but two statements: it inserts
-- `auth.users` without the caller's `app_metadata` and then updates the row.
-- `handle_auth_user` read `role`, `platform_admin` and `initial_lot_id` only on
-- the insert, where they are always missing, so on every real installation:
--   * the first admin was not the platform admin (0153 bootstrap) and stayed
--     `operator` in its lot: it could not even create a tariff;
--   * later admins were `operator` in their lot;
--   * a user created for lot N joined lot 1 instead (0163), and `admin-users`
--     only added lot N on top, so the access to lot 1 stayed.
--
-- The insert now leaves a transaction-local mark with the account id. While it
-- is there, the update finishes the creation: ownership, lot and lot role. A
-- later metadata change (role edit, display name) runs in another transaction,
-- has no mark and behaves as before. A profile that existed without account
-- keeps its memberships. Latest body: 0163.
-- Regression test with a real GoTrue: supabase/tests/bootstrap_admin.sh.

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
               is_active = true,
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
grant execute on function public.handle_auth_user() to service_role;

-- Repair: an installation without any platform admin was bootstrapped by the
-- broken path and nobody can manage its lots. Its oldest active admin is the
-- account that should have owned it. Installations that have one are untouched.
with owner as (
    update public.users
       set is_platform_admin = true
     where id = (
           select u.id from public.users u
            where u.role = 'admin' and u.is_active and u.auth_user_id is not null
            order by u.id limit 1)
       and not exists (select 1 from public.users p where p.is_platform_admin)
    returning id
)
update public.lot_members lm
   set role = 'admin'
  from owner
 where lm.user_id = owner.id
   and lm.role <> 'admin';
