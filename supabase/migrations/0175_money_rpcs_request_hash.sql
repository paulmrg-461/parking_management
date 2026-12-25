-- Money RPCs refuse an idempotency key that comes back with another payload.
--
-- Each function is its latest body plus the hash of its own parameters,
-- normalised the way the body normalises them (trimmed text, null = default),
-- so a retry that differs only in blanks still replays. The lot (a header) and
-- everything the server derives stay out of the hash. Signatures and grants
-- are unchanged.

-- ---------------------------------------------------------------------------
-- add_cash_movement (latest body: 0151).
-- ---------------------------------------------------------------------------
create or replace function public.add_cash_movement(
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
    request_hash text := md5(jsonb_build_object(
        'type', p_type,
        'amount', p_amount,
        'reason', btrim(p_reason)
    )::text);
begin
    response := public.claim_idempotent(p_idempotency_key, uid, 'rpc/add_cash_movement', request_hash);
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
            p_idempotency_key, uid, 'rpc/add_cash_movement', 200, response, request_hash
        );
    end if;
    return response;
end;
$$;

revoke all on function public.add_cash_movement(text, integer, text, text) from public, anon;
grant execute on function public.add_cash_movement(text, integer, text, text)
    to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- open_shift (latest body: 0166).
-- ---------------------------------------------------------------------------
create or replace function public.open_shift(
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
    request_hash text := md5(jsonb_build_object(
        'opening_float', coalesce(p_opening_float, 0)
    )::text);
begin
    response := public.claim_idempotent(
        p_idempotency_key, uid, 'rpc/open_shift', request_hash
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
            p_idempotency_key, uid, 'rpc/open_shift', 200, response, request_hash
        );
    end if;
    return response;
end;
$$;

revoke all on function public.open_shift(integer, text) from public, anon;
grant execute on function public.open_shift(integer, text)
    to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- close_shift (latest body: 0155).
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.close_shift(p_counted_cash integer DEFAULT 0, p_notes text DEFAULT NULL::text, p_idempotency_key text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    uid integer := public.require_app_user();
    shift public.shifts%rowtype;
    totals jsonb;
    expected integer;
    counted integer := coalesce(p_counted_cash, 0);
    currency_code text;
    request_hash text := md5(jsonb_build_object(
        'counted_cash', counted,
        'notes', nullif(btrim(coalesce(p_notes, '')), '')
    )::text);
begin
    totals := public.claim_idempotent(p_idempotency_key, uid, 'rpc/close_shift', request_hash);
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
     where u.is_active
       and exists (
           select 1 from public.lot_members lm
            where lm.user_id = u.id and lm.lot_id = shift.lot_id
              and lm.role = 'admin'
       )
    on conflict (dedupe_key) do nothing;

    totals := public.shift_totals(shift.id);
    if p_idempotency_key is not null then
        perform public.remember_idempotent(
            p_idempotency_key, uid, 'rpc/close_shift', 200, totals, request_hash
        );
    end if;
    return totals;
end;
$function$;

revoke all on function public.close_shift(integer, text, text) from public, anon;
grant execute on function public.close_shift(integer, text, text)
    to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- adjust_shift (latest body: 0151).
-- ---------------------------------------------------------------------------
create or replace function public.adjust_shift(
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
    request_hash text := md5(jsonb_build_object(
        'shift_id', p_shift_id,
        'counted_cash', p_counted_cash,
        'reason', btrim(p_reason)
    )::text);
begin
    response := public.claim_idempotent(p_idempotency_key, actor, 'rpc/adjust_shift', request_hash);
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
            p_idempotency_key, actor, 'rpc/adjust_shift', 200, response, request_hash
        );
    end if;
    return response;
end;
$$;

revoke all on function public.adjust_shift(bigint, integer, text, text) from public, anon;
grant execute on function public.adjust_shift(bigint, integer, text, text)
    to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- add_merchant_validation (latest body: 0152).
-- ---------------------------------------------------------------------------
create or replace function public.add_merchant_validation(
    p_merchant_id integer,
    p_session_id integer,
    p_idempotency_key text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    actor integer := public.require_app_user();
    lot integer := public.current_lot_id();
    session public.parking_sessions%rowtype;
    created jsonb;
    request_hash text := md5(jsonb_build_object(
        'merchant_id', p_merchant_id,
        'session_id', p_session_id
    )::text);
begin
    created := public.claim_idempotent(p_idempotency_key, actor, 'rpc/add_merchant_validation', request_hash);
    if created is not null then
        return created;
    end if;

    select * into session from public.parking_sessions s where s.id = p_session_id;
    if not found then
        raise exception 'SessionNotFoundError';
    end if;
    if session.lot_id <> lot then
        raise exception 'LotRequiredError';
    end if;
    if not exists (
        select 1 from public.merchants m
         where m.id = p_merchant_id and m.lot_id = lot
    ) then
        raise exception 'MerchantNotFoundError';
    end if;

    created := public.create_merchant_validation(
        p_merchant_id, p_session_id, 'desk', actor
    );
    created := created || jsonb_build_object(
        'quote', public.fare_quote(p_session_id, now(), 0, false)
    );

    if p_idempotency_key is not null then
        perform public.remember_idempotent(
            p_idempotency_key, actor, 'rpc/add_merchant_validation', 200, created, request_hash
        );
    end if;
    return created;
end;
$$;

revoke all on function public.add_merchant_validation(integer, integer, text) from public, anon;
grant execute on function public.add_merchant_validation(integer, integer, text)
    to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- register_pass_payment (latest body: 0152).
-- ---------------------------------------------------------------------------
create or replace function public.register_pass_payment(
    p_payment_id bigint,
    p_payment_method text default null,
    p_idempotency_key text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    actor integer := public.require_admin();
    payment public.monthly_pass_payments%rowtype;
    method text;
    shift integer;
    vehicle_plate text;
    response jsonb;
    request_hash text := md5(jsonb_build_object(
        'payment_id', p_payment_id,
        'payment_method', nullif(btrim(p_payment_method), '')
    )::text);
begin
    response := public.claim_idempotent(p_idempotency_key, actor, 'rpc/register_pass_payment', request_hash);
    if response is not null then
        return response;
    end if;

    select * into payment
      from public.monthly_pass_payments p
     where p.id = p_payment_id
     for update;
    if not found then
        raise exception 'PaymentNotFoundError';
    end if;
    if payment.lot_id <> public.current_lot_id() then
        raise exception 'LotRequiredError';
    end if;
    if payment.status <> 'pending' then
        raise exception 'PaymentAlreadyProcessedError';
    end if;

    method := coalesce(nullif(btrim(p_payment_method), ''), payment.payment_method);
    if method not in ('cash', 'card', 'transfer') then
        raise exception 'InvalidPaymentMethod';
    end if;

    if method = 'cash' then
        select s.id into shift
          from public.shifts s
         where s.operator_id = actor
           and s.lot_id = public.current_lot_id()
           and s.closed_at is null
         order by s.opened_at desc
         limit 1
         for share;
        if shift is null then
            raise exception 'NoOpenShiftError';
        end if;
    end if;

    update public.monthly_pass_payments
       set status = 'paid',
           payment_method = method,
           paid_at = now(),
           paid_by = actor,
           shift_id = shift
     where id = payment.id
     returning * into payment;

    select v.plate into vehicle_plate
      from public.monthly_passes mp
      join public.vehicles v on v.id = mp.vehicle_id
     where mp.id = payment.monthly_pass_id;

    response := jsonb_build_object(
        'id', payment.id,
        'monthly_pass_id', payment.monthly_pass_id,
        'plate', vehicle_plate,
        'amount', payment.amount,
        'payment_method', payment.payment_method,
        'status', payment.status,
        'paid_at', payment.paid_at
    );
    if p_idempotency_key is not null then
        perform public.remember_idempotent(
            p_idempotency_key, actor, 'rpc/register_pass_payment', 200, response, request_hash
        );
    end if;
    return response;
end;
$$;

revoke all on function public.register_pass_payment(bigint, text, text) from public, anon;
grant execute on function public.register_pass_payment(bigint, text, text)
    to authenticated, service_role;
