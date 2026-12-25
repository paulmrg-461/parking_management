-- Two gaps of the desk.
--
-- 1. The admins of the lot hear about an exit that ended in 0 because of
--    merchant validations the same operator had applied. Nothing is blocked and
--    no price changes; the text only says what happened.
--    * Grouped, unread again when it grows, never raises and never counts a
--      replay, exactly like `exit_backdated` (0193): both now share
--      `notify_exit_group`, the body of 0193 with the type as a parameter.
--    * Does not count: a validation of the merchant's own page (no
--      `created_by`), one applied by somebody else, and an exit closed by an
--      admin of the lot.
-- 2. `stored_write_result` tells a caller what one of their own keys stored, so
--    the app can explain a refused retry. It only reads: sending the first
--    request again could register a car that has just left.
--
-- Body of check_out: 0193 plus one call. Same signature and grants.

-- Title, text and data of a notice about p_exits:
-- [{"session_id", "plate", "amount", "merchants"}]; `amount` is what the
-- operator's own validations took off.
create or replace function public.free_validated_exits_notice(
    p_exits jsonb,
    p_group jsonb,
    p_currency text
)
returns table (title text, body text, data jsonb)
language sql
immutable
set search_path = public
as $$
    with exits as (
        select e ->> 'plate' as plate,
               (e ->> 'amount')::bigint as amount,
               e ->> 'merchants' as merchants,
               position
          from jsonb_array_elements(p_exits) with ordinality as x(e, position)
    ), totals as (
        select count(*) as exit_count,
               sum(amount)::bigint as total,
               min(plate) as first_plate,
               string_agg(plate || ' (' || merchants || ', '
                              || public.format_money(amount, p_currency) || ')',
                          ', ' order by position) as listed
          from exits
    )
    select case when exit_count = 1 then 'Salida sin cobro por convenio'
                else 'Salidas sin cobro por convenio: ' || exit_count end,
           (p_group ->> 'operator') || case when exit_count = 1
               then ' registró sin cobro la salida de ' || listed
                   || ' con un convenio que aplicó en caja.'
               else ' registró ' || exit_count || ' salidas sin cobro con convenios que aplicó en caja: '
                   || listed || '. Total descontado: '
                   || public.format_money(total, p_currency) || '.' end,
           p_group || jsonb_build_object(
               'count', exit_count,
               'total', total,
               'exits', p_exits
           ) || case when exit_count = 1
                     then jsonb_build_object('plate', first_plate) else '{}'::jsonb end
      from totals;
$$;

create or replace function public.exit_group_notice(
    p_type text,
    p_exits jsonb,
    p_group jsonb,
    p_currency text
)
returns table (title text, body text, data jsonb)
language sql
immutable
set search_path = public
as $$
    select * from public.backdated_exits_notice(p_exits, p_group, p_currency)
     where p_type = 'exit_backdated'
    union all
    select * from public.free_validated_exits_notice(p_exits, p_group, p_currency)
     where p_type = 'exit_free_validation';
$$;

