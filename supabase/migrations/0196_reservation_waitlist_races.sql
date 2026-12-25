-- Reservations, waitlist jobs and merchant validations under concurrency.
--
-- * `create_reservation` (desk) accepted the same plate twice, for example a
--   retry after a lost answer: one car held two places until both expired. The
--   web booking already refuses it. Same rule here, checked under the lock of
--   the group. The message is one that older apps translate; the hint names
--   the exact rule.
-- * `waitlist_expire` updated the holds first and asked for the group locks
--   later. `check_in` takes them in the opposite order, so a customer entering
--   just as the offer ended could get a deadlock. And an offer claimed in the
--   last instant could be expired after the customer saw it confirmed. Now it
--   works group by group: group lock, waitlist rows, holds.
-- * One lot that raised an error rolled back the job for every lot. Each group
--   now fails alone, with a warning in the log of the job, and is tried again
--   on the next run.
-- * `create_merchant_validation` read the session FOR SHARE, so two merchants
--   at the same time both passed `merchant_max_per_session`. FOR NO KEY UPDATE
--   makes the second one wait. Lock order is unchanged (merchant, session).
--
-- Data: nothing is changed; repeated holds that already exist run out alone.
-- Bodies: 0087, 0106 and 0119. Same signatures and grants.

create or replace function public.create_reservation(
    p_plate text,
    p_category_id integer,
    p_until timestamp with time zone,
    p_notes text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    actor integer := public.require_app_user();
    lot integer := public.current_lot_id();
    normalized text := upper(regexp_replace(coalesce(p_plate, ''), '\s', '', 'g'));
    reservation public.category_reservations%rowtype;
begin
    if normalized = '' then
        raise exception 'InvalidPlateError';
    end if;
    if p_category_id is null then
        raise exception 'CategoryNotFoundError';
    end if;
    if p_until is null or p_until <= now() then
        raise exception 'InvalidReservationWindowError';
    end if;

    perform public.reservation_capacity_check(lot, p_category_id, normalized);

    -- After the check: it holds the lock of the group, so a double tap waits
    -- here and then sees the first hold.
    if exists (
        select 1
          from public.category_reservations r
         where r.lot_id = lot
           and r.plate = normalized
           and r.status = 'active'
           and r.reserved_until > now()
    ) then
        raise exception 'ReservationLimitError'
            using hint = 'ReservationExistsError';
    end if;

    insert into public.category_reservations (
        plate, category_id, reserved_until, notes, created_by, lot_id
    )
    values (
        normalized, p_category_id, p_until,
        nullif(btrim(coalesce(p_notes, '')), ''), actor, lot
    )
    returning * into reservation;

    return jsonb_build_object(
        'id', reservation.id,
        'plate', reservation.plate,
        'category_id', reservation.category_id,
        'reserved_from', reservation.reserved_from,
        'reserved_until', reservation.reserved_until,
        'status', reservation.status,
        'lot_id', reservation.lot_id,
        'notes', reservation.notes
    );
end;
$$;

revoke all on function public.create_reservation(text, integer, timestamptz, text)
    from public, anon;
grant execute on function public.create_reservation(text, integer, timestamptz, text)
    to authenticated, service_role;

create or replace function public.create_merchant_validation(
    p_merchant_id integer,
    p_session_id integer,
    p_source text,
    p_actor integer
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    merchant public.merchants%rowtype;
    session public.parking_sessions%rowtype;
    settings public.parking_settings%rowtype;
    tz text;
    already integer;
    per_session integer;
    used_today integer;
    used_month integer;
    validation_id bigint;
    terms jsonb;
begin
    perform pg_advisory_xact_lock(hashtext('merchant_validation'), p_merchant_id);

    select * into merchant from public.merchants m where m.id = p_merchant_id;
    if not found then
        raise exception 'MerchantNotFoundError';
    end if;
    if not merchant.active then
        raise exception 'MerchantInactiveError';
    end if;

    select * into session
      from public.parking_sessions s
     where s.id = p_session_id
     for no key update;
    if not found or session.status <> 'open' or session.lot_id <> merchant.lot_id then
        raise exception 'SessionNotFoundError';
    end if;

    select * into settings from public.parking_settings ps where ps.lot_id = merchant.lot_id;
    tz := coalesce(settings.business_timezone, 'America/Bogota');

    if exists (
        select 1 from public.monthly_passes mp
         where mp.vehicle_id = session.vehicle_id
           and mp.lot_id = session.lot_id
           and mp.active
           and mp.start_date <= (now() at time zone tz)::date
           and mp.end_date >= (now() at time zone tz)::date
    ) then
        raise exception 'SessionNotEligibleError';
    end if;

    if exists (
        select 1 from public.merchant_validations v
         where v.merchant_id = merchant.id
           and v.session_id = session.id
           and v.status <> 'revoked'
    ) then
        raise exception 'AlreadyValidatedError';
    end if;

    select count(*) into per_session
      from public.merchant_validations v
     where v.session_id = session.id and v.status <> 'revoked';
    if per_session >= coalesce(settings.merchant_max_per_session, 0) then
        raise exception 'MerchantLimitError';
    end if;

    select count(*) filter (
               where (v.created_at at time zone tz)::date = (now() at time zone tz)::date
           ),
           count(*) filter (
               where date_trunc('month', v.created_at at time zone tz) =
                     date_trunc('month', now() at time zone tz)
           )
      into used_today, used_month
      from public.merchant_validations v
     where v.merchant_id = merchant.id and v.status <> 'revoked';
    if merchant.daily_cap is not null and used_today >= merchant.daily_cap then
        raise exception 'MerchantCapError';
    end if;
    if merchant.monthly_cap is not null and used_month >= merchant.monthly_cap then
        raise exception 'MerchantCapError';
    end if;

    terms := jsonb_build_object(
        'merchant_name', merchant.name,
        'benefit_kind', merchant.benefit_kind,
        'benefit_value', merchant.benefit_value,
        'max_amount', merchant.max_amount,
        'billing_mode', merchant.billing_mode
    );

    insert into public.merchant_validations (
        lot_id, merchant_id, session_id, source, created_by, status, terms
    )
    values (
        merchant.lot_id, merchant.id, session.id, p_source, p_actor, 'pending', terms
    )
    returning id into validation_id;

    return jsonb_build_object(
        'validation_id', validation_id,
        'merchant_id', merchant.id,
        'merchant_name', merchant.name,
        'status', 'pending'
    );
end;
$$;

revoke all on function public.create_merchant_validation(integer, integer, text, integer)
    from public, anon, authenticated;

create or replace function public.waitlist_expire_group(p_lot integer, p_group text)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
    changed integer := 0;
    step integer := 0;
begin
    -- Order: group (as check_in), waitlist rows (as a claim), holds.
    perform pg_advisory_xact_lock(hashtext('group:' || p_lot || ':' || p_group));
    perform 1 from public.reservation_waitlist w
      where w.lot_id = p_lot and w.group_name = p_group and w.status = 'offered'
      order by w.id
        for update;

    -- A check-in consumed the hold: the customer arrived, the turn is served.
    update public.reservation_waitlist w
       set status = 'claimed',
           claimed_at = coalesce(w.claimed_at, now())
      from public.category_reservations r
     where w.lot_id = p_lot and w.group_name = p_group
       and w.status = 'offered'
       and w.reservation_id = r.id
       and r.status = 'used';
    get diagnostics step = row_count;
    changed := changed + step;

    -- The hold is gone (cancelled/expired by someone else): the offer is over.
    update public.reservation_waitlist w
       set status = 'expired'
      from public.category_reservations r
     where w.lot_id = p_lot and w.group_name = p_group
       and w.status = 'offered'
       and w.reservation_id = r.id
       and r.status in ('cancelled', 'expired');
    get diagnostics step = row_count;
    changed := changed + step;

    -- The offer ran out: free the space explicitly (status-based exclusion, so
    -- the grace window does not starve the queue) and close the turn.
    update public.category_reservations r
       set status = 'expired'
      from public.reservation_waitlist w
     where w.lot_id = p_lot and w.group_name = p_group
       and w.status = 'offered'
       and w.reservation_id = r.id
       and r.status = 'active'
       and w.offer_until <= now();
    get diagnostics step = row_count;
    changed := changed + step;

    update public.reservation_waitlist w
       set status = 'expired'
     where w.lot_id = p_lot and w.group_name = p_group
       and ((w.status = 'offered' and w.offer_until <= now())
            or (w.status = 'waiting' and w.wait_until <= now()));
    get diagnostics step = row_count;
    return changed + step;
end;
$$;

revoke all on function public.waitlist_expire_group(integer, text)
    from public, anon, authenticated;
grant execute on function public.waitlist_expire_group(integer, text) to service_role;

create or replace function public.waitlist_expire()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
    item record;
    changed integer := 0;
begin
    -- The scheduler and the host cron may overlap: one run is enough.
    if not pg_try_advisory_xact_lock(hashtext('waitlist_jobs')) then
        return 0;
    end if;
    for item in
        select distinct w.lot_id, w.group_name
          from public.reservation_waitlist w
         where w.status = 'offered'
            or (w.status = 'waiting' and w.wait_until <= now())
         order by 1, 2
    loop
        begin
            changed := changed
                + public.waitlist_expire_group(item.lot_id, item.group_name);
        exception when others then
            raise warning 'waitlist_expire: lot % group %: %',
                item.lot_id, item.group_name, sqlerrm;
        end;
    end loop;
    perform public.waitlist_dispatch_all();
    return changed;
end;
$$;

revoke all on function public.waitlist_expire() from public, anon, authenticated;
grant execute on function public.waitlist_expire() to service_role;

create or replace function public.waitlist_dispatch_all()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
    item record;
    offers integer := 0;
begin
    if not pg_try_advisory_xact_lock(hashtext('waitlist_jobs')) then
        return 0;
    end if;
    -- Groups with a kick (a space freed while the group was busy) or a queue.
    for item in
        select k.lot_id, k.group_name from public.waitlist_kicks k
        union
        select w.lot_id, w.group_name
          from public.reservation_waitlist w
         where w.status = 'waiting'
         order by 1, 2
    loop
        begin
            perform pg_advisory_xact_lock(
                hashtext('group:' || item.lot_id || ':' || item.group_name)
            );
            delete from public.waitlist_kicks k
             where k.lot_id = item.lot_id
               and k.group_name = item.group_name;
            offers := offers + public.waitlist_dispatch(item.lot_id, item.group_name);
        exception when others then
            -- The kick is back with the rollback: the next run tries again.
            raise warning 'waitlist_dispatch_all: lot % group %: %',
                item.lot_id, item.group_name, sqlerrm;
        end;
    end loop;
    return offers;
end;
$$;

revoke all on function public.waitlist_dispatch_all() from public, anon, authenticated;
grant execute on function public.waitlist_dispatch_all() to service_role;
