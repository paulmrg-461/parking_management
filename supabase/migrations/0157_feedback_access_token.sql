-- Security: the public feedback survey is keyed by the session access token
-- (0148), not by (sequential session id + plate).
--
-- The receipt link carried `?session=<id>&plate=<plate>`. Ids are sequential
-- and plates are printed on the cars, so anyone could walk the ids with a
-- plate seen in the lot and rate (or probe) someone else's visit. The survey
-- link is now `/feedback?t=<token>` with the same 128-bit token as
-- `/evidence?t=`.
--
-- SQL API (anon, token-gated; same validation and limits as the id+plate
-- originals, which they delegate to after resolving the token):
--   * `public_feedback_session_by_token(p_token text) -> jsonb`: the lookup
--     payload, or null for an unknown/malformed token.
--   * `public_submit_feedback_by_token(p_token text, p_rating integer,
--     p_comment text) -> jsonb`: raises `SessionNotFoundError` for an unknown
--     token or an open session, `InvalidDataError` for a bad rating/comment and
--     `FeedbackAlreadyError` on a second answer (one row per session).
--
-- Compatibility: `public_feedback_session(bigint, text)` and
-- `public_submit_feedback(bigint, text, integer, text)` stay for receipts
-- already printed; drop them once those age out.

create or replace function public.public_feedback_session_by_token(p_token text)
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
        return null;
    end if;
    return public.public_feedback_session(
        (found_session ->> 'session_id')::bigint,
        found_session ->> 'plate'
    );
end;
$$;

revoke all on function public.public_feedback_session_by_token(text) from public;
grant execute on function public.public_feedback_session_by_token(text)
    to anon, authenticated, service_role;

create or replace function public.public_submit_feedback_by_token(
    p_token text,
    p_rating integer,
    p_comment text default null
)
returns jsonb
language plpgsql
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
    return public.public_submit_feedback(
        (found_session ->> 'session_id')::bigint,
        found_session ->> 'plate',
        p_rating,
        p_comment
    );
end;
$$;

revoke all on function public.public_submit_feedback_by_token(text, integer, text)
    from public;
grant execute on function public.public_submit_feedback_by_token(text, integer, text)
    to anon, authenticated, service_role;
