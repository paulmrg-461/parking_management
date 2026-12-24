-- AI ledger: close a reservation without the caller's token.
--
-- `ai_usage_record` runs as the user, so a token that expired while the answer
-- was being written left the reservation open and its worst case (60000 tokens)
-- counted against the lot for the whole day. The Edge Function now closes the
-- reservation it opened with the service role. `ai_usage_record` stays for the
-- functions deployed before this migration.
--
--   * service_role only: a user can never write usage for somebody else.
--   * lot and feature must match the reservation, so a wrong id cannot close
--     the reservation of another lot or of another function.
--   * only a `reserved` row changes; a closed one answers false and is left as
--     it was, so a retry is harmless.

create or replace function public.ai_usage_close(
    p_request_id bigint,
    p_lot_id integer,
    p_feature text,
    p_usage jsonb
)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
    status_value text := lower(btrim(coalesce(p_usage ->> 'status', '')));
begin
    if status_value not in ('ok', 'error', 'refused', 'timeout') then
        raise exception 'InvalidDataError';
    end if;

    update public.ai_requests r
       set status = status_value,
           model = left(nullif(btrim(coalesce(p_usage ->> 'model', '')), ''), 64),
           input_tokens = least(greatest(coalesce((p_usage ->> 'input_tokens')::integer, 0), 0), 10000000),
           output_tokens = least(greatest(coalesce((p_usage ->> 'output_tokens')::integer, 0), 0), 10000000),
           cache_read_tokens = least(greatest(coalesce((p_usage ->> 'cache_read_tokens')::integer, 0), 0), 10000000),
           cache_write_tokens = least(greatest(coalesce((p_usage ->> 'cache_write_tokens')::integer, 0), 0), 10000000),
           tool_calls = least(greatest(coalesce((p_usage ->> 'tool_calls')::integer, 0), 0), 100000),
           duration_ms = least(greatest(coalesce((p_usage ->> 'duration_ms')::integer, 0), 0), 86400000),
           error_code = nullif(left(btrim(coalesce(p_usage ->> 'error_code', '')), 64), ''),
           finished_at = now()
     where r.id = p_request_id
       and r.lot_id = p_lot_id
       and r.feature = p_feature
       and r.status = 'reserved';
    return found;
end;
$$;

revoke all on function public.ai_usage_close(bigint, integer, text, jsonb)
    from public, anon, authenticated;
grant execute on function public.ai_usage_close(bigint, integer, text, jsonb)
    to service_role;
