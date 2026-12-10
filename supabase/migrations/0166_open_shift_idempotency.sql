-- `open_shift` with an idempotency key.
--
-- A lost response on a successful open made the operator see
-- "shift already open" and wonder whether it had opened. The other shift
-- writers (`add_cash_movement`, `close_shift`, `adjust_shift`) already replay
-- a retried call with the same key (`0151`); `open_shift` was the exception.
--
-- The key is the last parameter with a default, so a caller that does not send
-- it keeps the old behaviour and PostgREST never sees two overloads.

drop function if exists public.open_shift(integer);

create function public.open_shift(
    p_opening_float integer default 0,
    p_idempotency_key text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    uid integer := public.require_app_user();
    shift_id bigint;
    response jsonb;
begin
    response := public.claim_idempotent(
        p_idempotency_key, uid, 'rpc/open_shift'
    );
    if response is not null then
        return response;
    end if;

    if coalesce(p_opening_float, 0) < 0 then
        raise exception 'InvalidOpeningFloatError';
    end if;
    begin
        insert into public.shifts (operator_id, opening_float, lot_id)
        values (uid, coalesce(p_opening_float, 0), public.current_lot_id())
        returning id into shift_id;
    exception when unique_violation then
        raise exception 'ShiftAlreadyOpenError';
    end;
    response := public.shift_totals(shift_id);
    if p_idempotency_key is not null then
        perform public.remember_idempotent(
            p_idempotency_key, uid, 'rpc/open_shift', 200, response
        );
    end if;
    return response;
end;
$$;

revoke all on function public.open_shift(integer, text) from public, anon;
grant execute on function public.open_shift(integer, text)
    to authenticated, service_role;
