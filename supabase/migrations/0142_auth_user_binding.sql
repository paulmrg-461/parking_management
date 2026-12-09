-- Security: a GoTrue account can never take over another account's profile.
--
-- The auth mirror (0002) upserted `public.users` by username with
-- `on conflict (username) do update set auth_user_id = excluded.auth_user_id`.
-- Usernames are the email local part, so a second account `admin@anything`
-- (self-signup, or a typo by whoever creates accounts) silently rebound the
-- existing `admin` profile — role, lots, shifts and history — to the new
-- credential. Now a username that already belongs to a different auth user
-- raises `UsernameTakenError` and GoTrue rolls the account back.
--
-- A profile row without an auth user (`auth_user_id is null`, provisioned
-- before Supabase Auth) may still be claimed once: that is how legacy
-- profiles are linked, and only the service role can create auth users while
-- signups are disabled.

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
               is_active = true,
               updated_at = now()
         where auth_user_id = new.id;
        return new;
    end if;

    insert into public.users (auth_user_id, username, display_name, role, is_active)
    values (new.id, uname, display, desired_role, true)
    on conflict (username) do update
        set auth_user_id = excluded.auth_user_id,
            display_name = excluded.display_name,
            role = excluded.role,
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