-- Adds p_exit to the notice of its admin, operator and business day (0193).
-- It may raise: every caller turns that into a warning.
create or replace function public.notify_exit_group(
    p_type text,
    p_session public.parking_sessions,
    p_actor integer,
    p_exit jsonb
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
    tz text;
    currency_code text;
    about jsonb;
begin
    select max(ps.business_timezone), max(ps.currency) into tz, currency_code
      from public.parking_settings ps
     where ps.lot_id = p_session.lot_id;
    select jsonb_build_object(
               'operator_id', u.id,
               'operator', coalesce(nullif(btrim(u.display_name), ''), u.username),
               'day', (p_session.closed_recorded_at
                       at time zone coalesce(tz, 'America/Bogota'))::date
           ) into about
      from public.users u
     where u.id = p_actor;

    insert into public.notifications as n
        (user_id, type, title, body, data, dedupe_key, lot_id)
    select admin.id, p_type, notice.title, notice.body, notice.data,
           p_type || ':' || p_session.lot_id || ':' || p_actor || ':'
               || (about ->> 'day') || ':user:' || admin.id,
           p_session.lot_id
      from public.lot_members lm
      join public.users admin on admin.id = lm.user_id and admin.is_active
     cross join public.exit_group_notice(
               p_type, jsonb_build_array(p_exit), about, currency_code) notice
     where lm.lot_id = p_session.lot_id
       and lm.role = 'admin'
     order by admin.id
    on conflict (dedupe_key) do update
       set (title, body, data) = (
               select grown.title, grown.body, grown.data
                 from public.exit_group_notice(
                          p_type, (n.data -> 'exits') || (excluded.data -> 'exits'),
                          about, currency_code) grown
           ),
           read_at = null,
           pushed_at = null,
           push_attempts = 0,
           created_at = now();
end;
$$;

create or replace function public.notify_backdated_exit(
    p_session public.parking_sessions,
    p_plate text,
    p_actor integer
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
    tolerance constant interval := interval '15 minutes';
    lag interval := p_session.closed_recorded_at - p_session.exit_time;
begin
    if lag <= tolerance or public.is_lot_admin(p_session.lot_id) then
        return;
    end if;
    perform public.notify_exit_group('exit_backdated', p_session, p_actor, jsonb_build_object(
        'session_id', p_session.id,
        'plate', p_plate,
        'amount', coalesce(p_session.amount_charged, 0),
        'minutes', floor(extract(epoch from lag) / 60)::integer
    ));
exception when others then
    raise warning 'notify_backdated_exit: %', sqlstate;
end;
$$;

-- Call it once the validations of the session are `applied`.
create or replace function public.notify_free_validated_exit(
    p_session public.parking_sessions,
    p_plate text,
    p_actor integer
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
    own_amount bigint;
    own_merchants text;
begin
    if p_session.amount_charged <> 0 or public.is_lot_admin(p_session.lot_id) then
        return;
    end if;
    select sum(v.amount), string_agg(v.terms ->> 'merchant_name', ' + ' order by v.id)
      into own_amount, own_merchants
      from public.merchant_validations v
     where v.session_id = p_session.id
       and v.status = 'applied'
       and v.amount > 0
       and v.source = 'desk'
       and v.created_by = p_actor;
    if own_amount is null then
        return;
    end if;
    perform public.notify_exit_group('exit_free_validation', p_session, p_actor, jsonb_build_object(
        'session_id', p_session.id,
        'plate', p_plate,
        'amount', own_amount,
        'merchants', own_merchants
    ));
exception when others then
    raise warning 'notify_free_validated_exit: %', sqlstate;
end;
$$;

revoke all on function public.free_validated_exits_notice(jsonb, jsonb, text)
    from public, anon, authenticated;
revoke all on function public.exit_group_notice(text, jsonb, jsonb, text)
    from public, anon, authenticated;
revoke all on function public.notify_exit_group(text, public.parking_sessions, integer, jsonb)
    from public, anon, authenticated;
revoke all on function public.notify_backdated_exit(public.parking_sessions, text, integer)
    from public, anon, authenticated;
revoke all on function public.notify_free_validated_exit(public.parking_sessions, text, integer)
    from public, anon, authenticated;
grant execute on function public.free_validated_exits_notice(jsonb, jsonb, text) to service_role;
grant execute on function public.exit_group_notice(text, jsonb, jsonb, text) to service_role;
grant execute on function public.notify_exit_group(text, public.parking_sessions, integer, jsonb)
    to service_role;
grant execute on function public.notify_backdated_exit(public.parking_sessions, text, integer)
    to service_role;
grant execute on function public.notify_free_validated_exit(public.parking_sessions, text, integer)
    to service_role;

CREATE OR REPLACE FUNCTION public.check_out(p_session_id integer, p_client_exit_time timestamp with time zone DEFAULT NULL::timestamp with time zone, p_idempotency_key text DEFAULT NULL::text, p_payment_method text DEFAULT 'cash'::text, p_discount_amount integer DEFAULT 0, p_discount_reason text DEFAULT NULL::text, p_lost_ticket boolean DEFAULT false, p_lost_ticket_reason text DEFAULT NULL::text, p_lot_id integer DEFAULT NULL::integer, p_card_type text DEFAULT NULL::text, p_cash_received integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    actor_id integer := public.require_app_user();
    lot_value integer := public.resolve_lot(p_lot_id);
    session public.parking_sessions%rowtype;
    vehicle public.vehicles%rowtype;
    exit_at timestamptz;
    quote jsonb;
    gross integer;
    discount integer := greatest(coalesce(p_discount_amount, 0), 0);
    amount integer;
    has_pass boolean;
    lost boolean := coalesce(p_lost_ticket, false);
    lost_reason text;
    tz text;
    response jsonb;
    replay jsonb;
    method text := coalesce(nullif(btrim(p_payment_method), ''), 'cash');
    card_kind text := nullif(lower(btrim(coalesce(p_card_type, ''))), '');
    cash_in integer := nullif(p_cash_received, 0);
    cash_back integer;
    shift integer;
    paid integer;
    paid_at timestamptz;
    grace integer;
    desk_due integer;
    settle jsonb;
    request_hash text;
begin
    if method not in ('cash', 'card', 'transfer', 'monthly_pass', 'exempt') then
        raise exception 'InvalidPaymentMethod';
    end if;
    if method = 'card' then
        if card_kind is null or card_kind not in ('debit', 'credit') then
            raise exception 'InvalidCardTypeError';
        end if;
    else
        card_kind := null;
    end if;
    if coalesce(p_discount_amount, 0) < 0 then
        raise exception 'InvalidDiscountError';
    end if;
    if lost then
        lost_reason := nullif(btrim(coalesce(p_lost_ticket_reason, '')), '');
        if lost_reason is null then
            raise exception 'LostTicketReasonRequired';
        end if;
        if method = 'monthly_pass' then
            raise exception 'LostTicketPassMethodError';
        end if;
    end if;

    -- Hashed before the server settles: `method`, `discount` and `cash_in` may
    -- change below (pass, online payment).
    request_hash := md5(jsonb_build_object(
        'session_id', p_session_id,
        'payment_method', method,
        'card_type', card_kind,
        'cash_received', case when method = 'cash' then cash_in end,
        'discount_amount', discount,
        'discount_reason', case when discount > 0
                                then nullif(btrim(p_discount_reason), '') end,
        'lost_ticket', lost,
        'lost_ticket_reason', lost_reason
    )::text);

    if p_idempotency_key is not null then
        replay := public.claim_idempotent(p_idempotency_key, actor_id, 'rpc/check_out', request_hash);
        if replay is not null then
            return replay;
        end if;
    end if;

    select * into session
      from public.parking_sessions s
     where s.id = p_session_id
     for update;
    if not found then
        raise exception 'SessionNotFoundError';
    end if;
    if session.status = 'closed' then
        raise exception 'SessionAlreadyClosedError';
    end if;
    if session.lot_id <> lot_value then
        raise exception 'LotRequiredError';
    end if;

    select * into vehicle from public.vehicles v where v.id = session.vehicle_id;
    if not found then
        raise exception 'VehicleNotFoundError';
    end if;

    if p_client_exit_time is not null
       and now() - p_client_exit_time > interval '12 hours' then
        raise exception 'StaleExitTimeError';
    end if;
    exit_at := coalesce(p_client_exit_time, now());
    if exit_at <= session.entry_time or exit_at > now() + interval '5 minutes' then
        raise exception 'InvalidExitTimeError';
    end if;

    select coalesce(business_timezone, 'America/Bogota'),
           coalesce(online_payment_grace_minutes, 15)
      into tz, grace
      from public.parking_settings
     where lot_id = session.lot_id;
    tz := coalesce(tz, 'America/Bogota');
    grace := coalesce(grace, 15);

    select exists (
        select 1 from public.monthly_passes mp
         where mp.vehicle_id = vehicle.id
           and mp.lot_id = session.lot_id
           and mp.active
           and mp.start_date <= (exit_at at time zone tz)::date
           and mp.end_date >= (exit_at at time zone tz)::date
    ) into has_pass;
    if lost then
        has_pass := false;
    end if;

    if has_pass then
        method := 'monthly_pass';
        discount := 0;
    end if;

    if discount > 0 then
        if not public.is_lot_admin(lot_value) then
            raise exception 'AdminRequiredError';
        end if;
        if p_discount_reason is null or length(btrim(p_discount_reason)) = 0 then
            raise exception 'DiscountReasonRequiredError';
        end if;
    end if;

    quote := public.fare_quote(session.id, exit_at, discount, lost);
    has_pass := (quote ->> 'has_pass')::boolean;
    gross := (quote ->> 'gross')::integer - (quote ->> 'adjustments_total')::integer;

    paid := session.online_paid_amount;
    paid_at := session.online_paid_at;
    settle := public.online_settlement_amounts(gross, paid, paid_at, exit_at, grace);
    gross := (settle ->> 'charged')::integer;
    desk_due := (settle ->> 'desk_due')::integer;

    -- A discount only lowers what the desk collects, never money already paid
    -- online, so amount_charged = online_paid_amount + desk_due.
    if discount > desk_due then
        raise exception 'InvalidDiscountError';
    end if;
    amount := gross - discount;
    desk_due := desk_due - discount;

    if paid > 0 and desk_due = 0 then
        method := 'online';
        cash_in := null;
        card_kind := null;
        cash_back := null;
    end if;

    -- After the server settled: a valid pass and an online payment have
    -- replaced whatever the caller sent. `has_pass` is the one of the quote,
    -- judged at the exit time.
    if (method = 'exempt' or (method = 'monthly_pass' and not has_pass))
       and not public.is_lot_admin(lot_value) then
        raise exception using
            message = 'AdminRequiredError',
            hint = 'ExitMethodAdminError';
    end if;

    if method = 'cash' then
        if cash_in is not null and cash_in < desk_due then
            raise exception 'InvalidCashReceivedError';
        end if;
        cash_back := case when cash_in is null then null else cash_in - desk_due end;
    else
        cash_in := null;
        cash_back := null;
    end if;

    select s.id into shift
      from public.shifts s
     where s.operator_id = actor_id
       and s.lot_id = session.lot_id
       and s.closed_at is null
     order by s.opened_at desc
     limit 1
     for share;

    update public.parking_sessions
       set status = 'closed',
           exit_time = exit_at,
           closed_recorded_at = now(),
           amount_charged = amount,
           gross_amount = (quote ->> 'gross')::integer,
           fare_adjustments = quote -> 'adjustments',
           payment_method = method,
           card_type = card_kind,
           cash_received = cash_in,
           cash_change = cash_back,
           discount_amount = discount,
           discount_reason = case when discount > 0 then btrim(p_discount_reason) end,
           discount_by = case when discount > 0 then actor_id end,
           discount_at = case when discount > 0 then now() end,
           lost_ticket = lost,
           lost_ticket_reason = lost_reason,
           shift_id = shift,
           ticket_number = 'TCK-' ||
               (select code from public.parking_lots where id = session.lot_id) ||
               '-' || lpad(session.id::text, 6, '0')
     where id = session.id
     returning * into session;

    -- Register what the quote actually applied and forfeit the rest.
    update public.merchant_validations v
       set status = 'applied',
           amount = (line ->> 'amount')::integer,
           applied_at = now()
      from jsonb_array_elements(quote -> 'adjustments') line
     where v.session_id = session.id
       and v.status = 'pending'
       and (line ->> 'type') = 'merchant'
       and v.id = (line ->> 'ref_id')::bigint;
    update public.merchant_validations
       set status = 'forfeited',
           amount = 0,
           applied_at = now()
     where session_id = session.id
       and status = 'pending';

    if paid > 0 and has_pass then
        insert into public.notifications (user_id, type, title, body, data, dedupe_key, lot_id)
        select u.id,
               'online_payment_review',
               'Pago en línea por revisar',
               'La sesión de ' || vehicle.plate || ' tenía mensualidad y un pago en línea.',
               jsonb_build_object(
                   'session_id', session.id,
                   'plate', vehicle.plate,
                   'amount', paid
               ),
               'online_pass:' || session.id || ':user:' || u.id,
               session.lot_id
          from public.lot_members lm
          join public.users u on u.id = lm.user_id
         where lm.lot_id = session.lot_id
           and lm.role = 'admin'
           and u.is_active
        on conflict (dedupe_key) do nothing;
    end if;

    perform public.notify_backdated_exit(session, vehicle.plate, actor_id);
    perform public.notify_free_validated_exit(session, vehicle.plate, actor_id);

    response := jsonb_build_object(
        'id', session.id,
        'plate', vehicle.plate,
        'entry_time', session.entry_time,
        'exit_time', session.exit_time,
        'amount_charged', session.amount_charged,
        'gross_amount', session.gross_amount,
        'fare_adjustments', session.fare_adjustments,
        'pricing', quote -> 'pricing',
        'ticket_number', session.ticket_number,
        'payment_method', session.payment_method,
        'card_type', session.card_type,
        'cash_received', session.cash_received,
        'cash_change', session.cash_change,
        'lot_id', session.lot_id,
        'discount_amount', session.discount_amount,
        'discount_reason', session.discount_reason,
        'lost_ticket', session.lost_ticket,
        'lost_ticket_reason', session.lost_ticket_reason,
        'online_paid_amount', session.online_paid_amount
    );

    if p_idempotency_key is not null then
        perform public.remember_idempotent(p_idempotency_key, actor_id, 'rpc/check_out', 200, response, request_hash);
    end if;

    return response;
end;
$function$;

revoke all on function public.check_out(
    integer, timestamptz, text, text, integer, text, boolean, text, integer, text, integer
) from public, anon;
grant execute on function public.check_out(
    integer, timestamptz, text, text, integer, text, boolean, text, integer, text, integer
) to authenticated, service_role;

-- What the caller's own key stored, or null when it stored nothing they may
-- still see here: another user's key, another lot, a stay that is closed by now
-- (the car inside came back in another visit) or another kind of write.
create or replace function public.stored_write_result(p_key text)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    actor integer := public.require_app_user();
    lot integer := public.current_lot_id();
    stored public.idempotency_keys%rowtype;
    result jsonb;
begin
    select * into stored
      from public.idempotency_keys ik
     where ik.key = p_key and ik.user_id = actor;
    if not found then
        return null;
    end if;
    result := stored.response_body::jsonb;
    if stored.endpoint = 'rpc/check_in' and exists (
        select 1 from public.parking_sessions s
         where s.id = (result ->> 'id')::integer
           and s.lot_id = lot
           and s.status = 'open'
    ) then
        return result;
    end if;
    if stored.endpoint = 'rpc/register_pass_payment'
       and public.is_lot_admin(lot)
       and exists (
        select 1 from public.monthly_pass_payments p
         where p.id = (result ->> 'id')::bigint
           and p.lot_id = lot
           and p.status = 'paid'
    ) then
        return result;
    end if;
    return null;
end;
$$;

revoke all on function public.stored_write_result(text) from public, anon;
grant execute on function public.stored_write_result(text) to authenticated, service_role;
