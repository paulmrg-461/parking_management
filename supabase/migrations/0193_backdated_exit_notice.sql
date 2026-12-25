-- The admins of the lot hear about an operator's exit dated more than 15
-- minutes before the server recorded it. The exit is not blocked and its price
-- does not change. An offline exit that syncs late looks the same from here, so
-- the text accuses nobody.
--
-- * One notice per admin, operator and business day of the recording. A new
--   exit joins it (`data.exits`) and makes it unread, first and pushed again.
-- * Lock: the notice row, taken by `on conflict do update`; two exits at once
--   add up. Admins go in id order, so they cannot deadlock.
-- * A replayed key returns before this point and never counts twice.
-- * It never raises: a failed notice is a warning and the exit goes on.
-- * Only exits from now on. Body of check_out: 0192. Same signature and grants.

-- Title, text and data of a notice about p_exits:
-- [{"session_id", "plate", "amount", "minutes"}].
create or replace function public.backdated_exits_notice(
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
               (e ->> 'minutes')::integer as minutes,
               position
          from jsonb_array_elements(p_exits) with ordinality as x(e, position)
    ), totals as (
        select count(*) as exit_count,
               sum(amount)::bigint as total,
               max(minutes) as max_minutes,
               min(plate) as first_plate,
               string_agg(plate || ' (' || public.format_money(amount, p_currency) || ')',
                          ', ' order by position) as listed
          from exits
    ), texts as (
        select totals.*,
               case when max_minutes >= 60 then max_minutes / 60 || ' h ' else '' end
                   || max_minutes % 60 || ' min' as lag
          from totals
    )
    select case when exit_count = 1 then 'Salida con hora anterior'
                else 'Salidas con hora anterior: ' || exit_count end,
           (p_group ->> 'operator') || case when exit_count = 1
               then ' registró la salida de ' || listed || ' con una hora ' || lag
                   || ' anterior al registro. Puede ser una salida sin conexión.'
               else ' registró ' || exit_count || ' salidas con hora anterior al registro: '
                   || listed || '. Total: ' || public.format_money(total, p_currency)
                   || '. Mayor diferencia: ' || lag
                   || '. Pueden ser salidas sin conexión.' end,
           p_group || jsonb_build_object(
               'count', exit_count,
               'total', total,
               'max_minutes', max_minutes,
               'exits', p_exits
           ) || case when exit_count = 1
                     then jsonb_build_object('plate', first_plate) else '{}'::jsonb end
      from texts;
$$;

revoke all on function public.backdated_exits_notice(jsonb, jsonb, text)
    from public, anon, authenticated;
grant execute on function public.backdated_exits_notice(jsonb, jsonb, text) to service_role;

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
    tz text;
    currency_code text;
    about jsonb;
begin
    if lag <= tolerance or public.is_lot_admin(p_session.lot_id) then
        return;
    end if;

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
    select admin.id, 'exit_backdated', notice.title, notice.body, notice.data,
           'exit_backdated:' || p_session.lot_id || ':' || p_actor || ':'
               || (about ->> 'day') || ':user:' || admin.id,
           p_session.lot_id
      from public.lot_members lm
      join public.users admin on admin.id = lm.user_id and admin.is_active
     cross join public.backdated_exits_notice(
               jsonb_build_array(jsonb_build_object(
                   'session_id', p_session.id,
                   'plate', p_plate,
                   'amount', coalesce(p_session.amount_charged, 0),
                   'minutes', floor(extract(epoch from lag) / 60)::integer
               )), about, currency_code) notice
     where lm.lot_id = p_session.lot_id
       and lm.role = 'admin'
     order by admin.id
    on conflict (dedupe_key) do update
       set (title, body, data) = (
               select grown.title, grown.body, grown.data
                 from public.backdated_exits_notice(
                          (n.data -> 'exits') || (excluded.data -> 'exits'),
                          about, currency_code) grown
           ),
           read_at = null,
           pushed_at = null,
           push_attempts = 0,
           created_at = now();
exception when others then
    raise warning 'notify_backdated_exit: %', sqlstate;
end;
$$;

revoke all on function public.notify_backdated_exit(public.parking_sessions, text, integer)
    from public, anon, authenticated;
grant execute on function public.notify_backdated_exit(public.parking_sessions, text, integer)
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
