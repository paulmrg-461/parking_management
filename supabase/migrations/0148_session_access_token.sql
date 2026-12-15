-- Security: the public evidence page is keyed by a random token, not by
-- (sequential session id + plate).
--
-- The receipt QR carried `?session=<id>` and the customer typed the plate.
-- Session ids are sequential and plates are printed on the cars, so anyone
-- could walk the ids with a plate seen in the lot and pull that visit's
-- photos, times and amounts. Every session now carries `access_token`: 128
-- random bits (pgcrypto `gen_random_bytes(16)`, hex), unique, backfilled for
-- existing rows.
--
-- SQL API:
--   * `session_access_token(p_session_id bigint) -> text` (authenticated):
--     the token for a session of the caller's current lot, for printing the
--     receipt QR (`/evidence?t=<token>`). Raises `SessionNotFoundError`
--     otherwise. Staff may also read `parking_sessions.access_token` through
--     the existing lot-scoped select policy.
--   * `public_evidence_lookup(p_token text) -> jsonb` (service_role only):
--     `{session_id, lot_id, plate, entry_time, exit_time, status}` or null.
--     For the `public-evidence` Edge Function, which then signs the media of
--     `session_id` exactly as it does today.
--   * `public_session_summary_by_token(p_token text) -> jsonb` (anon): the
--     same payload as `public_session_summary(id, plate)`; raises
--     `SessionNotFoundError` for an unknown token.
--
-- Compatibility: `public_session_summary(bigint, text)` and the id+plate
-- query of the Edge Function keep working until the app prints token links;
-- remove the id+plate path once printed receipts with old links have aged
-- out of the evidence retention window.

-- A volatile default on ADD COLUMN is evaluated per row during the table
-- rewrite, so existing sessions get distinct tokens without an UPDATE (no
-- audit/row-version triggers fire for the backfill).
alter table public.parking_sessions
    add column if not exists access_token text not null
    default encode(extensions.gen_random_bytes(16), 'hex');

create unique index if not exists uq_sessions_access_token
    on public.parking_sessions (access_token);

create or replace function public.session_access_token(p_session_id bigint)
returns text
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    token text;
begin
    perform public.require_app_user();
    select s.access_token into token
      from public.parking_sessions s
     where s.id = p_session_id
       and s.lot_id = public.current_lot_id();
    if token is null then
        raise exception 'SessionNotFoundError';
    end if;
    return token;
end;
$$;

revoke all on function public.session_access_token(bigint) from public, anon;
grant execute on function public.session_access_token(bigint) to authenticated, service_role;

create or replace function public.public_evidence_lookup(p_token text)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
    select jsonb_build_object(
        'session_id', s.id,
        'lot_id', s.lot_id,
        'plate', v.plate,
        'entry_time', s.entry_time,
        'exit_time', s.exit_time,
        'status', s.status
    )
      from public.parking_sessions s
      join public.vehicles v on v.id = s.vehicle_id
     where p_token ~ '^[0-9a-f]{32}$'
       and s.access_token = p_token
$$;

revoke all on function public.public_evidence_lookup(text) from public, anon, authenticated;
grant execute on function public.public_evidence_lookup(text) to service_role;

create or replace function public.public_session_summary_by_token(p_token text)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    found_session jsonb;
begin
    found_session := public.public_evidence_lookup(lower(btrim(coalesce(p_token, ''))));
    if found_session is null then
        raise exception 'SessionNotFoundError';
    end if;
    return public.public_session_summary(
        (found_session ->> 'session_id')::bigint,
        found_session ->> 'plate'
    );
end;
$$;

revoke all on function public.public_session_summary_by_token(text) from public;
grant execute on function public.public_session_summary_by_token(text)
    to anon, authenticated, service_role;
