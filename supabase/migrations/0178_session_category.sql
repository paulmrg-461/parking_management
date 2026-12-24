-- The category belongs to the stay.
--
-- `vehicles` is a global plate registry, so `vehicles.category_id` is whatever
-- the last lot wrote: a check-in or an edit at lot 2 changed the tariff of the
-- car parked at lot 1, its capacity count and its past reports. Each session
-- now stores the category it entered with, and everything that prices, counts
-- or reports a session reads that column. `vehicles.category_id` stays: it is
-- the default for the next check-in and what the vehicle screens show.
--
-- Backfill, per session:
--   1. the vehicle's category belongs to the session's lot: that category;
--   2. it belongs to another lot: the category of the session's lot with the
--      same name (the rule check_in applies to a plate known elsewhere);
--   3. the lot has no category with that name, or the stay is open and that
--      category has no active hourly tariff while the vehicle's has one: the
--      vehicle's category as it is today, so the price does not change and the
--      car can leave. Both counts are printed.
-- An open stay without an hourly tariff either way could not be charged before
-- and still raises MissingHourlyTariffError: an admin of the lot adds the
-- tariff to the category, or saves the vehicle with a category of the lot that
-- has one (update_vehicle_details moves the open stay).
--
-- Lock: ACCESS EXCLUSIVE on parking_sessions from the ALTER to the commit
-- (every row is rewritten once). No trigger fires on this column.

create or replace function public.category_in_lot(p_category_id integer, p_lot_id integer)
returns integer
language sql
stable
security definer
set search_path = public
as $$
    select coalesce(
        (select c.id from public.categories c
          where c.id = p_category_id and c.lot_id = p_lot_id),
        (select own.id
           from public.categories other
           join public.categories own on own.name = other.name and own.lot_id = p_lot_id
          where other.id = p_category_id),
        p_category_id
    );
$$;

alter table public.parking_sessions
    add column if not exists category_id integer references public.categories(id);

do $$
declare
    foreign_rows integer;
    unpriced_rows integer;
begin
    with mapping as materialized (
        select pair.category_id, pair.lot_id, pair.resolved,
               pair.resolved <> pair.category_id
                   and exists (
                       select 1 from public.tariffs t
                        where t.category_id = pair.category_id
                          and t.type = 'hourly' and t.active
                   )
                   and not exists (
                       select 1 from public.tariffs t
                        where t.category_id = pair.resolved
                          and t.type = 'hourly' and t.active
                   ) as loses_price
          from (
            select distinct v.category_id, s.lot_id,
                   public.category_in_lot(v.category_id, s.lot_id) as resolved
              from (select distinct vehicle_id, lot_id from public.parking_sessions) s
              join public.vehicles v on v.id = s.vehicle_id
          ) pair
    ), filled as (
        update public.parking_sessions s
           set category_id = case when s.status = 'open' and m.loses_price
                                  then m.category_id else m.resolved end
          from public.vehicles v, mapping m
         where v.id = s.vehicle_id
           and m.category_id = v.category_id
           and m.lot_id = s.lot_id
           and s.category_id is null
        returning s.status = 'open' and m.loses_price as kept_price
    )
    select count(*) filter (where kept_price) into unpriced_rows from filled;

    select count(*) into foreign_rows
      from public.parking_sessions s
      join public.categories c on c.id = s.category_id
     where c.lot_id <> s.lot_id;
    raise notice 'sessions left with a category of another lot: % (% open ones because the category of their lot has no active hourly tariff)',
        foreign_rows, unpriced_rows;
end $$;

-- An insert that names no category gets the vehicle's, as its lot calls it.
-- The name sorts before the triggers that read the column (capacity, price).
create or replace function public.set_session_category()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    if new.category_id is null then
        select public.category_in_lot(v.category_id, new.lot_id) into new.category_id
          from public.vehicles v
         where v.id = new.vehicle_id;
    end if;
    return new;
end;
$$;

drop trigger if exists trg_a_session_category on public.parking_sessions;
create trigger trg_a_session_category
    before insert on public.parking_sessions
    for each row execute function public.set_session_category();

alter table public.parking_sessions alter column category_id set not null;

-- ---------------------------------------------------------------------------
-- Entry: price lock and capacity guard (triggers on the insert).
-- The guard also counts holds in their grace window: the plate that holds the
-- place is not rejected by its own hold, check_in marks it `used` first.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.lock_session_price()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    settings public.parking_settings%rowtype;
    vehicle_category integer;
    offline boolean;
    current_lock jsonb;
    held_lock jsonb;
    reference integer;
    held_price integer;
    current_price integer;
begin
    if new.pricing_lock is not null then
        return new;
    end if;

    begin
        select * into settings
          from public.parking_settings ps
         where ps.lot_id = new.lot_id;
        if not found or not coalesce(settings.pricing_enabled, false) then
            return new;
        end if;

        vehicle_category := new.category_id;
        if vehicle_category is null then
            return new;
        end if;

        offline := new.entry_time < now() - interval '5 minutes';
        current_lock := public.pricing_lock_for(
            new.lot_id, vehicle_category, new.entry_time, not offline
        );
        if current_lock is not null and offline then
            current_lock := jsonb_set(current_lock, '{source}', '"offline"');
        end if;

        select r.pricing_lock into held_lock
          from public.category_reservations r
          join public.vehicles v on v.plate = r.plate
         where v.id = new.vehicle_id
           and r.lot_id = new.lot_id
           and r.status = 'used'
           and r.pricing_lock is not null
           and r.reserved_from <= new.entry_time
           and r.reserved_until + public.reservation_grace(new.lot_id) > new.entry_time
         order by r.id desc
         limit 1;
        if held_lock is not null then
            held_lock := jsonb_set(held_lock, '{source}', '"reservation"');
        end if;

        select t.amount into reference
          from public.tariffs t
         where t.category_id = vehicle_category
           and t.lot_id = new.lot_id
           and t.type = 'hourly'
           and t.active
         order by t.id
         limit 1;
        reference := coalesce(reference, 0);

        held_price := public.pricing_apply(held_lock, reference);
        current_price := public.pricing_apply(current_lock, reference);

        if held_lock is null then
            new.pricing_lock := current_lock;
        elsif current_lock is null then
            new.pricing_lock := case when held_price <= reference then held_lock end;
        else
            new.pricing_lock := case
                when held_price <= current_price then held_lock
                else current_lock
            end;
        end if;

        -- A winner whose effect is the plain tariff is no lock at all.
        if new.pricing_lock is not null
           and public.pricing_apply(new.pricing_lock, reference) = reference then
            new.pricing_lock := null;
        end if;
    exception when others then
        -- A pricing failure must never stop a vehicle from entering.
        new.pricing_lock := null;
    end;

    return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.enforce_category_capacity()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    category integer;
    capacity integer;
    open_count integer;
    category_name text;
    reserved_count integer := 0;
    car_capacity integer := 0;
    moto_capacity integer := 0;
    key_capacity integer := 0;
    car_out integer := 0;
    moto_out integer := 0;
    spots_total integer := 0;
    spots_active integer := 0;
    spot_group text;
    group_configured boolean := false;
    group_capacity integer := 0;
    is_car boolean;
    is_moto boolean;
begin
    category := new.category_id;
    if category is null then
        return new;
    end if;
    perform pg_advisory_xact_lock(hashtext('category:' || category));

    select c.capacity, lower(c.name) into capacity, category_name
      from public.categories c where c.id = category;

    if coalesce(capacity, 0) > 0 then
        select count(*) into open_count
          from public.parking_sessions s
         where s.category_id = category
           and s.lot_id = new.lot_id
           and s.status = 'open';
        select count(*) into reserved_count
          from public.category_reservations r
         where r.category_id = category
           and r.lot_id = new.lot_id
           and r.status = 'active'
           and r.reserved_until + public.reservation_grace(new.lot_id) > now();
        if open_count + reserved_count >= capacity then
            raise exception 'CategoryFullError';
        end if;
    end if;

    is_car := category_name in ('car', 'carro', 'auto', 'camioneta', 'suv');
    is_moto := category_name in ('moto', 'motos', 'motorcycle');
    spot_group := public.category_group(category_name);

    select count(*), count(*) filter (where status = 'active')
      into spots_total, spots_active
      from public.parking_spots sp
     where sp.lot_id = new.lot_id
       and sp.group_name = spot_group;

    select coalesce(ps.car_capacity, 0), coalesce(ps.moto_capacity, 0),
           coalesce(ps.key_capacity, 0),
           coalesce(ps.car_out_of_service, 0),
           coalesce(ps.moto_out_of_service, 0)
      into car_capacity, moto_capacity, key_capacity, car_out, moto_out
      from public.parking_settings ps
     where ps.lot_id = new.lot_id;

    if spots_total > 0 then
        group_configured := true;
        group_capacity := spots_active;
    else
        group_configured := case
            when is_car then car_capacity > 0
            when is_moto then moto_capacity > 0
            else false
        end;
        group_capacity := case
            when is_car then public.usable_capacity(car_capacity, car_out)
            when is_moto then public.usable_capacity(moto_capacity, moto_out)
            else 0
        end;
    end if;

    if group_configured then
        perform pg_advisory_xact_lock(
            hashtext('group:' || new.lot_id || ':' || spot_group)
        );
        select count(*) into open_count
          from public.parking_sessions s
          join public.categories c on c.id = s.category_id
         where s.status = 'open'
           and s.lot_id = new.lot_id
           and public.category_group(c.name) = spot_group;
        select count(*) into reserved_count
          from public.category_reservations r
          join public.categories c on c.id = r.category_id
         where r.lot_id = new.lot_id
           and r.status = 'active'
           and r.reserved_until + public.reservation_grace(new.lot_id) > now()
           and public.category_group(c.name) = spot_group;
        if open_count + reserved_count >= group_capacity then
            raise exception 'ParkingFullError';
        end if;
    end if;

    if new.left_keys and key_capacity > 0 then
        perform pg_advisory_xact_lock(hashtext('keys:' || new.lot_id));
        select count(*) into open_count
          from public.parking_sessions s
         where s.status = 'open'
           and s.lot_id = new.lot_id
           and s.left_keys;
        if open_count >= key_capacity then
            raise exception 'KeysFullError';
        end if;
    end if;

    return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.pricing_group_occupancy(p_lot integer, p_group text)
 RETURNS integer
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    capacity integer := public.pricing_group_capacity(p_lot, p_group);
    open_count integer;
    held_count integer;
