-- A withdrawal cannot take more than the expected cash of the open shift, for
-- every role (SEC-10). Only the app checked it, against a figure that could be
-- old.
--
-- * The limit is `shift_totals(...) ->> 'expected_cash'`: the figure of the
--   shift page and of `close_shift`.
-- * Lock: a withdrawal takes the shift row FOR UPDATE (deposits and
--   adjustments keep FOR SHARE), so two of them cannot both see the same cash.
-- * The key is claimed first: the retry of an accepted withdrawal replays.
-- * The message is an error that older apps already translate. The hint names
--   the exact rule and the detail is the available amount, in minor units.
-- * Nothing is checked or changed in past movements. A shift that is already
--   negative offers 0 and can still be closed.
-- Body: 0175. Same signature and grants.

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
    available integer;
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

    if p_type = 'withdrawal' then
        -- Waits for the sales and movements in flight (they hold FOR SHARE) and
        -- for another withdrawal, so the total below already counts them.
        select s.id into shift_id
          from public.shifts s
         where s.operator_id = uid
           and s.lot_id = public.current_lot_id()
           and s.closed_at is null
         order by s.opened_at desc
         limit 1
         for update;
    else
        select s.id into shift_id
          from public.shifts s
         where s.operator_id = uid
           and s.lot_id = public.current_lot_id()
           and s.closed_at is null
         order by s.opened_at desc
         limit 1
         for share;
    end if;
    if shift_id is null then
        raise exception 'NoOpenShiftError';
    end if;

    if p_type = 'withdrawal' then
        available := greatest(
            (public.shift_totals(shift_id) ->> 'expected_cash')::integer, 0);
        if p_amount > available then
            raise exception using
                message = 'InvalidCashMovementAmount',
                hint = 'WithdrawalExceedsCashError',
                detail = available::text;
        end if;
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
