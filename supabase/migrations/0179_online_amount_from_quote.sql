-- One amount for the desk, the public page and the online payment.
--
-- * `pricing_apply_detail` multiplied amounts by basis points in int4: a base
--   of 180000 at 12000 bps raised "integer out of range" and the car could not
--   be checked out. `fare_breakdown` sums in bigint for the same reason.
-- * `session_settlement` priced the online payment from the plain fare, so the
--   customer paid for what the price rule, the merchant or the reward had
--   already changed at the desk. It now takes `amount_due` of `fare_quote`.
-- * `fare_quote` caps each merchant line at what the customer has not paid
--   online yet, like `fare_reward_step`: a merchant is never billed for money
--   that was already collected.
--
-- An intent keeps the amount it was created with: `apply_payment_event`
-- compares the gateway with the intent, never with a new quote, so intents
-- created before this migration settle as before.
-- Signatures, output keys and grants are unchanged.

CREATE OR REPLACE FUNCTION public.pricing_apply_detail(p_lock jsonb, p_base integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
    -- int8: a base of 180000 at 12000 bps does not fit in int4.
    base bigint := p_base;
    raw bigint;
    lo bigint;
    hi bigint;
    value bigint;
    step bigint;
    amount bigint;
    clamped text;
begin
    if p_lock is null or p_base <= 0 then
        return jsonb_build_object('amount', greatest(coalesce(p_base, 0), 0), 'clamped', null);
    end if;

    raw := (base * (p_lock ->> 'multiplier_bps')::integer + 5000) / 10000
        + coalesce((p_lock ->> 'surcharge_amount')::integer, 0);
    lo := (base * (p_lock ->> 'floor_bps')::integer + 5000) / 10000;
    hi := (base * (p_lock ->> 'ceiling_bps')::integer + 5000) / 10000;

    if raw < lo then
        clamped := 'floor';
    elsif raw > hi then
        clamped := 'ceiling';
    end if;
    value := least(greatest(raw, lo), hi);

    step := greatest(coalesce((p_lock ->> 'round_to')::integer, 1), 1);
    amount := ((value + step / 2) / step) * step;

    return jsonb_build_object('amount', amount, 'clamped', clamped);
end;
$function$;

CREATE OR REPLACE FUNCTION public.fare_breakdown(p_category_id integer, p_entry_time timestamp with time zone, p_exit_time timestamp with time zone, p_has_pass boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
    tz text;
    lot integer;
    entry_local timestamp;
    exit_local timestamp;
    day_cursor date;
    last_day date;
    day_start timestamp;
    day_end timestamp;
    seg_start timestamp;
    seg_end timestamp;
    hourly_amount integer;
    daily_amount integer;
    nightly_amount integer;
    night_start time;
    night_end time;
    win_start timestamp;
    win_end timestamp;
    night_secs numeric;
    day_secs numeric;
    bucket_secs numeric[] := '{}';
    allocated integer[];
    billable_hours integer;
    idx integer;
    day_charge bigint;
    day_hours integer := 0;
    night_hours integer := 0;
    days_charged integer := 0;
    cap_applied boolean := false;
    total bigint := 0;
begin
    if p_exit_time <= p_entry_time then
        raise exception 'InvalidBillingPeriodError';
    end if;

    if p_has_pass then
        return jsonb_build_object(
            'amount', 0,
            'hourly_rate', null,
            'nightly_rate', null,
            'daily_rate', null,
            'day_hours', 0,
            'night_hours', 0,
            'days', 0,
            'daily_cap_applied', false,
            'elapsed_seconds', extract(epoch from p_exit_time - p_entry_time)::integer
        );
    end if;

    select c.lot_id, coalesce(ps.business_timezone, 'America/Bogota')
      into lot, tz
      from public.categories c
      left join public.parking_settings ps on ps.lot_id = c.lot_id
     where c.id = p_category_id;
    tz := coalesce(tz, 'America/Bogota');

    entry_local := p_entry_time at time zone tz;
    exit_local := p_exit_time at time zone tz;

    select t.amount into hourly_amount
      from public.tariffs t
     where t.category_id = p_category_id and t.lot_id = lot
       and t.type = 'hourly' and t.active
     order by t.id limit 1;
    if hourly_amount is null then
        raise exception 'MissingHourlyTariffError';
    end if;

    select t.amount into daily_amount
      from public.tariffs t
     where t.category_id = p_category_id and t.lot_id = lot
       and t.type = 'daily' and t.active
     order by t.id limit 1;

    select t.amount, t.start_time::time, t.end_time::time
      into nightly_amount, night_start, night_end
      from public.tariffs t
     where t.category_id = p_category_id and t.lot_id = lot
       and t.type = 'nightly' and t.active
     order by t.id limit 1;

    -- Seconds per (calendar day, day|night) bucket; two buckets per day.
    day_cursor := entry_local::date;
    last_day := (exit_local - interval '1 microsecond')::date;

    while day_cursor <= last_day loop
        day_start := day_cursor::timestamp;
        day_end := day_start + interval '1 day';
        seg_start := greatest(entry_local, day_start);
        seg_end := least(exit_local, day_end);

        if seg_end > seg_start then
            night_secs := 0;
            if nightly_amount is not null and night_start is not null and night_end is not null then
                win_start := day_start + night_start;
                win_end := day_start + night_end;
                if night_start < night_end then
                    night_secs := night_secs + greatest(
                        0,
                        extract(epoch from least(seg_end, win_end) - greatest(seg_start, win_start))
                    );
                else
                    night_secs := night_secs + greatest(
                        0,
                        extract(epoch from least(seg_end, win_end) - greatest(seg_start, day_start))
                    );
                    night_secs := night_secs + greatest(
                        0,
                        extract(epoch from least(seg_end, day_end) - greatest(seg_start, win_start))
                    );
                end if;
            end if;

            day_secs := extract(epoch from seg_end - seg_start) - night_secs;
            bucket_secs := bucket_secs || array[day_secs, night_secs];
            days_charged := days_charged + 1;
        end if;

        day_cursor := day_cursor + 1;
    end loop;

    -- Hours are rounded up once for the whole stay, never per segment.
    billable_hours := ceil(extract(epoch from p_exit_time - p_entry_time) / 3600.0)::integer;
    allocated := public.allocate_billable_hours(bucket_secs, billable_hours);

    for idx in 1 .. days_charged loop
        day_hours := day_hours + allocated[2 * idx - 1];
        night_hours := night_hours + allocated[2 * idx];
        day_charge :=
            allocated[2 * idx - 1]::bigint * greatest(hourly_amount, 0)
            + allocated[2 * idx]::bigint * greatest(coalesce(nightly_amount, 0), 0);
        if daily_amount is not null and day_charge > greatest(daily_amount, 0) then
            day_charge := greatest(daily_amount, 0);
            cap_applied := true;
        end if;
        total := total + day_charge;
    end loop;

    return jsonb_build_object(
        'amount', greatest(total, 0),
        'hourly_rate', hourly_amount,
        'nightly_rate', nightly_amount,
        'daily_rate', daily_amount,
        'day_hours', day_hours,
        'night_hours', night_hours,
        'days', days_charged,
        'daily_cap_applied', cap_applied,
        'elapsed_seconds', extract(epoch from p_exit_time - p_entry_time)::integer
    );
end;
$function$;

CREATE OR REPLACE FUNCTION public.fare_quote(p_session_id integer, p_exit_time timestamp with time zone, p_discount_amount integer DEFAULT 0, p_lost_ticket boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    session public.parking_sessions%rowtype;
    vehicle public.vehicles%rowtype;
    settings public.parking_settings%rowtype;
    exit_at timestamptz := p_exit_time;
    tz text;
    has_pass boolean;
    lost boolean := coalesce(p_lost_ticket, false);
    effective_pass boolean;
    base integer := 0;
    gross integer := 0;
    pricing jsonb;
    step jsonb;
    running integer;
    line record;
    raw integer;
    benefit integer;
    shortened timestamptz;
    shortened_base integer;
    adjustments jsonb := '[]'::jsonb;
    adjustments_total integer := 0;
    merchant_total integer := 0;
    reward_step jsonb;
    reward_amount integer;
    reward jsonb;
    discount integer;
    due integer;
begin
    select * into session from public.parking_sessions s where s.id = p_session_id;
    if not found then
        raise exception 'SessionNotFoundError';
    end if;
    select * into vehicle from public.vehicles v where v.id = session.vehicle_id;
    if not found then
        raise exception 'VehicleNotFoundError';
    end if;
    select * into settings from public.parking_settings ps where ps.lot_id = session.lot_id;
    tz := coalesce(settings.business_timezone, 'America/Bogota');

    select exists (
        select 1 from public.monthly_passes mp
         where mp.vehicle_id = vehicle.id
           and mp.lot_id = session.lot_id
           and mp.active
           and mp.start_date <= (exit_at at time zone tz)::date
           and mp.end_date >= (exit_at at time zone tz)::date
    ) into has_pass;
    effective_pass := has_pass and not lost;

    if effective_pass then
        base := 0;
        gross := 0;
        pricing := null;
    elsif lost then
        base := public.lost_ticket_amount(session.id, exit_at);
        gross := base;
        pricing := null;
    else
        base := (public.fare_breakdown(
            session.category_id, session.entry_time, exit_at, false
        ) ->> 'amount')::integer;
        step := public.fare_pricing_step(session.id, base);
        gross := coalesce((step ->> 'amount')::integer, base);
        pricing := step -> 'pricing';
    end if;

    running := gross;

    if not effective_pass and not lost then
        for line in
            select v.id, v.terms
              from public.merchant_validations v
             where v.session_id = session.id
               and v.status = 'pending'
             order by v.created_at, v.id
        loop
            raw := 0;
            if line.terms ->> 'benefit_kind' = 'free_minutes' then
                shortened := exit_at -
                    ((line.terms ->> 'benefit_value')::integer * interval '1 minute');
                if shortened <= session.entry_time then
                    raw := running;
                else
                    shortened_base := (public.fare_breakdown(
                        session.category_id, session.entry_time, shortened, false
                    ) ->> 'amount')::integer;
                    raw := gross - coalesce(
                        (public.fare_pricing_step(session.id, shortened_base) ->> 'amount')::integer,
                        shortened_base
                    );
                end if;
            elsif line.terms ->> 'benefit_kind' = 'percentage' then
                raw := ((running::bigint * (line.terms ->> 'benefit_value')::integer + 50) / 100)::integer;
            else
                raw := (line.terms ->> 'benefit_value')::integer;
            end if;

            benefit := least(greatest(raw, 0), running);
            if (line.terms ->> 'max_amount') is not null then
                benefit := least(benefit, (line.terms ->> 'max_amount')::integer);
            end if;
            -- Never subsidises money already paid online (as the reward step).
            benefit := least(
                benefit, greatest(running - coalesce(session.online_paid_amount, 0), 0)
            );
            benefit := greatest(benefit, 0);

            if benefit > 0 then
                adjustments := adjustments || jsonb_build_object(
                    'type', 'merchant',
                    'ref_id', line.id,
                    'label', line.terms ->> 'merchant_name',
                    'kind', line.terms ->> 'benefit_kind',
                    'amount', benefit
                );
                adjustments_total := adjustments_total + benefit;
                merchant_total := merchant_total + benefit;
                running := running - benefit;
            end if;
        end loop;

        reward_step := public.fare_reward_step(session.id, running, merchant_total);
        reward_amount := least(
            greatest(coalesce((reward_step ->> 'amount')::integer, 0), 0),
            running
        );
        if reward_amount > 0 and (reward_step -> 'line') is not null then
            adjustments := adjustments || (reward_step -> 'line');
            adjustments_total := adjustments_total + reward_amount;
            running := running - reward_amount;
        end if;
        reward := reward_step -> 'info';
    end if;

    discount := greatest(coalesce(p_discount_amount, 0), 0);
    if discount > running then
        raise exception 'InvalidDiscountError';
    end if;
    due := running - discount;

    return jsonb_build_object(
        'session_id', session.id,
        'exit_time', exit_at,
        'has_pass', effective_pass,
        'lost_ticket', lost,
        'base_amount', base,
        'pricing', pricing,
        'gross', gross,
        'adjustments', adjustments,
        'adjustments_total', adjustments_total,
        'discount_amount', discount,
        'amount_due', due,
        'reward', reward
    );
end;
$function$;

CREATE OR REPLACE FUNCTION public.session_settlement(p_session_id integer, p_at timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    session public.parking_sessions%rowtype;
    vehicle public.vehicles%rowtype;
    settings public.parking_settings%rowtype;
    at_value timestamptz := coalesce(p_at, now());
    quote jsonb;
    gross integer;
    settle jsonb;
begin
    select * into session from public.parking_sessions s where s.id = p_session_id;
    if not found then
        raise exception 'SessionNotFoundError';
    end if;
    select * into vehicle from public.vehicles v where v.id = session.vehicle_id;
    if not found then
        raise exception 'VehicleNotFoundError';
    end if;
    select * into settings from public.parking_settings ps where ps.lot_id = session.lot_id;

    quote := public.fare_quote(session.id, at_value, 0, false);
    -- What the stay costs after price rule, merchants and reward.
    gross := (quote ->> 'amount_due')::integer;

    settle := public.online_settlement_amounts(
        gross,
        session.online_paid_amount,
        session.online_paid_at,
        at_value,
        coalesce(settings.online_payment_grace_minutes, 15)
    );

    return jsonb_build_object(
        'session_id', session.id,
        'lot_id', session.lot_id,
        'status', session.status,
        'plate', vehicle.plate,
        'currency', coalesce(settings.currency, 'COP'),
        'gross', gross,
        'has_pass', (quote ->> 'has_pass')::boolean,
        'paid', session.online_paid_amount,
        'due', (settle ->> 'desk_due')::integer,
        'grace_active', (settle ->> 'grace_active')::boolean,
        'grace_until', settle -> 'grace_until',
        'enabled', coalesce(settings.online_payments_enabled, false),
        'min_amount', coalesce(settings.online_payment_min_amount, 0),
        'grace_minutes', coalesce(settings.online_payment_grace_minutes, 15)
    );
end;
$function$;
