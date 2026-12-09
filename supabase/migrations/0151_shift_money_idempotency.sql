-- Idempotent shift money writes.
--
-- A deposit/withdrawal, a close or an admin adjustment whose response is lost
-- (timeout, dropped connection) used to be unsafe to retry: the retry wrote a
-- second cash movement / adjustment row, or failed with NoOpenShiftError
-- after a close that had in fact succeeded. Each RPC now takes an optional
-- `p_idempotency_key` (the client's per-attempt reference) and uses the same
-- store as check-in/check-out (`replay_idempotent` / `remember_idempotent`):
-- the first call records its response, a retry with the same key returns it
-- unchanged. Calls without a key behave exactly as before.
--
-- `claim_idempotent` serializes concurrent calls with the same key (an
-- advisory lock held until commit) before looking the key up, so a double
-- submit cannot run the write twice either.
--
-- The functions are dropped and recreated with the key as a trailing
-- DEFAULT NULL parameter (a second overload would make PostgREST calls
-- ambiguous); 0149 closed the default privileges, so every grant is explicit.

-- ---------------------------------------------------------------------------
-- claim_idempotent: lock the key, then replay it (null = first call).
-- ---------------------------------------------------------------------------
create or replace function public.claim_idempotent(
    p_key text,
    p_user_id integer,
    p_endpoint text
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
    return public.replay_idempotent(p_key, p_user_id, p_endpoint);
end;
$$;

revoke all on function public.claim_idempotent(text, integer, text)
    from public, anon, authenticated;
grant execute on function public.claim_idempotent(text, integer, text)
    to postgres, service_role;

-- ---------------------------------------------------------------------------
-- add_cash_movement (latest body: 0073).
-- ---------------------------------------------------------------------------
drop function if exists public.add_cash_movement(text, integer, text);

create function public.add_cash_movement(
    p_type text,
    p_amount integer,
    p_reason text,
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
    response := public.claim_idempotent(p_idempotency_key, uid, 'rpc/add_cash_movement');
    if response is not null then
        return response;
    end if;

    if p_type not in ('withdrawal', 'deposit', 'adjustment') then
        raise exception 'InvalidCashMovementType';
    end if;
    if coalesce(p_amount, 0) <= 0 then
        raise exception 'InvalidCashMovementAmount';
    end if;
    if p_reason is null or length(btrim(p_reason)) = 0 then
        raise exception 'CashMovementReasonRequired';
    end if;

    select s.id into shift_id
      from public.shifts s
     where s.operator_id = uid
       and s.lot_id = public.current_lot_id()
       and s.closed_at is null
     order by s.opened_at desc
     limit 1
     for share;
    if shift_id is null then
        raise exception 'NoOpenShiftError';
    end if;

    insert into public.cash_movements (shift_id, type, amount, reason, created_by)
    values (shift_id, p_type, p_amount, btrim(p_reason), uid);

    response := public.shift_totals(shift_id);
    if p_idempotency_key is not null then
        perform public.remember_idempotent(
            p_idempotency_key, uid, 'rpc/add_cash_movement', 200, response
        );
    end if;
    return response;
end;
$$;

revoke all on function public.add_cash_movement(text, integer, text, text) from public, anon;
grant execute on function public.add_cash_movement(text, integer, text, text)
    to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- close_shift (latest body: 0073).
-- ---------------------------------------------------------------------------
drop function if exists public.close_shift(integer, text);

create function public.close_shift(
    p_counted_cash integer default 0,
    p_notes text default null,
    p_idempotency_key text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    uid integer := public.require_app_user();
    shift public.shifts%rowtype;
    totals jsonb;
    expected integer;
    counted integer := coalesce(p_counted_cash, 0);
    currency_code text;
begin
    totals := public.claim_idempotent(p_idempotency_key, uid, 'rpc/close_shift');
    if totals is not null then
        return totals;
    end if;

    if counted < 0 then
        raise exception 'InvalidCountedCashError';
    end if;

    -- FOR UPDATE waits for in-flight check-outs / movements / pass payments
    -- (they hold FOR SHARE); the totals below run in a later statement and
    -- therefore see their committed rows.
    select * into shift
      from public.shifts s
     where s.operator_id = uid
       and s.lot_id = public.current_lot_id()
       and s.closed_at is null
     order by s.opened_at desc
     limit 1
     for update;
    if not found then
        raise exception 'NoOpenShiftError';
    end if;

    totals := public.shift_totals(shift.id);
    expected := (totals ->> 'expected_cash')::integer;

    update public.shifts
       set closed_at = now(),
           counted_cash = counted,
           expected_cash = expected,
           difference = counted - expected,
           notes = nullif(btrim(coalesce(p_notes, '')), '')
     where id = shift.id;

    select ps.currency into currency_code
      from public.parking_settings ps
     where ps.lot_id = shift.lot_id;

    insert into public.notifications (user_id, type, title, body, data, dedupe_key, lot_id)
    select u.id,
           'shift_closed',
           'Turno cerrado',
           'Diferencia de caja: ' || public.format_money(counted - expected, currency_code),
           jsonb_build_object(
               'shift_id', shift.id,
               'counted_cash', counted,
               'expected_cash', expected,
               'difference', counted - expected
           ),
           'shift_close:' || shift.id || ':user:' || u.id,
           shift.lot_id
      from public.users u
     where u.role = 'admin' and u.is_active
       and exists (
           select 1 from public.lot_members lm
            where lm.user_id = u.id and lm.lot_id = shift.lot_id
       )
    on conflict (dedupe_key) do nothing;

    totals := public.shift_totals(shift.id);
    if p_idempotency_key is not null then
        perform public.remember_idempotent(
            p_idempotency_key, uid, 'rpc/close_shift', 200, totals
        );
    end if;
    return totals;
end;
$$;

revoke all on function public.close_shift(integer, text, text) from public, anon;
grant execute on function public.close_shift(integer, text, text)
    to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- adjust_shift (latest body: 0024).
-- ---------------------------------------------------------------------------
drop function if exists public.adjust_shift(bigint, integer, text);

create function public.adjust_shift(
    p_shift_id bigint,
    p_counted_cash integer,
    p_reason text,
    p_idempotency_key text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    actor integer := public.require_admin();
    shift public.shifts%rowtype;
    new_difference integer;
    response jsonb;
begin
    response := public.claim_idempotent(p_idempotency_key, actor, 'rpc/adjust_shift');
    if response is not null then
        return response;
    end if;

    if coalesce(p_counted_cash, -1) < 0 then
        raise exception 'InvalidCountedCashError';
    end if;
    if p_reason is null or length(btrim(p_reason)) = 0 then
        raise exception 'ShiftAdjustmentReasonRequired';
    end if;

    select * into shift from public.shifts s where s.id = p_shift_id for update;
    if not found then
        raise exception 'ShiftNotFoundError';
    end if;
    if shift.closed_at is null then
        raise exception 'ShiftStillOpenError';
    end if;
    if shift.lot_id <> public.current_lot_id() then
        raise exception 'LotRequiredError';
    end if;

    new_difference := p_counted_cash - shift.expected_cash;

    insert into public.shift_adjustments (
        shift_id, old_counted, new_counted,
        old_difference, new_difference, reason, adjusted_by
    )
    values (
        shift.id, coalesce(shift.counted_cash, 0), p_counted_cash,
        coalesce(shift.difference, 0), new_difference,
        btrim(p_reason), actor
    );

    update public.shifts
       set counted_cash = p_counted_cash,
           difference = new_difference
     where id = shift.id;

    response := public.shift_totals(shift.id);
    if p_idempotency_key is not null then
        perform public.remember_idempotent(
            p_idempotency_key, actor, 'rpc/adjust_shift', 200, response
        );
    end if;
    return response;
end;
$$;

revoke all on function public.adjust_shift(bigint, integer, text, text) from public, anon;
grant execute on function public.adjust_shift(bigint, integer, text, text)
    to authenticated, service_role;
