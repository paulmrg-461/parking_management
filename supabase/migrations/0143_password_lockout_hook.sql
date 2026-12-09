-- Security: per-account lockout for password (PIN) logins.
--
-- Operator PINs are 6 digits, so GoTrue's per-IP rate limit is the only thing
-- between a guesser and 10^6 combinations — and IPs rotate. GoTrue calls the
-- `password_verification_attempt` hook after every password check with
-- `{user_id, valid}`; this function counts consecutive failures per account
-- and, after `max_failures` within `window`, rejects every attempt (valid or
-- not, so the lock is not an oracle) until `locked_until`. A valid password
-- outside a lock clears the counter.
--
-- Enabled in supabase/docker-compose.yml with
--   GOTRUE_HOOK_PASSWORD_VERIFICATION_ATTEMPT_ENABLED=true
--   GOTRUE_HOOK_PASSWORD_VERIFICATION_ATTEMPT_URI=pg-functions://postgres/public/password_verification_attempt
-- GoTrue runs it as `supabase_auth_admin`; nothing else may call it.
-- An admin unlocks an account early with
--   delete from public.auth_password_failures where user_id = '<auth uuid>';

create table if not exists public.auth_password_failures (
    user_id         uuid        primary key,
    failures        integer     not null default 0,
    last_failed_at  timestamptz,
    locked_until    timestamptz
);

alter table public.auth_password_failures enable row level security;
revoke all on public.auth_password_failures from public, anon, authenticated;

create or replace function public.password_verification_attempt(event jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    max_failures constant integer := 5;
    failure_window constant interval := interval '15 minutes';
    lock_for constant interval := interval '15 minutes';
    uid uuid;
    valid boolean := coalesce((event ->> 'valid')::boolean, false);
    entry public.auth_password_failures%rowtype;
begin
    begin
        uid := (event ->> 'user_id')::uuid;
    exception when others then
        uid := null;
    end;
    if uid is null then
        return jsonb_build_object('decision', 'continue');
    end if;

    select * into entry
      from public.auth_password_failures
     where user_id = uid
       for update;

    if found and entry.locked_until is not null and entry.locked_until > now() then
        return jsonb_build_object(
            'decision', 'reject',
            'message', 'Demasiados intentos fallidos. Intenta de nuevo más tarde.',
            'should_logout_user', false
        );
    end if;

    if valid then
        delete from public.auth_password_failures where user_id = uid;
        return jsonb_build_object('decision', 'continue');
    end if;

    insert into public.auth_password_failures (user_id, failures, last_failed_at)
    values (uid, 1, now())
    on conflict (user_id) do update
        set failures = case
                when public.auth_password_failures.last_failed_at > now() - failure_window
                 and public.auth_password_failures.locked_until is null
                    then public.auth_password_failures.failures + 1
                else 1
            end,
            last_failed_at = now(),
            locked_until = null
    returning * into entry;

    if entry.failures >= max_failures then
        update public.auth_password_failures
           set locked_until = now() + lock_for
         where user_id = uid;
        return jsonb_build_object(
            'decision', 'reject',
            'message', 'Demasiados intentos fallidos. Intenta de nuevo más tarde.',
            'should_logout_user', false
        );
    end if;
    return jsonb_build_object('decision', 'continue');
end;
$$;

revoke all on function public.password_verification_attempt(jsonb)
    from public, anon, authenticated;
grant usage on schema public to supabase_auth_admin;
grant execute on function public.password_verification_attempt(jsonb)
    to supabase_auth_admin;
