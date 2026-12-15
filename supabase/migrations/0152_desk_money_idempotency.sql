-- Idempotent desk money writes: merchant validation at the desk and the
-- desk registration of a monthly pass payment (cash/card/transfer).
--
-- Same contract as 0151: an optional trailing `p_idempotency_key`; the first
-- call records its response, a retry with the same key replays it instead of
-- failing with AlreadyValidatedError / PaymentAlreadyProcessedError (which
-- the desk showed as an error although the money was registered). Calls
-- without a key behave exactly as before. Explicit grants (0149).

-- ---------------------------------------------------------------------------
-- add_merchant_validation (latest body: 0119).
-- ---------------------------------------------------------------------------
drop function if exists public.add_merchant_validation(integer, integer);

create function public.add_merchant_validation(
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
begin
    created := public.claim_idempotent(p_idempotency_key, actor, 'rpc/add_merchant_validation');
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
            p_idempotency_key, actor, 'rpc/add_merchant_validation', 200, created
        );
    end if;
    return created;
end;
$$;

revoke all on function public.add_merchant_validation(integer, integer, text) from public, anon;
grant execute on function public.add_merchant_validation(integer, integer, text)
    to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- register_pass_payment (latest body: 0073).
-- ---------------------------------------------------------------------------
drop function if exists public.register_pass_payment(bigint, text);

create function public.register_pass_payment(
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
begin
    response := public.claim_idempotent(p_idempotency_key, actor, 'rpc/register_pass_payment');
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
            p_idempotency_key, actor, 'rpc/register_pass_payment', 200, response
        );
    end if;
    return response;
end;
$$;

revoke all on function public.register_pass_payment(bigint, text, text) from public, anon;
grant execute on function public.register_pass_payment(bigint, text, text)
    to authenticated, service_role;