begin
    if capacity <= 0 then
        return null;
    end if;

    select count(*) into open_count
      from public.parking_sessions s
      join public.categories c on c.id = s.category_id
     where s.lot_id = p_lot
       and s.status = 'open'
       and public.category_group(c.name) = p_group;

    select count(*) into held_count
      from public.category_reservations r
      join public.categories c on c.id = r.category_id
     where r.lot_id = p_lot
       and r.status = 'active'
       and r.reserved_until + public.reservation_grace(p_lot) > now()
       and public.category_group(c.name) = p_group;

    return least(floor(100 * (open_count + held_count)::numeric / capacity)::integer, 999);
end;
$function$;

CREATE OR REPLACE FUNCTION public.reservation_capacity_check(p_lot integer, p_category_id integer, p_plate text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    normalized text := upper(regexp_replace(coalesce(p_plate, ''), '\s', '', 'g'));
    capacity integer;
    open_count integer;
    reserved_count integer;
    category_name text;
    car_capacity integer := 0;
    moto_capacity integer := 0;
    car_out integer := 0;
    moto_out integer := 0;
    spots_total integer := 0;
    spots_active integer := 0;
    spot_group text;
    group_configured boolean := false;
    group_capacity integer := 0;
    is_car boolean;
    is_moto boolean;
begin
    if normalized = '' then
        raise exception 'InvalidPlateError';
    end if;
    if p_lot is null or p_category_id is null then
        raise exception 'CategoryNotFoundError';
    end if;

    select lower(c.name) into category_name
      from public.categories c
     where c.id = p_category_id
       and c.lot_id = p_lot;
    if not found then
        raise exception 'CategoryNotFoundError';
    end if;
    spot_group := public.category_group(category_name);

    -- Same keys and order as check_in → enforce_category_capacity:
    -- group first, then category (no ABBA deadlock, no oversell).
    perform pg_advisory_xact_lock(hashtext('group:' || p_lot || ':' || spot_group));
    perform pg_advisory_xact_lock(hashtext('category:' || p_category_id));

    select c.capacity into capacity
      from public.categories c
     where c.id = p_category_id;

    if exists (
        select 1 from public.parking_sessions s
          join public.vehicles v on v.id = s.vehicle_id
         where v.plate = normalized and s.status = 'open'
    ) then
        raise exception 'VehicleAlreadyInsideError';
    end if;

    if coalesce(capacity, 0) > 0 then
        select count(*) into open_count
          from public.parking_sessions s
         where s.category_id = p_category_id
           and s.status = 'open'
           and s.lot_id = p_lot;
        select count(*) into reserved_count
          from public.category_reservations r
         where r.category_id = p_category_id
           and r.lot_id = p_lot
           and r.status = 'active'
           and r.reserved_until + public.reservation_grace(p_lot) > now();
        if open_count + reserved_count >= capacity then
            raise exception 'CategoryFullError';
        end if;
    end if;

    is_car := category_name in ('car', 'carro', 'auto', 'camioneta', 'suv');
    is_moto := category_name in ('moto', 'motos', 'motorcycle');
    select coalesce(ps.car_capacity, 0), coalesce(ps.moto_capacity, 0),
           coalesce(ps.car_out_of_service, 0),
           coalesce(ps.moto_out_of_service, 0)
      into car_capacity, moto_capacity, car_out, moto_out
      from public.parking_settings ps
     where ps.lot_id = p_lot;

    select count(*), count(*) filter (where status = 'active')
      into spots_total, spots_active
      from public.parking_spots sp
     where sp.lot_id = p_lot
       and sp.group_name = spot_group;

    if spots_total > 0 then
        group_configured := true;
        group_capacity := spots_active;
    else
        group_configured := case
            when is_car then car_capacity > 0
            when is_moto then moto_capacity > 0
            else false
        end;
        group_capacity := case
            when is_car then public.usable_capacity(car_capacity, car_out)
            when is_moto then public.usable_capacity(moto_capacity, moto_out)
            else 0
        end;
    end if;

    if group_configured then
        select count(*) into open_count
          from public.parking_sessions s
          join public.categories c on c.id = s.category_id
         where s.status = 'open'
           and s.lot_id = p_lot
           and public.category_group(c.name) = spot_group;
        select count(*) into reserved_count
          from public.category_reservations r
          join public.categories c on c.id = r.category_id
         where r.lot_id = p_lot
           and r.status = 'active'
           and r.reserved_until + public.reservation_grace(p_lot) > now()
           and public.category_group(c.name) = spot_group;
        if open_count + reserved_count >= group_capacity then
            raise exception 'ParkingFullError';
        end if;
    end if;
end;
$function$;

CREATE OR REPLACE FUNCTION public.assign_session_spot(p_session_id integer, p_spot_id integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    lot integer := public.current_lot_id();
    session public.parking_sessions%rowtype;
    category_name text;
    spot_group text;
    spot public.parking_spots%rowtype;
begin
    perform public.require_app_user();

    select * into session
      from public.parking_sessions s
     where s.id = p_session_id;
    if not found then
        raise exception 'SessionNotFoundError';
    end if;
    if session.lot_id <> lot then
        raise exception 'LotRequiredError';
    end if;
    if session.status <> 'open' then
        raise exception 'SessionAlreadyClosedError';
    end if;

    select c.name into category_name
      from public.categories c
     where c.id = session.category_id;
    spot_group := public.category_group(category_name);

    if p_spot_id is null then
        select sp.* into spot
          from public.parking_spots sp
         where sp.lot_id = lot
           and sp.group_name = spot_group
           and sp.status = 'active'
           and not exists (
               select 1 from public.parking_sessions s
                where s.status = 'open'
                  and s.spot_id = sp.id
                  and s.id <> session.id
           )
         order by sp.grid_row, sp.grid_col
         limit 1
         for update;
    else
        select * into spot
          from public.parking_spots sp
         where sp.id = p_spot_id
           and sp.lot_id = lot
         for update;
    end if;

    if not found then
        raise exception 'SpotNotFoundError';
    end if;
    if spot.group_name <> spot_group then
        raise exception 'SpotGroupMismatchError';
    end if;
    if spot.status <> 'active' then
        raise exception 'SpotOutOfServiceError';
    end if;
    if exists (
        select 1 from public.parking_sessions s
         where s.status = 'open'
           and s.spot_id = spot.id
           and s.id <> session.id
    ) then
        raise exception 'SpotTakenError';
    end if;

    update public.parking_sessions
       set spot_id = spot.id
     where id = session.id;

    return jsonb_build_object(
        'session_id', session.id,
        'spot_id', spot.id,
        'spot_code', spot.code
    );
end;
$function$;

CREATE OR REPLACE FUNCTION public.trg_waitlist_session_closed()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    spot_group text;
begin
    if old.status = 'open' and new.status <> 'open' then
        select public.category_group(lower(c.name)) into spot_group
          from public.categories c
         where c.id = new.category_id;
        perform public.waitlist_try_dispatch(new.lot_id, spot_group);
    end if;
    return new;
end;
$function$;

-- ---------------------------------------------------------------------------
-- Price of an open stay (fare_quote and session_settlement are in 0179).
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.lost_ticket_amount(p_session_id integer, p_exit_time timestamp with time zone)
 RETURNS integer
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
    session public.parking_sessions%rowtype;
    fee integer;
    daily integer;
    fare integer := 0;
begin
    select * into session from public.parking_sessions s where s.id = p_session_id;

    select ps.lost_ticket_fee into fee
      from public.parking_settings ps
     where ps.lot_id = session.lot_id;

    select t.amount into daily
      from public.tariffs t
     where t.category_id = session.category_id
       and t.lot_id = session.lot_id
       and t.type = 'daily'
       and t.active
     order by t.id
     limit 1;

    begin
        fare := public.calculate_fare(session.category_id, session.entry_time, p_exit_time, false);
    exception when others then
        if sqlerrm not like '%MissingHourlyTariffError%' then
            raise;
        end if;
        fare := 0;
    end;

    return greatest(coalesce(fare, 0), coalesce(fee, daily, 0));
end;
$function$;

CREATE OR REPLACE FUNCTION public.check_out_preview(p_session_id integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    session public.parking_sessions%rowtype;
    vehicle public.vehicles%rowtype;
    tz text;
    has_pass boolean;
    preview_at timestamptz := now();
    breakdown jsonb;
    grace integer;
    settle jsonb;
    quote jsonb;
    running integer;
    lost_amount integer;
begin
    perform public.require_app_user();

    select * into session
      from public.parking_sessions s
     where s.id = p_session_id;
    if not found then
        raise exception 'SessionNotFoundError';
    end if;
    if session.status = 'closed' then
        raise exception 'SessionAlreadyClosedError';
    end if;
    if session.lot_id <> public.current_lot_id() then
        raise exception 'LotRequiredError';
    end if;

    select * into vehicle from public.vehicles v where v.id = session.vehicle_id;
    if not found then
        raise exception 'VehicleNotFoundError';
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
           and mp.start_date <= (preview_at at time zone tz)::date
           and mp.end_date >= (preview_at at time zone tz)::date
    ) into has_pass;

    breakdown := public.fare_breakdown(
        session.category_id, session.entry_time, preview_at, has_pass
    );

    quote := public.fare_quote(session.id, preview_at, 0, false);
    running := (quote ->> 'gross')::integer - (quote ->> 'adjustments_total')::integer;

    settle := public.online_settlement_amounts(
        running,
        session.online_paid_amount,
        session.online_paid_at,
        preview_at,
        grace
    );

    lost_amount := public.lost_ticket_amount(session.id, preview_at);

    return breakdown || jsonb_build_object(
        'session_id', session.id,
        'amount', (quote ->> 'gross')::integer,
        'has_pass', (quote ->> 'has_pass')::boolean,
        'entry_time', session.entry_time,
        'previewed_at', preview_at,
        'lost_ticket_amount', lost_amount,
        -- What check_out would collect at the desk if the ticket is lost.
        'lost_ticket_due', (public.online_settlement_amounts(
            lost_amount, session.online_paid_amount, session.online_paid_at,
            preview_at, grace
        ) ->> 'desk_due')::integer,
        'online_paid_amount', session.online_paid_amount,
        'online_paid_at', session.online_paid_at,
        'grace_active', (settle ->> 'grace_active')::boolean,
        'grace_until', settle -> 'grace_until',
        'amount_due', (settle ->> 'desk_due')::integer,
        'quote', quote,
        'gross', (quote ->> 'gross')::integer,
        'adjustments', quote -> 'adjustments',
        'adjustments_total', (quote ->> 'adjustments_total')::integer
    );
end;
$function$;

CREATE OR REPLACE FUNCTION public.public_session_summary(p_session_id bigint, p_plate text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    normalized text := upper(regexp_replace(coalesce(p_plate, ''), '\s', '', 'g'));
    row public.parking_sessions%rowtype;
    tz text;
    currency_code text;
    online_enabled boolean;
    online_min integer;
    grace integer;
    has_pass boolean;
    exit_at timestamptz;
    breakdown jsonb;
    amount integer;
    settle jsonb;
    amount_due integer;
    quote jsonb;
    gross_value integer;
    adjustments jsonb;
begin
    if p_session_id is null or p_session_id <= 0 or length(normalized) < 3 then
        return null;
    end if;

    select s.* into row
      from public.parking_sessions s
     where s.id = p_session_id;
    if not found then
        return null;
    end if;

    if not exists (
        select 1 from public.vehicles v
         where v.id = row.vehicle_id
           and upper(regexp_replace(v.plate, '\s', '', 'g')) = normalized
    ) then
        return null;
    end if;

    select coalesce(ps.business_timezone, 'America/Bogota'),
           coalesce(ps.currency, 'COP'),
           coalesce(ps.online_payments_enabled, false),
           coalesce(ps.online_payment_min_amount, 0),
           coalesce(ps.online_payment_grace_minutes, 15)
      into tz, currency_code, online_enabled, online_min, grace
      from public.parking_settings ps
     where ps.lot_id = row.lot_id;
    tz := coalesce(tz, 'America/Bogota');
    currency_code := coalesce(currency_code, 'COP');
    grace := coalesce(grace, 15);

    exit_at := coalesce(row.exit_time, now());
    has_pass := exists (
        select 1
          from public.monthly_passes mp
         where mp.vehicle_id = row.vehicle_id
           and mp.lot_id = row.lot_id
           and mp.active
           and mp.start_date <= (now() at time zone tz)::date
           and mp.end_date >= (now() at time zone tz)::date
    );

    breakdown := public.fare_breakdown(
        row.category_id, row.entry_time, exit_at, has_pass
    );

    if row.status = 'closed' then
        amount := coalesce(row.amount_charged, (breakdown ->> 'amount')::int);
        gross_value := coalesce(row.gross_amount, amount);
        adjustments := row.fare_adjustments;
        amount_due := 0;
    else
        quote := public.fare_quote(row.id, exit_at, 0, false);
        amount := (quote ->> 'amount_due')::integer;
        gross_value := (quote ->> 'gross')::integer;
        adjustments := quote -> 'adjustments';
        settle := public.online_settlement_amounts(
            coalesce((quote ->> 'amount_due')::integer, amount),
            row.online_paid_amount,
            row.online_paid_at,
            exit_at,
            grace
        );
        amount_due := (settle ->> 'desk_due')::integer;
    end if;

    return jsonb_build_object(
        'session_id', row.id,
        'status', row.status,
        'entry_time', row.entry_time,
        'exit_time', row.exit_time,
        'duration_seconds', greatest(
            0,
            extract(epoch from (exit_at - row.entry_time))::int
        ),
        'currency', currency_code,
        'has_pass', has_pass,
        'amount', amount,
        'gross', gross_value,
        'adjustments', adjustments,
        'pricing', quote -> 'pricing',
        'quote', quote,
        'breakdown', breakdown,
        'online_payments_enabled', online_enabled,
        'online_paid_amount', row.online_paid_amount,
        'amount_due', amount_due,
        'grace_until', settle -> 'grace_until',
        'online_min_amount', online_min
    );
end;
$function$;

CREATE OR REPLACE FUNCTION public.pricing_session_lock(p_session_id integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    lot integer := public.current_lot_id();
    session public.parking_sessions%rowtype;
    lock jsonb;
    hourly_base integer := 0;
begin
    perform public.require_app_user();

    select * into session
      from public.parking_sessions s
     where s.id = p_session_id;
    if not found or session.lot_id <> lot then
        raise exception 'SessionNotFoundError';
    end if;
    lock := session.pricing_lock;
    if lock is null then
        return null;
    end if;

    select t.amount into hourly_base
      from public.tariffs t
     where t.category_id = session.category_id and t.lot_id = session.lot_id
       and t.type = 'hourly' and t.active
     order by t.id limit 1;
    hourly_base := coalesce(hourly_base, 0);

    return jsonb_build_object(
        'session_id', session.id,
        'rule_id', (lock ->> 'rule_id')::integer,
        'rule_name', lock ->> 'rule_name',
        'kind', lock ->> 'kind',
        'multiplier_bps', (lock ->> 'multiplier_bps')::integer,
        'surcharge_amount', (lock ->> 'surcharge_amount')::integer,
        'hourly_base', hourly_base,
        'hourly_locked', public.pricing_apply(lock, hourly_base),
        'occupancy_pct', (lock ->> 'occupancy_pct')::integer,
        'locked_at', lock -> 'locked_at',
        'source', lock ->> 'source'
    );
end;
$function$;

-- ---------------------------------------------------------------------------
-- Occupancy and availability. The desk screens count a hold until the end of its
-- grace window, as the entry guard does: no screen offers a place that check_in
-- rejects.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.capacity_snapshot()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    lot integer := public.current_lot_id();
    car_open bigint;
    moto_open bigint;
    keys_open bigint;
    car_reserved bigint;
    moto_reserved bigint;
    reservations_active bigint;
    reservations_expiring bigint;
    car_capacity integer := 0;
    moto_capacity integer := 0;
    car_settings integer := 0;
    moto_settings integer := 0;
    key_capacity integer := 0;
    car_out integer := 0;
    moto_out integer := 0;
    car_spots integer := 0;
    car_active integer := 0;
    moto_spots integer := 0;
    moto_active integer := 0;
begin
    perform public.require_app_user();

    select count(*) into car_open
      from public.parking_sessions s
      join public.categories c on c.id = s.category_id
     where s.status = 'open'
       and s.lot_id = lot
       and lower(c.name) in ('car', 'carro', 'auto', 'camioneta', 'suv');

    select count(*) into moto_open
      from public.parking_sessions s
      join public.categories c on c.id = s.category_id
     where s.status = 'open'
       and s.lot_id = lot
       and lower(c.name) in ('moto', 'motos', 'motorcycle');

    select count(*) into car_reserved
      from public.category_reservations r
      join public.categories c on c.id = r.category_id
     where r.status = 'active'
       and r.reserved_until + public.reservation_grace(lot) > now()
       and r.lot_id = lot
       and lower(c.name) in ('car', 'carro', 'auto', 'camioneta', 'suv');

    select count(*) into moto_reserved
      from public.category_reservations r
      join public.categories c on c.id = r.category_id
     where r.status = 'active'
       and r.reserved_until + public.reservation_grace(lot) > now()
       and r.lot_id = lot
       and lower(c.name) in ('moto', 'motos', 'motorcycle');

    select count(*) into reservations_active
      from public.category_reservations r
     where r.status = 'active'
       and r.reserved_until + public.reservation_grace(lot) > now()
       and r.lot_id = lot;

    select count(*) into reservations_expiring
      from public.category_reservations r
     where r.status = 'active'
       and r.reserved_until > now()
       and r.reserved_until <= now() + interval '2 hours'
       and r.lot_id = lot;

    select count(*) into keys_open
      from public.parking_sessions s
     where s.status = 'open'
       and s.lot_id = lot
       and s.left_keys;

    select coalesce(ps.car_capacity, 0), coalesce(ps.moto_capacity, 0),
           coalesce(ps.key_capacity, 0),
           coalesce(ps.car_out_of_service, 0),
           coalesce(ps.moto_out_of_service, 0)
      into car_capacity, moto_capacity, key_capacity, car_out, moto_out
      from public.parking_settings ps
     where ps.lot_id = lot;

    select count(*), count(*) filter (where status = 'active')
      into car_spots, car_active
      from public.parking_spots sp
     where sp.lot_id = lot and sp.group_name = 'car';

    select count(*), count(*) filter (where status = 'active')
      into moto_spots, moto_active
      from public.parking_spots sp
     where sp.lot_id = lot and sp.group_name = 'moto';

    car_settings := car_capacity;
    moto_settings := moto_capacity;

    if car_spots > 0 then
        car_capacity := car_spots;
        car_out := car_spots - car_active;
    end if;
    if moto_spots > 0 then
        moto_capacity := moto_spots;
        moto_out := moto_spots - moto_active;
    end if;

    return jsonb_build_object(
        'car_open', car_open,
        'car_capacity', coalesce(car_capacity, 0),
        'car_available', case
            when car_spots > 0 then car_active
            else public.usable_capacity(car_capacity, car_out)
        end,
        'car_out_of_service', coalesce(car_out, 0),
        'car_target_capacity', coalesce(car_settings, 0),
        'moto_open', moto_open,
        'moto_capacity', coalesce(moto_capacity, 0),
        'moto_available', case
            when moto_spots > 0 then moto_active
            else public.usable_capacity(moto_capacity, moto_out)
        end,
        'moto_out_of_service', coalesce(moto_out, 0),
        'moto_target_capacity', coalesce(moto_settings, 0),
        'reservations_active', reservations_active,
        'reservations_expiring', reservations_expiring,
        'car_reserved', car_reserved,
        'moto_reserved', moto_reserved,
        'keys_open', keys_open,
        'key_capacity', coalesce(key_capacity, 0)
    );
end;
$function$;

CREATE OR REPLACE FUNCTION public.occupancy_snapshot()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    total bigint;
    total_capacity bigint;
    total_reserved bigint;
    by_category jsonb;
begin
    perform public.require_app_user();

    select count(*) into total
      from public.parking_sessions s
     where s.status = 'open'
       and s.lot_id = public.current_lot_id();

    select coalesce(sum(c.capacity), 0) into total_capacity
      from public.categories c
     where c.capacity > 0
       and c.lot_id = public.current_lot_id();

    select count(*) into total_reserved
      from public.category_reservations r
     where r.status = 'active'
       and r.reserved_until + public.reservation_grace(public.current_lot_id()) > now()
       and r.lot_id = public.current_lot_id();

    select coalesce(jsonb_agg(item order by item ->> 'category_name'), '[]'::jsonb)
      into by_category
      from (
        select jsonb_build_object(
                   'category_id', c.id,
                   'category_name', c.name,
                   'count', count(s.id),
                   'capacity', c.capacity,
                   'reserved', coalesce((
                       select count(*) from public.category_reservations r
                        where r.category_id = c.id
                          and r.lot_id = public.current_lot_id()
                          and r.status = 'active'
                          and r.reserved_until + public.reservation_grace(public.current_lot_id()) > now()
                   ), 0),
                   'available', greatest(
                       c.capacity
                       - count(s.id)
                       - coalesce((
                           select count(*) from public.category_reservations r
                            where r.category_id = c.id
                              and r.status = 'active'
                              and r.reserved_until + public.reservation_grace(public.current_lot_id()) > now()
                         ), 0),
                       0
                   ),
                   'is_full', (
                       c.capacity > 0
                       and count(s.id) + coalesce((
                           select count(*) from public.category_reservations r
                            where r.category_id = c.id
                              and r.lot_id = public.current_lot_id()
                              and r.status = 'active'
                              and r.reserved_until + public.reservation_grace(public.current_lot_id()) > now()
                         ), 0) >= c.capacity
                   )
               ) as item
          from public.categories c
          left join public.parking_sessions s
            on s.category_id = c.id and s.status = 'open'
           and s.lot_id = public.current_lot_id()
         where c.lot_id = public.current_lot_id()
         group by c.id, c.name, c.capacity
      ) categories;

    return jsonb_build_object(
        'total_open', total,
        'total_reserved', total_reserved,
        'lot_id', public.current_lot_id(),
        'total_capacity', total_capacity,
        'by_category', by_category
    );
end;
$function$;

CREATE OR REPLACE FUNCTION public.slot_board()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    lot integer := public.current_lot_id();
    car_capacity integer := 0;
    moto_capacity integer := 0;
    car_out integer := 0;
    moto_out integer := 0;
    sessions jsonb := '[]'::jsonb;
    holds jsonb := '[]'::jsonb;
    spots jsonb := '[]'::jsonb;
begin
    perform public.require_app_user();

    select coalesce(ps.car_capacity, 0), coalesce(ps.moto_capacity, 0),
           coalesce(ps.car_out_of_service, 0),
           coalesce(ps.moto_out_of_service, 0)
      into car_capacity, moto_capacity, car_out, moto_out
      from public.parking_settings ps
     where ps.lot_id = lot;

    select coalesce(
               jsonb_agg(
                   jsonb_build_object(
                       'id', sp.id,
                       'code', sp.code,
                       'group', sp.group_name,
                       'row', sp.grid_row,
                       'col', sp.grid_col,
                       'active', sp.status = 'active'
                   )
                   order by sp.grid_row, sp.grid_col
               ),
               '[]'::jsonb
           )
      into spots
      from public.parking_spots sp
     where sp.lot_id = lot;

    select coalesce(
               jsonb_agg(item order by (item ->> 'entry_time')::timestamptz),
               '[]'::jsonb
           )
      into sessions
      from (
        select jsonb_build_object(
                   'session_id', s.id,
                   'plate', v.plate,
                   'entry_time', s.entry_time,
                   'left_keys', s.left_keys,
                   'spot_id', s.spot_id,
                   'photo_count', (
                       select count(*) from public.evidence_photos p
                        where p.session_id = s.id and p.kind = 'photo'
                   ),
                   'video_count', (
                       select count(*) from public.evidence_photos p
                        where p.session_id = s.id and p.kind = 'video'
                   ),
                   'has_pass', exists (
                       select 1 from public.monthly_passes mp
                        where mp.vehicle_id = s.vehicle_id
                          and mp.lot_id = s.lot_id
                          and mp.active
                          and mp.start_date <= (now() at time zone tz.name)::date
                          and mp.end_date >= (now() at time zone tz.name)::date
                   ),
                   'group', public.category_group(c.name)
               ) as item
          from public.parking_sessions s
          join public.vehicles v on v.id = s.vehicle_id
          join public.categories c on c.id = s.category_id
          left join lateral (
              select coalesce(ps.business_timezone, 'America/Bogota') as name
                from public.parking_settings ps
               where ps.lot_id = s.lot_id
          ) tz on true
         where s.status = 'open'
           and s.lot_id = lot
      ) rows;

    select coalesce(
               jsonb_agg(item order by (item ->> 'reserved_until')::timestamptz),
               '[]'::jsonb
           )
      into holds
      from (
        select jsonb_build_object(
                   'plate', r.plate,
                   'reserved_until', r.reserved_until,
                   'group', public.category_group(c.name)
               ) as item
          from public.category_reservations r
          join public.categories c on c.id = r.category_id
         where r.lot_id = lot
           and r.status = 'active'
           and r.reserved_until + public.reservation_grace(lot) > now()
      ) rows;

    return jsonb_build_object(
        'car_capacity', coalesce(car_capacity, 0),
        'moto_capacity', coalesce(moto_capacity, 0),
        'car_out_of_service', coalesce(car_out, 0),
        'moto_out_of_service', coalesce(moto_out, 0),
        'sessions', sessions,
        'holds', holds,
        'spots', spots
    );
end;
$function$;

CREATE OR REPLACE FUNCTION public.public_availability_base(p_lot_id integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    lot public.parking_lots%rowtype;
    settings public.parking_settings%rowtype;
    category public.categories%rowtype;
    tz text;
    spot_group text;
    group_configured boolean;
    group_capacity integer;
    spots_total integer;
    open_cat integer;
    reserved_cat integer;
    open_group integer;
    reserved_group integer;
    available integer;
    group_available integer;
    items jsonb := '[]'::jsonb;
begin
    select * into lot
      from public.parking_lots l
     where l.id = p_lot_id and l.active;
    if not found then
        return null;
    end if;
    select * into settings
      from public.parking_settings ps
     where ps.lot_id = p_lot_id;
    tz := coalesce(settings.business_timezone, lot.timezone, 'America/Bogota');

    for category in
        select * from public.categories c
         where c.lot_id = p_lot_id
         order by c.id
    loop
        spot_group := public.category_group(category.name);
        select count(*) into spots_total
          from public.parking_spots sp
         where sp.lot_id = p_lot_id
           and sp.group_name = spot_group;
        if spots_total > 0 then
            group_configured := true;
            select count(*) into group_capacity
              from public.parking_spots sp
             where sp.lot_id = p_lot_id
               and sp.group_name = spot_group
               and sp.status = 'active';
        else
            group_configured := case
                when spot_group = 'car' then coalesce(settings.car_capacity, 0) > 0
                when spot_group = 'moto' then coalesce(settings.moto_capacity, 0) > 0
                else false
            end;
            group_capacity := case
                when spot_group = 'car' then public.usable_capacity(
                    coalesce(settings.car_capacity, 0),
                    coalesce(settings.car_out_of_service, 0)
                )
                when spot_group = 'moto' then public.usable_capacity(
                    coalesce(settings.moto_capacity, 0),
                    coalesce(settings.moto_out_of_service, 0)
                )
                else 0
            end;
        end if;

        select count(*) into open_cat
          from public.parking_sessions s
         where s.lot_id = p_lot_id
           and s.status = 'open'
           and s.category_id = category.id;
        select count(*) into reserved_cat
          from public.category_reservations r
         where r.lot_id = p_lot_id
           and r.category_id = category.id
           and r.status = 'active'
           and r.reserved_until + public.reservation_grace(p_lot_id) > now();

        available := null;
        if coalesce(category.capacity, 0) > 0 then
            available := greatest(category.capacity - open_cat - reserved_cat, 0);
        end if;

        if group_configured then
            select count(*) into open_group
              from public.parking_sessions s
              join public.categories c on c.id = s.category_id
             where s.lot_id = p_lot_id
               and s.status = 'open'
               and public.category_group(c.name) = spot_group;
            select count(*) into reserved_group
              from public.category_reservations r
              join public.categories c on c.id = r.category_id
             where r.lot_id = p_lot_id
               and r.status = 'active'
               and r.reserved_until + public.reservation_grace(p_lot_id) > now()
               and public.category_group(c.name) = spot_group;
            group_available := greatest(group_capacity - open_group - reserved_group, 0);
            if available is null or group_available < available then
                available := group_available;
            end if;
        end if;

        items := items || jsonb_build_object(
            'id', category.id,
            'name', category.name,
            'group', spot_group,
            'hourly_amount', coalesce((
                select t.amount
                  from public.tariffs t
                 where t.category_id = category.id
                   and t.type = 'hourly'
                   and t.active
                 order by t.id
                 limit 1
            ), 0),
            'category_capacity', coalesce(category.capacity, 0),
            'group_capacity', case when group_configured then group_capacity else 0 end,
            'occupied', open_cat,
            'reserved', reserved_cat,
            'available', available,
            'is_full', available is not null and available <= 0
        );
    end loop;

    return jsonb_build_object(
        'lot', jsonb_build_object(
            'id', lot.id,
            'name', lot.name,
            'address', coalesce(settings.address, ''),
            'schedule', coalesce(settings.schedule, ''),
            'phone', coalesce(settings.phone, ''),
            'whatsapp', coalesce(settings.whatsapp, ''),
            'logo_path', coalesce(settings.logo_path, ''),
            'cover_path', coalesce(settings.cover_path, ''),
            'timezone', tz,
            'currency', coalesce(settings.currency, 'COP')
        ),
        'max_reservation_hours', 24,
        'categories', items
    );
end;
$function$;

CREATE OR REPLACE FUNCTION public.occupancy_grid(p_lot integer, p_from date, p_to date)
 RETURNS TABLE(group_name text, day date, hour integer, occupancy integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
    with tz as (
        select coalesce(
            (select ps.business_timezone from public.parking_settings ps
              where ps.lot_id = p_lot),
            'America/Bogota'
        ) as name
    ), grp as (
        select distinct public.category_group(c.name) as g
          from public.categories c
         where c.lot_id = p_lot
    ), slots as (
        select g.g, d::date as day, h
          from grp g,
               generate_series(p_from::timestamp, p_to::timestamp, interval '1 day') d,
               generate_series(0, 23) h
    ), marks as (
        select public.category_group(c.name) as g, m as mark
          from public.parking_sessions s
          join public.categories c on c.id = s.category_id
          cross join tz
          cross join lateral (
              select s.entry_time at time zone tz.name as e,
                     least(
                         coalesce(s.exit_time, now()),
                         s.entry_time + interval '72 hours'
                     ) at time zone tz.name as x
          ) t
          cross join lateral generate_series(
              date_trunc('hour', t.e)
                  + case
                        when t.e = date_trunc('hour', t.e) then interval '0'
                        else interval '1 hour'
                    end,
              t.x - interval '1 microsecond',
              interval '1 hour'
          ) m
         where s.lot_id = p_lot
           and s.entry_time >= p_from::timestamp at time zone tz.name - interval '72 hours'
           and s.entry_time < (p_to + 1)::timestamp at time zone tz.name
           and m >= p_from::timestamp
           and m < (p_to + 1)::timestamp
    ), counted as (
        select g, mark::date as day, extract(hour from mark)::integer as hour,
               count(*) as n
          from marks
         group by 1, 2, 3
    )
    select s.g, s.day, s.h, coalesce(c.n, 0)::integer
      from slots s
      left join counted c on c.g = s.g and c.day = s.day and c.hour = s.h;
$function$;

CREATE OR REPLACE FUNCTION public.forecast_compute(p_lot integer, p_horizon integer, p_now timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    enabled boolean := true;
    weeks integer := 8;
    min_samples integer := 4;
    decay_pct integer := 85;
    full_pct integer := 100;
    tz text;
    now_local timestamp;
    hour0 timestamp;
    fraction double precision;
    grp text;
    cap integer;
    cur integer;
    p0 numeric;
    p1 numeric;
    s0 integer;
    s1 integer;
    dev numeric;
    k integer;
    mark timestamp;
    ahead double precision;
    raw numeric;
    prev_value numeric;
    prev_ahead double precision;
    hours jsonb;
    level text;
    threshold numeric;
    groups jsonb := '[]'::jsonb;
    any_capacity boolean := false;
    confidence text;
    min_used integer;
    full_at text;
    cross_hours double precision;
    cross_at timestamp;
    oldest_computed timestamptz;
    cell_computed timestamptz;
begin
    select fs.enabled, fs.history_weeks, fs.min_samples,
           fs.blend_decay_pct, fs.full_threshold_pct
      into enabled, weeks, min_samples, decay_pct, full_pct
      from public.forecast_settings fs
     where fs.lot_id = p_lot;
    if not found then
        enabled := true;
        weeks := 8;
        min_samples := 4;
        decay_pct := 85;
        full_pct := 100;
    end if;
    if not enabled then
        return jsonb_build_object(
            'lot_id', p_lot, 'status', 'disabled', 'horizon_hours', p_horizon,
            'groups', '[]'::jsonb, 'profile_computed_at', null
        );
    end if;

    select coalesce(ps.business_timezone, l.timezone, 'America/Bogota') into tz
      from public.parking_lots l
      left join public.parking_settings ps on ps.lot_id = l.id
     where l.id = p_lot;
    tz := coalesce(tz, 'America/Bogota');
    now_local := p_now at time zone tz;
    hour0 := date_trunc('hour', now_local);
    fraction := extract(minute from now_local) / 60.0;

    for grp in select unnest(array['car', 'moto']) loop
        cap := public.group_capacity(p_lot, grp);
        continue when cap is null or cap <= 0;
        any_capacity := true;

        select pr.median_occupancy, pr.samples, pr.computed_at
          into p0, s0, oldest_computed
          from public.occupancy_profile pr
         where pr.lot_id = p_lot and pr.group_name = grp
           and pr.dow = extract(dow from hour0)
           and pr.hour = extract(hour from hour0);
        if not found or s0 < min_samples then
            continue;
        end if;
        select pr.median_occupancy, pr.samples, pr.computed_at
          into p1, s1, cell_computed
          from public.occupancy_profile pr
         where pr.lot_id = p_lot and pr.group_name = grp
           and pr.dow = extract(dow from hour0 + interval '1 hour')
           and pr.hour = extract(hour from hour0 + interval '1 hour');
        if not found or s1 < min_samples then
            continue;
        end if;
        oldest_computed := least(oldest_computed, cell_computed);

        select count(*) into cur
          from public.parking_sessions s
          join public.categories c on c.id = s.category_id
         where s.lot_id = p_lot
           and s.status = 'open'
           and public.category_group(c.name) = grp;

        dev := cur - (p0 + fraction * (p1 - p0));
        threshold := cap * full_pct / 100.0;
        hours := '[]'::jsonb;
        prev_value := cur;
        prev_ahead := 0;
        full_at := null;
        min_used := least(s0, s1);

        for k in 1 .. p_horizon loop
            mark := hour0 + k * interval '1 hour';
            select pr.median_occupancy, pr.samples, pr.computed_at
              into p0, s0, cell_computed
              from public.occupancy_profile pr
             where pr.lot_id = p_lot and pr.group_name = grp
               and pr.dow = extract(dow from mark)
               and pr.hour = extract(hour from mark);
            if not found or s0 < min_samples then
                hours := null;
                exit;
            end if;
            min_used := least(min_used, s0);
            oldest_computed := least(oldest_computed, cell_computed);

            ahead := extract(epoch from (mark - now_local)) / 3600.0;
            raw := p0 + dev * power(decay_pct / 100.0, ahead);

            level := case
                when raw >= threshold then 'full'
                when raw >= cap * 0.8 then 'busy'
                else 'free'
            end;
            hours := hours || jsonb_build_array(jsonb_build_object(
                'hour_start', to_char(mark, 'YYYY-MM-DD"T"HH24:00'),
                'hour', extract(hour from mark)::integer,
                'expected', round(least(greatest(raw, 0), cap))::integer,
                'level', level
            ));

            if full_at is null
               and prev_value < threshold
               and raw >= threshold then
                cross_hours := prev_ahead
                    + (threshold - prev_value) / (raw - prev_value)
                      * (ahead - prev_ahead);
                cross_at := now_local + cross_hours * interval '1 hour';
                full_at := to_char(
                    date_trunc('hour', cross_at)
                        + round(extract(minute from cross_at) / 15)
                          * interval '15 minutes',
                    'HH24:MI'
                );
            end if;
            prev_value := raw;
            prev_ahead := ahead;
        end loop;

        if hours is null then
            continue;
        end if;
        confidence := case
            when min_used >= 7 then 'high'
            when min_used >= 5 then 'medium'
            else 'low'
        end;
        groups := groups || jsonb_build_array(jsonb_build_object(
            'group', grp,
            'capacity', cap,
            'current', cur,
            'confidence', confidence,
            'samples', min_used,
            'full_now', cur >= threshold,
            'full_at', case when cur >= threshold then null else full_at end,
            'hours', hours
        ));
    end loop;

    return jsonb_build_object(
        'lot_id', p_lot,
        'timezone', tz,
        'generated_at', p_now,
        'status', case
            when jsonb_array_length(groups) > 0 then 'ok'
            when not any_capacity then 'no_capacity'
            else 'insufficient_history'
        end,
        'horizon_hours', p_horizon,
        'profile_computed_at', oldest_computed,
        'groups', groups
    );
end;
$function$;

-- ---------------------------------------------------------------------------
-- Reports and history.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.report_revenue(p_start_date date, p_end_date date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    tz text;
    window_start timestamptz;
    window_end timestamptz;
    total bigint;
    discounts bigint;
    discounted_sessions bigint;
    pass_revenue bigint;
    by_day jsonb;
    by_category jsonb;
    by_payment jsonb;
    pass_by_payment jsonb;
    audit jsonb;
begin
    perform public.require_admin();
    if p_start_date > p_end_date then
        raise exception 'InvalidReportRangeError';
    end if;

    select coalesce(business_timezone, 'America/Bogota') into tz
      from public.parking_settings where lot_id = public.current_lot_id();
    tz := coalesce(tz, 'America/Bogota');
    window_start := p_start_date::timestamp at time zone tz;
    window_end := (p_end_date + 1)::timestamp at time zone tz;

    select coalesce(sum(s.amount_charged), 0),
           coalesce(sum(s.discount_amount), 0),
           count(*) filter (where s.discount_amount > 0)
      into total, discounts, discounted_sessions
      from public.parking_sessions s
     where s.status = 'closed'
       and s.lot_id = public.current_lot_id()
       and s.exit_time >= window_start
       and s.exit_time < window_end;

    select coalesce(sum(p.amount), 0) into pass_revenue
      from public.monthly_pass_payments p
     where p.lot_id = public.current_lot_id()
       and p.status = 'paid'
       and p.paid_at >= window_start
       and p.paid_at < window_end;

    select coalesce(jsonb_agg(item order by item ->> 'date'), '[]'::jsonb) into by_day
      from (
        select jsonb_build_object(
                   'date', to_char(exit_time at time zone tz, 'YYYY-MM-DD'),
                   'amount', coalesce(sum(amount_charged), 0)
               ) as item
          from public.parking_sessions s
         where s.status = 'closed'
       and s.lot_id = public.current_lot_id()
           and s.exit_time >= window_start
           and s.exit_time < window_end
         group by to_char(exit_time at time zone tz, 'YYYY-MM-DD')
      ) days;

    select coalesce(jsonb_agg(item order by item ->> 'category_name'), '[]'::jsonb)
      into by_category
      from (
        select jsonb_build_object(
                   'category_id', c.id,
                   'category_name', c.name,
                   'amount', coalesce(sum(s.amount_charged), 0)
               ) as item
          from public.parking_sessions s
          join public.categories c on c.id = s.category_id
         where s.status = 'closed'
       and s.lot_id = public.current_lot_id()
           and s.exit_time >= window_start
           and s.exit_time < window_end
         group by c.id, c.name
      ) categories;

    select coalesce(jsonb_agg(item order by item ->> 'payment_method'), '[]'::jsonb)
      into by_payment
      from (
        select jsonb_build_object(
                   'payment_method', payment_method,
                   'amount', coalesce(sum(amount), 0)
               ) as item
          from (
            select coalesce(s.payment_method, 'unknown') as payment_method,
                   s.amount_charged - s.online_paid_amount as amount
              from public.parking_sessions s
             where s.status = 'closed'
               and s.lot_id = public.current_lot_id()
               and s.exit_time >= window_start
               and s.exit_time < window_end
            union all
            select 'online',
                   s.online_paid_amount
              from public.parking_sessions s
             where s.status = 'closed'
               and s.lot_id = public.current_lot_id()
               and s.exit_time >= window_start
               and s.exit_time < window_end
               and s.online_paid_amount > 0
          ) rows
         group by payment_method
      ) payments;

    select coalesce(jsonb_agg(item order by item ->> 'payment_method'), '[]'::jsonb)
      into pass_by_payment
      from (
        select jsonb_build_object(
                   'payment_method', p.payment_method,
                   'amount', coalesce(sum(p.amount), 0)
               ) as item
          from public.monthly_pass_payments p
         where p.lot_id = public.current_lot_id()
           and p.status = 'paid'
           and p.paid_at >= window_start
           and p.paid_at < window_end
         group by p.payment_method
      ) pass_payments;

    select coalesce(jsonb_agg(item order by item ->> 'discount_at' desc), '[]'::jsonb)
      into audit
      from (
        select jsonb_build_object(
                   'session_id', s.id,
                   'plate', v.plate,
                   'ticket_number', s.ticket_number,
                   'amount_charged', s.amount_charged,
                   'discount_amount', s.discount_amount,
                   'discount_reason', s.discount_reason,
                   'discount_at', s.discount_at,
                   'admin', u.username
               ) as item
          from public.parking_sessions s
          join public.vehicles v on v.id = s.vehicle_id
          join public.users u on u.id = s.discount_by
         where s.status = 'closed'
       and s.lot_id = public.current_lot_id()
           and s.discount_amount > 0
           and s.exit_time >= window_start
           and s.exit_time < window_end
         order by s.discount_at desc
         limit 50
      ) discounts_log;

    return jsonb_build_object(
        'start_date', p_start_date,
        'end_date', p_end_date,
        'total', total,
        'pass_revenue', pass_revenue,
        'total_discounts', discounts,
        'discounted_sessions', discounted_sessions,
        'by_day', by_day,
        'by_category', by_category,
        'by_payment', by_payment,
        'pass_by_payment', pass_by_payment,
        'discount_audit', audit
    );
end;
$function$;

CREATE OR REPLACE FUNCTION public.report_revenue_all(p_start_date date, p_end_date date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    tz text;
    window_start timestamptz;
    window_end timestamptz;
    total bigint;
    discounts bigint;
    discounted_sessions bigint;
    pass_revenue bigint;
    by_day jsonb;
    by_category jsonb;
    by_payment jsonb;
    pass_by_payment jsonb;
    audit jsonb;
begin
    perform public.require_platform_admin();
    if p_start_date > p_end_date then
        raise exception 'InvalidReportRangeError';
    end if;

    select coalesce(business_timezone, 'America/Bogota') into tz
      from public.parking_settings where lot_id = public.current_lot_id();
    tz := coalesce(tz, 'America/Bogota');
    window_start := p_start_date::timestamp at time zone tz;
    window_end := (p_end_date + 1)::timestamp at time zone tz;

    select coalesce(sum(s.amount_charged), 0),
           coalesce(sum(s.discount_amount), 0),
           count(*) filter (where s.discount_amount > 0)
      into total, discounts, discounted_sessions
      from public.parking_sessions s
     where s.status = 'closed'
       and s.exit_time >= window_start
       and s.exit_time < window_end;

    select coalesce(sum(p.amount), 0) into pass_revenue
      from public.monthly_pass_payments p
     where p.status = 'paid'
       and p.paid_at >= window_start
       and p.paid_at < window_end;

    select coalesce(jsonb_agg(item order by item ->> 'date'), '[]'::jsonb) into by_day
      from (
        select jsonb_build_object(
                   'date', to_char(exit_time at time zone tz, 'YYYY-MM-DD'),
                   'amount', coalesce(sum(amount_charged), 0)
               ) as item
          from public.parking_sessions s
         where s.status = 'closed'
           and s.exit_time >= window_start
           and s.exit_time < window_end
         group by to_char(exit_time at time zone tz, 'YYYY-MM-DD')
      ) days;

    select coalesce(jsonb_agg(item order by item ->> 'category_name'), '[]'::jsonb)
      into by_category
      from (
        select jsonb_build_object(
                   'category_id', c.id,
                   'category_name', c.name,
                   'amount', coalesce(sum(s.amount_charged), 0)
               ) as item
          from public.parking_sessions s
          join public.categories c on c.id = s.category_id
         where s.status = 'closed'
           and s.exit_time >= window_start
           and s.exit_time < window_end
         group by c.id, c.name
      ) categories;

    select coalesce(jsonb_agg(item order by item ->> 'payment_method'), '[]'::jsonb)
      into by_payment
      from (
        select jsonb_build_object(
                   'payment_method', payment_method,
                   'amount', coalesce(sum(amount), 0)
               ) as item
          from (
            select coalesce(s.payment_method, 'unknown') as payment_method,
                   s.amount_charged - s.online_paid_amount as amount
              from public.parking_sessions s
             where s.status = 'closed'
               and s.exit_time >= window_start
               and s.exit_time < window_end
            union all
            select 'online',
                   s.online_paid_amount
              from public.parking_sessions s
             where s.status = 'closed'
               and s.exit_time >= window_start
               and s.exit_time < window_end
               and s.online_paid_amount > 0
          ) rows
         group by payment_method
      ) payments;

    select coalesce(jsonb_agg(item order by item ->> 'payment_method'), '[]'::jsonb)
      into pass_by_payment
      from (
        select jsonb_build_object(
                   'payment_method', p.payment_method,
                   'amount', coalesce(sum(p.amount), 0)
               ) as item
          from public.monthly_pass_payments p
         where p.status = 'paid'
           and p.paid_at >= window_start
           and p.paid_at < window_end
         group by p.payment_method
      ) pass_payments;

    select coalesce(jsonb_agg(item order by item ->> 'discount_at' desc), '[]'::jsonb)
      into audit
      from (
        select jsonb_build_object(
                   'session_id', s.id,
                   'plate', v.plate,
                   'ticket_number', s.ticket_number,
                   'amount_charged', s.amount_charged,
                   'discount_amount', s.discount_amount,
                   'discount_reason', s.discount_reason,
                   'discount_at', s.discount_at,
                   'admin', u.username
               ) as item
          from public.parking_sessions s
          join public.vehicles v on v.id = s.vehicle_id
          join public.users u on u.id = s.discount_by
         where s.status = 'closed'
           and s.discount_amount > 0
           and s.exit_time >= window_start
           and s.exit_time < window_end
         order by s.discount_at desc
         limit 50
      ) discounts_log;

    return jsonb_build_object(
        'start_date', p_start_date,
        'end_date', p_end_date,
        'total', total,
        'by_lot', (
            select coalesce(jsonb_agg(item order by item ->> 'lot'), '[]'::jsonb)
              from (
                select jsonb_build_object(
                           'lot', l.name,
                           'lot_id', l.id,
                           'amount', coalesce(sum(s.amount_charged), 0),
                           'tickets', count(s.id),
                           'avg_ticket', case
                               when count(s.id) = 0 then 0
                               else (coalesce(sum(s.amount_charged), 0) / count(s.id))::integer
                           end
                       ) as item
                  from public.parking_lots l
                  left join public.parking_sessions s
                    on s.lot_id = l.id
                   and s.status = 'closed'
                   and s.exit_time >= window_start
                   and s.exit_time < window_end
                 group by l.id, l.name
              ) lots
        ),
        'pass_revenue', pass_revenue,
        'total_discounts', discounts,
        'discounted_sessions', discounted_sessions,
        'by_day', by_day,
        'by_category', by_category,
        'by_payment', by_payment,
        'pass_by_payment', pass_by_payment,
        'discount_audit', audit
    );
end;
$function$;

CREATE OR REPLACE FUNCTION public.report_pricing_impact(p_start_date date, p_end_date date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    lot integer := public.current_lot_id();
    tz text;
    window_start timestamptz;
    window_end timestamptz;
    locked integer;
    surcharged integer;
    discounted integer;
    extra bigint;
    given_discount bigint;
    by_rule jsonb;
begin
    perform public.require_admin();
    if p_start_date is null or p_end_date is null or p_start_date > p_end_date then
        raise exception 'InvalidReportRangeError';
    end if;

    select coalesce(business_timezone, 'America/Bogota') into tz
      from public.parking_settings where lot_id = lot;
    tz := coalesce(tz, 'America/Bogota');
    window_start := p_start_date::timestamp at time zone tz;
    window_end := (p_end_date + 1)::timestamp at time zone tz;

    with rows as (
        select s.id,
               s.pricing_lock,
               s.gross_amount - (public.fare_breakdown(
                   s.category_id, s.entry_time, s.exit_time, false
               ) ->> 'amount')::integer as delta
          from public.parking_sessions s
         where s.lot_id = lot
           and s.status = 'closed'
           and s.pricing_lock is not null
           and not coalesce(s.lost_ticket, false)
           and s.payment_method is distinct from 'monthly_pass'
           and s.gross_amount is not null
           and s.exit_time >= window_start
           and s.exit_time < window_end
    )
    select count(*),
           count(*) filter (where delta > 0),
           count(*) filter (where delta < 0),
           coalesce(sum(delta) filter (where delta > 0), 0),
           coalesce(-sum(delta) filter (where delta < 0), 0)
      into locked, surcharged, discounted, extra, given_discount
      from rows;

    select coalesce(jsonb_agg(jsonb_build_object(
               'rule_id', coalesce(r.rule_id, -1),
               'name', r.rule_name,
               'sessions', r.sessions,
               'delta', r.delta
           ) order by r.sessions desc), '[]'::jsonb)
      into by_rule
      from (
        select (s.pricing_lock ->> 'rule_id')::integer as rule_id,
               s.pricing_lock ->> 'rule_name' as rule_name,
               count(*) as sessions,
               coalesce(sum(s.gross_amount - (public.fare_breakdown(
                   s.category_id, s.entry_time, s.exit_time, false
               ) ->> 'amount')::integer), 0) as delta
          from public.parking_sessions s
         where s.lot_id = lot
           and s.status = 'closed'
           and s.pricing_lock is not null
           and not coalesce(s.lost_ticket, false)
           and s.payment_method is distinct from 'monthly_pass'
           and s.exit_time >= window_start
           and s.exit_time < window_end
         group by 1, 2
      ) r;

    return jsonb_build_object(
        'from', p_start_date,
        'to', p_end_date,
        'locked_sessions', locked,
        'surcharged_sessions', surcharged,
        'discounted_sessions', discounted,
        'extra_revenue', extra,
        'discount_given', given_discount,
        'net_delta', extra - given_discount,
        'by_rule', by_rule
    );
end;
$function$;

CREATE OR REPLACE FUNCTION public.pricing_simulate(p_days integer DEFAULT 30, p_rules jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    lot integer := public.require_lot_admin();
    settings public.parking_settings%rowtype;
    tz text;
    total_sessions integer;
    considered integer := 0;
    affected integer := 0;
    base_total bigint := 0;
    simulated_total bigint := 0;
    at_floor integer := 0;
    at_ceiling integer := 0;
    session record;
    category_id integer;
    category_name text;
    spot_group text;
    base integer;
    others integer;
    occupancy integer;
    capacity integer;
    local_at timestamp;
    lock jsonb;
    detail jsonb;
    rule public.pricing_rules%rowtype;
    candidate public.pricing_rules%rowtype;
    idx integer := 0;
    simulated integer;
    rows jsonb := '[]'::jsonb;
    by_rule jsonb;
    by_hour jsonb;
begin
    if p_days is null or p_days < 1 or p_days > 90 then
        raise exception 'InvalidReportRangeError';
    end if;

    select count(*) into total_sessions
      from public.parking_sessions s
     where s.lot_id = lot
       and s.status = 'closed'
       and not coalesce(s.lost_ticket, false)
       and s.payment_method is distinct from 'monthly_pass'
       and s.entry_time >= now() - make_interval(days => p_days);
    if total_sessions > 20000 then
        raise exception 'PricingSimulationTooLargeError';
    end if;

    select * into settings from public.parking_settings ps where ps.lot_id = lot;
    tz := coalesce(settings.business_timezone, 'America/Bogota');

    for session in
        select s.*
          from public.parking_sessions s
         where s.lot_id = lot
           and s.status = 'closed'
           and not coalesce(s.lost_ticket, false)
           and s.payment_method is distinct from 'monthly_pass'
           and s.entry_time >= now() - make_interval(days => p_days)
    loop
        select c.id, c.name into category_id, category_name
          from public.categories c
         where c.id = session.category_id;
        if category_id is null then
            continue;
        end if;
        spot_group := public.category_group(category_name);

        begin
            base := (public.fare_breakdown(
                category_id, session.entry_time, session.exit_time, false
            ) ->> 'amount')::integer;
        exception when others then
            if sqlerrm not like '%MissingHourlyTariffError%' then raise; end if;
            continue;
        end;
        if base is null or base <= 0 then
            continue;
        end if;

        capacity := public.pricing_group_capacity(lot, spot_group);
        if capacity > 0 then
            select count(*) into others
              from public.parking_sessions o
              join public.categories oc on oc.id = o.category_id
             where o.lot_id = lot
               and o.id <> session.id
               and public.category_group(oc.name) = spot_group
               and o.entry_time <= session.entry_time
               and (o.exit_time is null or o.exit_time > session.entry_time);
            occupancy := least(floor(100 * others::numeric / capacity)::integer, 999);
        else
            occupancy := null;
        end if;

        local_at := session.entry_time at time zone tz;
        lock := null;
        idx := 0;

        if p_rules is null then
            for rule in
                select r.* from public.pricing_rules r
                 where r.lot_id = lot and r.active
                 order by r.priority desc, r.id
            loop
                if public.pricing_rule_matches(rule, spot_group, local_at, occupancy) then
                    lock := jsonb_build_object(
                        'v', 1, 'rule_id', rule.id, 'rule_name', rule.name,
                        'kind', case when rule.surcharge_amount = 0 then 'multiplier'
                                     when rule.multiplier_bps = 10000 then 'surcharge'
                                     else 'both' end,
                        'multiplier_bps', rule.multiplier_bps,
                        'surcharge_amount', rule.surcharge_amount,
                        'floor_bps', coalesce(settings.pricing_floor_bps, 10000),
                        'ceiling_bps', coalesce(settings.pricing_ceiling_bps, 15000),
                        'round_to', coalesce(settings.pricing_round_to, 1),
                        'occupancy_pct', occupancy, 'locked_at', now(),
                        'source', 'checkin'
                    );
                    exit;
                end if;
            end loop;
        else
            for candidate in
                select * from jsonb_to_recordset(p_rules) as x(
                    name text, priority integer, "group" text,
                    min_occupancy integer, max_occupancy integer,
                    weekdays integer, from_time time, to_time time,
                    multiplier_bps integer, surcharge_amount integer
                )
            loop
                idx := idx + 1;
                perform public.pricing_check_rule_fields(
                    candidate.name, candidate.priority, candidate.group_name,
                    candidate.min_occupancy_pct, candidate.max_occupancy_pct,
                    candidate.weekdays, candidate.from_time, candidate.to_time,
                    candidate.multiplier_bps, candidate.surcharge_amount
                );
                candidate.id := -idx;
                candidate.lot_id := lot;
                candidate.active := true;
                if public.pricing_rule_matches(candidate, spot_group, local_at, occupancy) then
                    lock := jsonb_build_object(
                        'v', 1, 'rule_id', -idx, 'rule_name', candidate.name,
                        'kind', case when candidate.surcharge_amount = 0 then 'multiplier'
                                     when candidate.multiplier_bps = 10000 then 'surcharge'
                                     else 'both' end,
                        'multiplier_bps', candidate.multiplier_bps,
                        'surcharge_amount', candidate.surcharge_amount,
                        'floor_bps', coalesce(settings.pricing_floor_bps, 10000),
                        'ceiling_bps', coalesce(settings.pricing_ceiling_bps, 15000),
                        'round_to', coalesce(settings.pricing_round_to, 1),
                        'occupancy_pct', occupancy, 'locked_at', now(),
                        'source', 'checkin'
                    );
                    exit;
                end if;
            end loop;
        end if;

        considered := considered + 1;
        base_total := base_total + base;
        detail := public.pricing_apply_detail(lock, base);
        simulated := coalesce((detail ->> 'amount')::integer, base);
        simulated_total := simulated_total + simulated;
        if (detail ->> 'clamped') = 'floor' then
            at_floor := at_floor + 1;
        elsif (detail ->> 'clamped') = 'ceiling' then
            at_ceiling := at_ceiling + 1;
        end if;
        if lock is not null and simulated <> base then
            affected := affected + 1;
        end if;

        rows := rows || jsonb_build_object(
            'rule_id', case when lock is null then null else (lock ->> 'rule_id')::integer end,
            'rule_name', lock ->> 'rule_name',
            'delta', simulated - base,
            'hour', extract(hour from local_at)::integer
        );
    end loop;

    select coalesce(jsonb_agg(jsonb_build_object(
               'rule_id', coalesce(r.rule_id, -1),
               'name', r.rule_name,
               'sessions', r.sessions,
               'delta', r.delta
           ) order by r.sessions desc), '[]'::jsonb)
      into by_rule
      from (
        select x.rule_id, x.rule_name, count(*) as sessions, sum(x.delta) as delta
          from jsonb_to_recordset(rows) as x(
              rule_id integer, rule_name text, delta integer, hour integer)
         where x.rule_name is not null
         group by x.rule_id, x.rule_name
      ) r;

    select coalesce(jsonb_agg(jsonb_build_object(
               'hour', h.hour,
               'sessions', h.sessions,
               'delta', h.delta
           ) order by h.hour), '[]'::jsonb)
      into by_hour
      from (
        select x.hour, count(*) as sessions, sum(x.delta) as delta
          from jsonb_to_recordset(rows) as x(
              rule_id integer, rule_name text, delta integer, hour integer)
         group by x.hour
      ) h;

    return jsonb_build_object(
        'days', p_days,
        'from', now() - make_interval(days => p_days),
        'to', now(),
        'sessions_considered', considered,
        'sessions_affected', affected,
        'base_total', base_total,
        'simulated_total', simulated_total,
        'delta', simulated_total - base_total,
        'delta_pct_bps', case
            when base_total = 0 then null
            else round((simulated_total - base_total) * 10000.0 / base_total)::integer
        end,
        'at_floor', at_floor,
        'at_ceiling', at_ceiling,
        'by_rule', by_rule,
        'by_hour', by_hour,
        'assumptions', jsonb_build_object(
            'holds_excluded', true, 'tariffs', 'current', 'capacity', 'current')
    );
end;
$function$;

CREATE OR REPLACE FUNCTION public.session_records(p_plate text DEFAULT NULL::text, p_limit integer DEFAULT 50, p_offset integer DEFAULT 0, p_from date DEFAULT NULL::date, p_to date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    lot integer := public.current_lot_id();
    filter_plate text := upper(regexp_replace(coalesce(p_plate, ''), '\s', '', 'g'));
    take integer := least(greatest(coalesce(p_limit, 50), 1), 500);
    skip integer := greatest(coalesce(p_offset, 0), 0);
    tz text;
    total bigint;
    records jsonb;
begin
    perform public.require_app_user();

    if p_from is not null and p_to is not null and p_from > p_to then
        raise exception 'InvalidReportRangeError';
    end if;

    select coalesce(ps.business_timezone, 'America/Bogota') into tz
      from public.parking_settings ps
     where ps.lot_id = lot;
    tz := coalesce(tz, 'America/Bogota');

    select count(*) into total
      from public.parking_sessions s
      join public.vehicles v on v.id = s.vehicle_id
     where s.lot_id = lot
       and (filter_plate = '' or v.plate ilike '%' || filter_plate || '%')
       and (p_from is null or (s.entry_time at time zone tz)::date >= p_from)
       and (p_to is null or (s.entry_time at time zone tz)::date <= p_to);

    select coalesce(
               jsonb_agg(item order by (item ->> 'entry_time')::timestamptz desc),
               '[]'::jsonb
           )
      into records
      from (
        select jsonb_build_object(
                   'id', s.id,
                   'plate', v.plate,
                   'category', c.name,
                   'entry_time', s.entry_time,
                   'exit_time', s.exit_time,
                   'status', s.status,
                   'amount_charged', coalesce(s.amount_charged, 0),
                   'ticket_number', s.ticket_number,
                   'payment_method', s.payment_method,
                   'photo_count', (
                       select count(*)
                         from public.evidence_photos e
                        where e.session_id = s.id
                   ),
                   'duration_seconds', extract(epoch from (
                       coalesce(s.exit_time, now()) - s.entry_time
                   ))::integer
               ) as item
          from public.parking_sessions s
          join public.vehicles v on v.id = s.vehicle_id
          join public.categories c on c.id = s.category_id
         where s.lot_id = lot
           and (filter_plate = '' or v.plate ilike '%' || filter_plate || '%')
           and (p_from is null or (s.entry_time at time zone tz)::date >= p_from)
           and (p_to is null or (s.entry_time at time zone tz)::date <= p_to)
         order by s.entry_time desc
         limit take offset skip
      ) rows;

    return jsonb_build_object('total', total, 'records', records);
end;
$function$;

-- ---------------------------------------------------------------------------
-- Correcting the category: it follows the vehicle into the open stay of the lot
-- that owns the category, and nowhere else. Closed stays are history.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.update_vehicle_details(p_id integer, p_patch jsonb, p_base_version integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    vehicle public.vehicles%rowtype;
    lot integer;
    allowed constant text[] := array[
        'category_id', 'color', 'brand', 'owner_phone', 'owner_name'
    ];
    unknown_keys text[];
    category integer;
begin
    perform public.require_admin();
    if p_id is null or jsonb_typeof(coalesce(p_patch, 'null'::jsonb)) <> 'object' then
        raise exception 'InvalidDataError';
    end if;

    select coalesce(array_agg(k), '{}')
      into unknown_keys
      from jsonb_object_keys(p_patch) as k
     where k <> all (allowed);
    if array_length(unknown_keys, 1) is not null then
        raise exception 'InvalidDataError';
    end if;

    select * into vehicle from public.vehicles where id = p_id for update;
    if not found then
        raise exception 'VehicleNotFoundError';
    end if;

    -- Scope. `vehicle_in_current_lot` admits every admin, which is what let a
    -- lot admin edit a vehicle another lot served, so the check is explicit.
    if not public.is_platform_admin() then
        lot := public.current_lot_id();
        if not (
            exists (
                select 1 from public.parking_sessions s
                 where s.vehicle_id = p_id and s.lot_id = lot
            )
            or exists (
                select 1 from public.monthly_passes mp
                 where mp.vehicle_id = p_id and mp.lot_id = lot
            )
            or exists (
                select 1 from public.category_reservations r
                 where r.plate = vehicle.plate
                   and r.lot_id = lot
                   and r.status in ('active', 'used')
            )
        ) then
            -- Same error as an unknown plate: never reveal that it exists
            -- elsewhere.
            raise exception 'VehicleNotFoundError';
        end if;
    end if;

    if p_base_version is not null and p_base_version <> vehicle.version then
        raise exception 'VersionConflictError';
    end if;

    if p_patch ? 'category_id' then
        category := (p_patch ->> 'category_id')::integer;
        if category is null then
            raise exception 'InvalidDataError';
        end if;
        if not exists (select 1 from public.categories c where c.id = category) then
            raise exception 'CategoryNotFoundError';
        end if;
        if not public.is_platform_admin()
           and not exists (
               select 1 from public.categories c
                where c.id = category and c.lot_id = lot
           ) then
            raise exception 'CategoryNotFoundError';
        end if;
    end if;

    update public.vehicles
       set category_id = case when p_patch ? 'category_id'
                              then category else category_id end,
           color = case when p_patch ? 'color'
                        then nullif(btrim(coalesce(p_patch ->> 'color', '')), '')
                        else color end,
           brand = case when p_patch ? 'brand'
                        then nullif(btrim(coalesce(p_patch ->> 'brand', '')), '')
                        else brand end,
           owner_phone = case when p_patch ? 'owner_phone'
                              then nullif(btrim(coalesce(p_patch ->> 'owner_phone', '')), '')
                              else owner_phone end,
           owner_name = case when p_patch ? 'owner_name'
                             then nullif(btrim(coalesce(p_patch ->> 'owner_name', '')), '')
                             else owner_name end
     where id = p_id
     returning * into vehicle;

    if p_patch ? 'category_id' then
        update public.parking_sessions s
           set category_id = category
          from public.categories c
         where s.vehicle_id = p_id
           and s.status = 'open'
           and c.id = category
           and c.lot_id = s.lot_id;
    end if;

    return to_jsonb(vehicle);
end;
$function$;

-- `create or replace` keeps the grants of every function above; the two new
-- helpers are internal.
revoke all on function public.category_in_lot(integer, integer) from public, anon, authenticated;
revoke all on function public.set_session_category() from public, anon, authenticated;
grant execute on function public.category_in_lot(integer, integer) to service_role;
grant execute on function public.set_session_category() to service_role;
