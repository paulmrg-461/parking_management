-- An idempotency key is bound to the payload of its first call.
--
-- The store matched a key by user and endpoint only: a client that reused a
-- key for another amount got the first success back and the new amount was
-- lost without a trace. The caller may now pass a hash of its business
-- parameters; when the stored hash and the new one are both known and differ,
-- the call fails with IdempotencyKeyReusedError.
--
-- A null hash on either side (rows written before this migration, callers
-- that pass none) replays as before. The hash is a trailing DEFAULT NULL
-- parameter, so the old signatures are dropped: keeping them would make the
-- calls ambiguous. The RPCs start passing it in 0175 and 0176.

alter table public.idempotency_keys
    add column if not exists request_hash text;

comment on column public.idempotency_keys.request_hash is
    'md5 of the business parameters of the first call; null = not checked';

drop function if exists public.claim_idempotent(text, integer, text);
drop function if exists public.replay_idempotent(text, integer, text);
drop function if exists public.remember_idempotent(text, integer, text, integer, jsonb);

create function public.replay_idempotent(
    p_key text,
    p_user_id integer,
    p_endpoint text,
    p_hash text default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    stored public.idempotency_keys%rowtype;
begin
    select * into stored from public.idempotency_keys ik where ik.key = p_key;
    if not found then
        return null;
    end if;
    if stored.user_id <> p_user_id or stored.endpoint <> p_endpoint then
        raise exception 'IdempotencyKeyInUseError';
    end if;
    -- Null (unknown) on either side is not a mismatch.
    if stored.request_hash <> p_hash then
        raise exception 'IdempotencyKeyReusedError';
    end if;
    return stored.response_body::jsonb;
end;
$$;

create function public.claim_idempotent(
    p_key text,
    p_user_id integer,
    p_endpoint text,
    p_hash text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
begin
    if p_key is null then
        return null;
    end if;
    if length(btrim(p_key)) = 0 or length(p_key) > 100 then
        raise exception 'InvalidIdempotencyKeyError';
    end if;
    perform pg_advisory_xact_lock(hashtext('idempotency:' || p_key));
    return public.replay_idempotent(p_key, p_user_id, p_endpoint, p_hash);
end;
$$;

create function public.remember_idempotent(
    p_key text,
    p_user_id integer,
    p_endpoint text,
    p_status_code integer,
    p_response jsonb,
    p_hash text default null
)
returns void
language sql
security definer
set search_path = public
as $$
    insert into public.idempotency_keys (
        key, user_id, endpoint, status_code, response_body, created_at, request_hash
    )
    values (
        p_key, p_user_id, p_endpoint, p_status_code, p_response::text, now(), p_hash
    )
    on conflict (key) do nothing;
$$;

revoke all on function public.replay_idempotent(text, integer, text, text)
    from public, anon, authenticated;
revoke all on function public.claim_idempotent(text, integer, text, text)
    from public, anon, authenticated;
revoke all on function public.remember_idempotent(text, integer, text, integer, jsonb, text)
    from public, anon, authenticated;
grant execute on function public.replay_idempotent(text, integer, text, text)
    to postgres, service_role;
grant execute on function public.claim_idempotent(text, integer, text, text)
    to postgres, service_role;
grant execute on function public.remember_idempotent(text, integer, text, integer, jsonb, text)
    to postgres, service_role;
