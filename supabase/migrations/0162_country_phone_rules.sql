-- Country phone rules (openspec/changes/add-country-currency, D6).
--
-- Public booking, its lookup/cancel/pricing and the waitlist accepted only a
-- Colombian mobile (`^3[0-9]{9}$`, optional 57) and pass renewal prefixed
-- `57` to WhatsApp numbers. The rule now follows `parking_settings.country`:
--
--   CO  10 digits starting with 3       (optional 57)  -- unchanged
--   US  NANP [2-9]XX [2-9]XX XXXX       (optional 1)
--   BR  DDD (2 digits 1-9) + 9 + 8      (optional 55)  -- mobiles only
--
-- Phones are stored in national form (as before for CO); the stored-phone
-- checks relax to 10-11 digits because a check cannot read the lot country.
-- `public_availability` exposes `lot.country` so the booking page validates
-- with the same rule. Function bodies are the latest ones (0147, 0092, 0091,
-- 0121, 0106, 0116) with only the phone lines changed; grants restated
-- (0149 convention).

create or replace function public.phone_local_for_country(p_phone text, p_country text)
returns text
language plpgsql
immutable
set search_path = public
as $$
declare
    digits text := regexp_replace(coalesce(p_phone, ''), '\D', '', 'g');
begin
    case upper(coalesce(p_country, 'CO'))
        when 'US' then
            if length(digits) = 11 and left(digits, 1) = '1' then
                digits := right(digits, 10);
            end if;
            return case when digits ~ '^[2-9][0-9]{2}[2-9][0-9]{6}$' then digits end;
        when 'BR' then
            if length(digits) = 13 and left(digits, 2) = '55' then
                digits := right(digits, 11);
            end if;
            return case when digits ~ '^[1-9]{2}9[0-9]{8}$' then digits end;
        else
            if length(digits) = 12 and left(digits, 2) = '57' then
                digits := right(digits, 10);
            end if;
            return case when digits ~ '^3[0-9]{9}$' then digits end;
    end case;
end;
$$;

create or replace function public.phone_e164_for_country(p_local text, p_country text)
returns text
language sql
immutable
set search_path = public
as $$
    select case upper(coalesce(p_country, 'CO'))
               when 'US' then '1'
               when 'BR' then '55'
               else '57'
           end || p_local;
$$;

-- National mobile under the lot's country rule, or null.
create or replace function public.lot_phone_local(p_lot_id integer, p_phone text)
returns text
language sql
stable
security definer
set search_path = public
as $$
    select public.phone_local_for_country(
        p_phone,
        coalesce((select ps.country from public.parking_settings ps where ps.lot_id = p_lot_id), 'CO')
    );
$$;

-- WhatsApp recipient: a national mobile of the lot's country gets its dial
-- code; anything else (already international, foreign) is kept as given.
create or replace function public.lot_phone_e164(p_lot_id integer, p_phone text)
returns text
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    lot_country text := coalesce(
        (select ps.country from public.parking_settings ps where ps.lot_id = p_lot_id), 'CO');
    national text := public.phone_local_for_country(p_phone, lot_country);
begin
    if national is not null and national = p_phone then
        return public.phone_e164_for_country(national, lot_country);
    end if;
    return p_phone;
end;
$$;

revoke all on function public.phone_local_for_country(text, text) from public, anon;
revoke all on function public.phone_e164_for_country(text, text) from public, anon;
grant execute on function public.phone_local_for_country(text, text) to authenticated, service_role;
grant execute on function public.phone_e164_for_country(text, text) to authenticated, service_role;
revoke all on function public.lot_phone_local(integer, text) from public, anon, authenticated;
revoke all on function public.lot_phone_e164(integer, text) from public, anon, authenticated;
grant execute on function public.lot_phone_local(integer, text) to service_role;
grant execute on function public.lot_phone_e164(integer, text) to service_role;

-- Stored phones: national form of any supported country (10-11 digits).
alter table public.category_reservations
    drop constraint if exists category_reservations_public_contact_check;
alter table public.category_reservations
    add constraint category_reservations_public_contact_check
    check (
        source not in ('public', 'waitlist')
        or (
            customer_name is not null
            and length(btrim(customer_name)) between 1 and 120
            -- `null ~ pattern` is null: the explicit null test keeps the rule.
            and customer_phone is not null
            and customer_phone ~ '^[0-9]{10,11}$'
        )
    );

alter table public.reservation_waitlist
    drop constraint if exists reservation_waitlist_contact_check;
alter table public.reservation_waitlist
    add constraint reservation_waitlist_contact_check check (
        customer_phone ~ '^[0-9]{10,11}$'
        and length(btrim(customer_name)) between 1 and 120
    );

-- public_create_reservation_verified
create or replace function public.public_create_reservation_verified(
    p_lot_id integer,
    p_plate text,
    p_category_id integer,
    p_until timestamp with time zone,
    p_customer_name text default null,
    p_customer_phone text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    lot public.parking_lots%rowtype;
    settings public.parking_settings%rowtype;
    normalized text := upper(regexp_replace(coalesce(p_plate, ''), '\s', '', 'g'));
    customer_name text := btrim(coalesce(p_customer_name, ''));
    phone_digits text := regexp_replace(coalesce(p_customer_phone, ''), '\D', '', 'g');
    phone_local text;
    category_name text;
    timezone_name text;
    reservation public.category_reservations%rowtype;
begin
    select * into lot
      from public.parking_lots l
     where l.id = p_lot_id and l.active;
    if not found then
        raise exception 'LotNotFoundError';
    end if;
    if normalized !~ '^[A-Z0-9-]{3,20}$' then
        raise exception 'InvalidPlateError';
    end if;
    if customer_name = '' or length(customer_name) > 120 then
        raise exception 'InvalidNameError';
    end if;
    -- Mobile rule of the lot country (0162; CO is the 0088 rule).
    phone_local := public.lot_phone_local(p_lot_id, phone_digits);
    if phone_local is null then
        raise exception 'InvalidPhoneError';
    end if;
    if p_until is null
       or p_until <= now() + interval '10 minutes'
       or p_until > now() + interval '24 hours' then
        raise exception 'InvalidReservationWindowError';
    end if;

    select lower(c.name) into category_name
      from public.categories c
     where c.id = p_category_id
       and c.lot_id = p_lot_id;
    if not found then
        raise exception 'CategoryNotFoundError';
    end if;

    select * into settings
      from public.parking_settings ps
     where ps.lot_id = p_lot_id;

    -- Throttle: serialize public bookings per lot so two concurrent requests
    -- cannot both read "one below the ceiling", then count the window.
    perform pg_advisory_xact_lock(hashtext('public_booking_throttle'), p_lot_id);
    if (
        select count(*)
          from public.category_reservations r
         where r.lot_id = p_lot_id
           and r.source = 'public'
           and r.created_at > now() - interval '1 hour'
    ) >= coalesce(settings.public_booking_hourly_limit, 20) then
        raise exception 'BookingThrottledError';
    end if;

    -- Per-phone ceiling: public holds this phone created in the last 24 hours
    -- in this lot, whatever their status, so book-and-cancel does not reset
    -- it. Complements the "two active holds per phone" rule below.
    if (
        select count(*)
          from public.category_reservations r
         where r.lot_id = p_lot_id
           and r.source = 'public'
           and r.customer_phone = phone_local
           and r.created_at > now() - interval '24 hours'
    ) >= coalesce(settings.public_booking_phone_daily_limit, 5) then
        raise exception 'ReservationLimitError';
    end if;

    -- Public holds may take only part of a category: staff holds and walk-ins
    -- keep the rest even when someone books every free space with fake data.
    if (
        select count(*)
          from public.category_reservations r
         where r.lot_id = p_lot_id
           and r.category_id = p_category_id
           and r.source = 'public'
           and r.status = 'active'
           and r.reserved_until > now()
    ) >= coalesce(settings.public_booking_max_active_holds, 10) then
        raise exception 'CategoryFullError';
    end if;

    perform public.reservation_capacity_check(p_lot_id, p_category_id, normalized);

    if exists (
        select 1
          from public.category_reservations r
         where r.lot_id = p_lot_id
           and r.plate = normalized
           and r.status = 'active'
           and r.reserved_until > now()
    ) then
        raise exception 'ReservationExistsError';
    end if;

    if (
        select count(*)
          from public.category_reservations r
         where r.lot_id = p_lot_id
           and r.customer_phone = phone_local
           and r.status = 'active'
           and r.reserved_until > now()
    ) >= 2 then
        raise exception 'ReservationLimitError';
    end if;

    insert into public.category_reservations (
        plate, category_id, reserved_until, notes, created_by, lot_id,
        customer_name, customer_phone, source
    )
    values (
        normalized, p_category_id, p_until, null, null, p_lot_id,
        customer_name, phone_local, 'public'
    )
    returning * into reservation;

    timezone_name := coalesce(settings.business_timezone, lot.timezone, 'America/Bogota');

    insert into public.notifications (
        user_id, type, title, body, data, dedupe_key, lot_id
    )
    select u.id,
           'public_reservation',
           'Reserva web: ' || reservation.plate,
           customer_name || ' reservó ' || category_name || ' hasta ' ||
               to_char(reservation.reserved_until at time zone timezone_name, 'HH24:MI'),
           jsonb_build_object(
               'reservation_id', reservation.id,
               'plate', reservation.plate,
               'category_id', p_category_id
           ),
           'public_reservation:' || reservation.id || ':user:' || u.id,
           p_lot_id
      from public.users u
      join public.lot_members lm on lm.user_id = u.id
     where lm.lot_id = p_lot_id
       and u.is_active
    on conflict (dedupe_key) do nothing;

    -- The customer gets the code and the time on WhatsApp, the same way a
    -- receipt does. Queued (never sent here) and drained by
    -- `whatsapp-dispatch`, which needs an approved template with the body
    -- params name, plate, until, lot.
    if coalesce(settings.whatsapp_auto, false) then
        insert into public.whatsapp_messages (
            lot_id, to_phone, template, language, params
        )
        values (
            p_lot_id,
            phone_local,
            'reservation_confirmed',
            'es',
            jsonb_build_array(
                customer_name,
                reservation.plate,
                to_char(
                    reservation.reserved_until at time zone timezone_name,
                    'DD/MM HH24:MI'
                ),
                lot.name
            )
        );
    end if;

    return jsonb_build_object(
        'id', reservation.id,
        'plate', reservation.plate,
        'category_id', reservation.category_id,
        'category_name', category_name,
        'reserved_until', reservation.reserved_until,
        'status', reservation.status,
        'lot', jsonb_build_object(
            'id', lot.id,
            'name', lot.name,
            'address', coalesce(settings.address, ''),
            'phone', coalesce(settings.phone, ''),
            'whatsapp', coalesce(settings.whatsapp, '')
        )
    );
end;
$$;

-- public_join_waitlist_verified
create or replace function public.public_join_waitlist_verified(
    p_lot_id integer,
    p_plate text,
    p_category_id integer,
    p_wait_until timestamptz,
    p_hold_minutes integer,
    p_customer_name text default null,
    p_customer_phone text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    lot public.parking_lots%rowtype;
    settings public.parking_settings%rowtype;
    normalized text := upper(regexp_replace(coalesce(p_plate, ''), '\s', '', 'g'));
    customer_name text := btrim(coalesce(p_customer_name, ''));
    phone_digits text := regexp_replace(coalesce(p_customer_phone, ''), '\D', '', 'g');
    phone_local text;
    category public.categories%rowtype;
    entry_group text;
    timezone_name text;
    entry public.reservation_waitlist%rowtype;
    active_count integer;
    position integer;
    capacity_free boolean := false;
    notify_channel text;
begin
    select * into lot
      from public.parking_lots l
     where l.id = p_lot_id and l.active;
    if not found then
        raise exception 'LotNotFoundError';
    end if;
    if normalized !~ '^[A-Z0-9-]{3,20}$' then
        raise exception 'InvalidPlateError';
    end if;
    if customer_name = '' or length(customer_name) > 120 then
        raise exception 'InvalidNameError';
    end if;
    -- Mobile rule of the lot country (0162; CO is the 0088 rule).
    phone_local := public.lot_phone_local(p_lot_id, phone_digits);
    if phone_local is null then
        raise exception 'InvalidPhoneError';
    end if;
    -- Waiting at least 10 minutes and at most a day; a hold between 10 and
    -- 1440 minutes, the same bounds as the table check.
    if p_wait_until is null
       or p_wait_until <= now() + interval '10 minutes'
       or p_wait_until > now() + interval '24 hours'
       or p_hold_minutes is null
       or p_hold_minutes not between 10 and 1440 then
        raise exception 'InvalidWaitWindowError';
    end if;

    select * into settings
      from public.parking_settings ps
     where ps.lot_id = p_lot_id;
    if not coalesce(settings.waitlist_enabled, false) then
        raise exception 'WaitlistDisabledError';
    end if;

    select * into category
      from public.categories c
     where c.id = p_category_id
       and c.lot_id = p_lot_id;
    if not found then
        raise exception 'CategoryNotFoundError';
    end if;
    entry_group := public.category_group(lower(category.name));

    -- Same lock, key and window as public bookings, but counting waitlist
    -- entries: a waitlist flood never eats the booking quota and vice versa.
    perform pg_advisory_xact_lock(hashtext('public_booking_throttle'), p_lot_id);
    if (
        select count(*)
          from public.reservation_waitlist w
         where w.lot_id = p_lot_id
           and w.created_at > now() - interval '1 hour'
    ) >= coalesce(settings.public_booking_hourly_limit, 20) then
        raise exception 'BookingThrottledError';
    end if;

    -- The space is still there: the customer should book, not wait. The probe
    -- sets a flag instead of raising inside the block so the "not needed"
    -- answer cannot be swallowed by the handler.
    begin
        perform public.reservation_capacity_check(
            p_lot_id, p_category_id, normalized
        );
        capacity_free := true;
    exception when others then
        if sqlerrm not like '%CategoryFullError%'
           and sqlerrm not like '%ParkingFullError%' then
            raise;
        end if;
    end;
    if capacity_free then
        raise exception 'WaitlistNotNeededError';
    end if;

    if exists (
        select 1
          from public.category_reservations r
         where r.lot_id = p_lot_id
           and r.plate = normalized
           and r.status = 'active'
           and r.reserved_until > now()
    ) then
        raise exception 'ReservationExistsError';
    end if;

    if exists (
        select 1
          from public.reservation_waitlist w
         where w.lot_id = p_lot_id
           and w.plate = normalized
           and w.status in ('waiting', 'offered')
    ) then
        raise exception 'WaitlistExistsError';
    end if;

    select count(*) into active_count
      from public.reservation_waitlist w
     where w.lot_id = p_lot_id
       and w.customer_phone = phone_local
       and w.status in ('waiting', 'offered');
    if active_count >= 2 then
        raise exception 'WaitlistLimitError';
    end if;

    select count(*) into active_count
      from public.reservation_waitlist w
     where w.lot_id = p_lot_id
       and w.status in ('waiting', 'offered');
    if active_count >= coalesce(settings.waitlist_max_entries, 30) then
        raise exception 'WaitlistFullError';
    end if;

    insert into public.reservation_waitlist (
        lot_id, category_id, group_name, plate, customer_name, customer_phone,
        wait_until, hold_minutes
    )
    values (
        p_lot_id, p_category_id, entry_group, normalized, customer_name,
        phone_local, p_wait_until, p_hold_minutes
    )
    returning * into entry;

    select count(*) + 1 into position
      from public.reservation_waitlist w
     where w.lot_id = p_lot_id
       and w.group_name = entry_group
       and w.status = 'waiting'
       and (w.created_at, w.id) < (entry.created_at, entry.id);

    timezone_name := coalesce(settings.business_timezone, lot.timezone, 'America/Bogota');
    notify_channel := case when coalesce(settings.whatsapp_auto, false)
                           then 'whatsapp' else 'screen' end;

    insert into public.notifications (
        user_id, type, title, body, data, dedupe_key, lot_id
    )
    select u.id,
           'waitlist_joined',
           'Lista de espera: ' || entry.plate,
           customer_name || ' espera ' || lower(category.name),
           jsonb_build_object(
               'entry_id', entry.id,
               'plate', entry.plate,
               'category_id', p_category_id
           ),
           'waitlist_joined:' || entry.id || ':user:' || u.id,
           p_lot_id
      from public.users u
      join public.lot_members lm on lm.user_id = u.id
     where lm.lot_id = p_lot_id
       and u.is_active
    on conflict (dedupe_key) do nothing;

    return jsonb_build_object(
        'id', entry.id,
        'plate', entry.plate,
        'category_id', entry.category_id,
        'category_name', lower(category.name),
        'status', entry.status,
        'position', position,
        'wait_until', entry.wait_until,
        'hold_minutes', entry.hold_minutes,
        'claim_minutes', coalesce(settings.waitlist_claim_minutes, 15),
        'notify_channel', notify_channel,
        'lot', jsonb_build_object(
            'id', lot.id,
            'name', lot.name,
            'address', coalesce(settings.address, ''),
            'phone', coalesce(settings.phone, ''),
            'whatsapp', coalesce(settings.whatsapp, '')
        )
    );
end;
$$;

-- public_reservation_lookup
create or replace function public.public_reservation_lookup(
    p_lot_id integer,
    p_reservation_id bigint,
    p_customer_phone text
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    phone_digits text := regexp_replace(coalesce(p_customer_phone, ''), '\D', '', 'g');
    phone_local text;
    lot public.parking_lots%rowtype;
    settings public.parking_settings%rowtype;
    reservation public.category_reservations%rowtype;
    category public.categories%rowtype;
begin
    -- National form under the lot country's rule (0162); input that does not
    -- match stays as digits and simply finds nothing.
    phone_local := coalesce(public.lot_phone_local(p_lot_id, phone_digits), phone_digits);

    select * into reservation
      from public.category_reservations r
     where r.id = p_reservation_id
       and r.lot_id = p_lot_id
       and r.customer_phone = phone_local
       and r.source = 'public'
       and r.status = 'active'
       and r.reserved_until > now();
    if not found then
        return null;
    end if;

    select * into lot
      from public.parking_lots l
     where l.id = p_lot_id and l.active;
    select * into settings
      from public.parking_settings ps
     where ps.lot_id = p_lot_id;
    select * into category
      from public.categories c
     where c.id = reservation.category_id;

    return jsonb_build_object(
        'id', reservation.id,
        'plate', reservation.plate,
        'category_id', reservation.category_id,
        'category_name', coalesce(category.name, ''),
        'reserved_until', reservation.reserved_until,
        'status', reservation.status,
        'lot', jsonb_build_object(
            'id', p_lot_id,
            'name', coalesce(lot.name, ''),
            'address', coalesce(settings.address, ''),
            'phone', coalesce(settings.phone, ''),
            'whatsapp', coalesce(settings.whatsapp, '')
        )
    );
end;
$$;

-- public_cancel_reservation
create or replace function public.public_cancel_reservation(
    p_lot_id integer,
    p_reservation_id bigint,
    p_plate text,
    p_customer_phone text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    normalized text := upper(regexp_replace(coalesce(p_plate, ''), '\s', '', 'g'));
    phone_digits text := regexp_replace(coalesce(p_customer_phone, ''), '\D', '', 'g');
    phone_local text;
    reservation public.category_reservations%rowtype;
begin
    -- National form under the lot country's rule (0162); input that does not
    -- match stays as digits and simply finds nothing.
    phone_local := coalesce(public.lot_phone_local(p_lot_id, phone_digits), phone_digits);

    update public.category_reservations r
       set status = 'cancelled'
     where r.id = p_reservation_id
       and r.lot_id = p_lot_id
       and r.plate = normalized
       and r.customer_phone = phone_local
       and r.source = 'public'
       and r.status = 'active'
    returning * into reservation;

    if not found then
        raise exception 'ReservationNotFoundError';
    end if;

    return jsonb_build_object(
        'id', reservation.id,
        'plate', reservation.plate,
        'status', reservation.status,
        'reserved_until', reservation.reserved_until
    );
end;
$$;

-- public_reservation_pricing
create or replace function public.public_reservation_pricing(
    p_lot_id integer,
    p_reservation_id bigint,
    p_customer_phone text
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    phone_digits text := regexp_replace(coalesce(p_customer_phone, ''), '\D', '', 'g');
    phone_local text;
    reservation public.category_reservations%rowtype;
    lock jsonb;
    hourly_base integer := 0;
begin
    -- National form under the lot country's rule (0162); input that does not
    -- match stays as digits and simply finds nothing.
    phone_local := coalesce(public.lot_phone_local(p_lot_id, phone_digits), phone_digits);

    select * into reservation
      from public.category_reservations r
     where r.id = p_reservation_id
       and r.lot_id = p_lot_id
       and r.customer_phone = phone_local
       and r.source = 'public'
       and r.status = 'active'
       and r.reserved_until > now();
    if not found then
        return null;
    end if;
    lock := reservation.pricing_lock;
    if lock is null then
        return null;
    end if;

    select t.amount into hourly_base
      from public.tariffs t
     where t.category_id = reservation.category_id and t.lot_id = p_lot_id
       and t.type = 'hourly' and t.active
     order by t.id limit 1;
    hourly_base := coalesce(hourly_base, 0);

    return jsonb_build_object(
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
$$;

-- public_waitlist_lookup
create or replace function public.public_waitlist_lookup(
    p_lot_id integer,
    p_entry_id bigint,
    p_customer_phone text
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    phone_digits text := regexp_replace(coalesce(p_customer_phone, ''), '\D', '', 'g');
    phone_local text;
    lot public.parking_lots%rowtype;
    settings public.parking_settings%rowtype;
    entry public.reservation_waitlist%rowtype;
    category_name text;
    position integer;
begin
    -- National form under the lot country's rule (0162); input that does not
    -- match stays as digits and simply finds nothing.
    phone_local := coalesce(public.lot_phone_local(p_lot_id, phone_digits), phone_digits);

    select * into entry
      from public.reservation_waitlist w
     where w.id = p_entry_id
       and w.lot_id = p_lot_id
       and w.customer_phone = phone_local
       and w.created_at > now() - interval '48 hours';
    if not found then
        return null;
    end if;

    select * into lot
      from public.parking_lots l
     where l.id = p_lot_id and l.active;
    select * into settings
      from public.parking_settings ps
     where ps.lot_id = p_lot_id;
    select lower(c.name) into category_name
      from public.categories c
     where c.id = entry.category_id;

    select count(*) + 1 into position
      from public.reservation_waitlist w
     where w.lot_id = p_lot_id
       and w.group_name = entry.group_name
       and w.status = 'waiting'
       and (w.created_at, w.id) < (entry.created_at, entry.id);

    return jsonb_build_object(
        'id', entry.id,
        'plate', entry.plate,
        'category_id', entry.category_id,
        'category_name', coalesce(category_name, ''),
        'status', entry.status,
        'position', position,
        'wait_until', entry.wait_until,
        'hold_minutes', entry.hold_minutes,
        'claim_minutes', coalesce(settings.waitlist_claim_minutes, 15),
        'offer_until', entry.offer_until,
        'reservation_id', entry.reservation_id,
        'notify_channel',
            case when coalesce(settings.whatsapp_auto, false)
                 then 'whatsapp' else 'screen' end,
        'lot', jsonb_build_object(
            'id', p_lot_id,
            'name', coalesce(lot.name, ''),
            'address', coalesce(settings.address, ''),
            'phone', coalesce(settings.phone, ''),
            'whatsapp', coalesce(settings.whatsapp, '')
        )
    );
end;
$$;

-- public_leave_waitlist
create or replace function public.public_leave_waitlist(
    p_lot_id integer,
    p_entry_id bigint,
    p_customer_phone text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    phone_digits text := regexp_replace(coalesce(p_customer_phone, ''), '\D', '', 'g');
    phone_local text;
    entry public.reservation_waitlist%rowtype;
begin
    -- National form under the lot country's rule (0162); input that does not
    -- match stays as digits and simply finds nothing.
    phone_local := coalesce(public.lot_phone_local(p_lot_id, phone_digits), phone_digits);

    select * into entry
      from public.reservation_waitlist w
     where w.id = p_entry_id
       and w.lot_id = p_lot_id
       and w.customer_phone = phone_local
       for update;
    if not found or entry.status in ('claimed', 'expired', 'left', 'cancelled') then
        raise exception 'WaitlistEntryNotFoundError';
    end if;

    -- Leaving an unclaimed offer releases the hold; its trigger hands the
    -- space to the next turn.
    if entry.status = 'offered' and entry.reservation_id is not null then
        update public.category_reservations
           set status = 'cancelled'
         where id = entry.reservation_id
           and status = 'active';
    end if;

    update public.reservation_waitlist
       set status = 'left'
     where id = entry.id;

    return jsonb_build_object('id', entry.id, 'status', 'left');
end;
$$;

-- waitlist_claim_entry
create or replace function public.waitlist_claim_entry(
    p_entry_id bigint,
    p_phone text,
    p_desk boolean
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    phone_digits text := regexp_replace(coalesce(p_phone, ''), '\D', '', 'g');
    phone_local text;
    entry public.reservation_waitlist%rowtype;
    reservation public.category_reservations%rowtype;
    settings public.parking_settings%rowtype;
    lot public.parking_lots%rowtype;
    category_name text;
    timezone_name text;
begin
    if p_desk then
        perform public.require_app_user();
    end if;

    select * into entry
      from public.reservation_waitlist w
     where w.id = p_entry_id
       for update;
    if not found then
        raise exception 'WaitlistEntryNotFoundError';
    end if;
    if p_desk then
        if entry.lot_id <> public.current_lot_id() then
            raise exception 'LotRequiredError';
        end if;
    else
        -- National form under the entry lot's country rule (0162).
        phone_local := coalesce(public.lot_phone_local(entry.lot_id, phone_digits), phone_digits);
        if entry.customer_phone <> phone_local then
            raise exception 'WaitlistEntryNotFoundError';
        end if;
    end if;

    if entry.status = 'waiting' then
        raise exception 'WaitlistNotOfferedError';
    end if;
    if entry.status in ('expired', 'left', 'cancelled') then
        raise exception 'OfferNoLongerAvailableError';
    end if;

    select * into settings
      from public.parking_settings ps
     where ps.lot_id = entry.lot_id;
    select * into lot
      from public.parking_lots l
     where l.id = entry.lot_id;
    select lower(c.name) into category_name
      from public.categories c
     where c.id = entry.category_id;
    timezone_name := coalesce(settings.business_timezone, lot.timezone, 'America/Bogota');

    if entry.status = 'claimed' then
        -- Idempotent: answering again with the hold the customer already has.
        select * into reservation
          from public.category_reservations r
         where r.id = entry.reservation_id;
        if not found then
            raise exception 'OfferNoLongerAvailableError';
        end if;
    else
        if entry.offer_until is null or entry.offer_until <= now() then
            raise exception 'OfferNoLongerAvailableError';
        end if;
        update public.category_reservations
           set reserved_until = now() + make_interval(mins => entry.hold_minutes),
               source = 'public'
         where id = entry.reservation_id
           and status = 'active'
        returning * into reservation;
        if not found then
            update public.reservation_waitlist
               set status = 'expired'
             where id = entry.id;
            raise exception 'OfferNoLongerAvailableError';
        end if;

        update public.reservation_waitlist
           set status = 'claimed',
               claimed_at = now()
         where id = entry.id
        returning * into entry;

        update public.parking_settings
           set updated_at = now()
         where lot_id = entry.lot_id;

        if coalesce(settings.whatsapp_auto, false) then
            insert into public.whatsapp_messages (
                lot_id, to_phone, template, language, params
            )
            values (
                entry.lot_id,
                entry.customer_phone,
                'reservation_confirmed',
                'es',
                jsonb_build_array(
                    entry.customer_name,
                    entry.plate,
                    to_char(
                        reservation.reserved_until at time zone timezone_name,
                        'DD/MM HH24:MI'
                    ),
                    lot.name
                )
            );
        end if;
    end if;

    return jsonb_build_object(
        'entry_id', entry.id,
        'id', reservation.id,
        'plate', reservation.plate,
        'category_id', reservation.category_id,
        'category_name', coalesce(category_name, ''),
        'reserved_until', reservation.reserved_until,
        'status', reservation.status,
        'lot', jsonb_build_object(
            'id', lot.id,
            'name', lot.name,
            'address', coalesce(settings.address, ''),
            'phone', coalesce(settings.phone, ''),
            'whatsapp', coalesce(settings.whatsapp, '')
        )
    );
end;
$$;

-- queue_pass_renewal_reminders
create or replace function public.queue_pass_renewal_reminders()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
    rec record;
    offer public.pass_renewal_offers%rowtype;
    tz text;
    today date;
    days_left integer;
    target integer;
    cadence integer[];
    period_months integer;
    new_start date;
    new_end date;
    digits text;
    phone text;
    queued boolean;
    queued_count integer := 0;
begin
    -- (1) An offer only lives until the end of the renewal window.
    update public.pass_renewal_offers
       set status = 'expired'
     where status = 'open' and expires_at < now();

    -- (2) renew_monthly_passes never revisits a parent that already has a
    -- child, so the ended ones are deactivated here. A pass whose dates still
    -- cover today is never touched.
    update public.monthly_passes mp
       set active = false
     where mp.active
       and exists (
           select 1 from public.monthly_passes child
            where child.renewed_from_id = mp.id
       )
       and exists (
           select 1 from public.parking_settings ps
            where ps.lot_id = mp.lot_id
              and mp.end_date < (now() at time zone
                  coalesce(ps.business_timezone, 'America/Bogota'))::date
       );

    -- (3) One reminder per pass and cadence window.
    for rec in
        select mp.id,
               mp.vehicle_id,
               mp.lot_id,
               mp.start_date,
               mp.end_date,
               mp.amount,
               v.plate,
               v.owner_name,
               v.owner_phone,
               ps.business_timezone,
               ps.currency,
               ps.pass_renewal_cadence,
               ps.pass_renewal_payment_links
          from public.monthly_passes mp
          join public.vehicles v on v.id = mp.vehicle_id
          join public.parking_settings ps on ps.lot_id = mp.lot_id
         where mp.active
           and coalesce(ps.pass_renewal_enabled, false)
           and coalesce(ps.whatsapp_auto, false)
           and ps.pass_renewal_cadence is not null
           and v.owner_phone is not null
           and not exists (
               select 1 from public.monthly_passes child
                where child.renewed_from_id = mp.id
           )
           and not exists (
               select 1 from public.pass_renewal_offers o
                where o.monthly_pass_id = mp.id and o.status = 'paid'
           )
    loop
        tz := coalesce(rec.business_timezone, 'America/Bogota');
        today := (now() at time zone tz)::date;
        days_left := rec.end_date - today;
        -- From -3 (ended three days ago) to +30: nothing older is nudged.
        if days_left < -3 or days_left > 30 then
            continue;
        end if;

        cadence := string_to_array(rec.pass_renewal_cadence, ',')::integer[];
        select min(d) into target from unnest(cadence) as d where d >= days_left;
        if target is null then
            continue;
        end if;

        digits := regexp_replace(coalesce(rec.owner_phone, ''), '\D', '', 'g');
        if length(digits) not between 7 and 15 then
            continue;
        end if;
        -- The Cloud API needs the country code: a national mobile of the
        -- lot's country gets its dial code (0162; was CO-only).
        phone := public.lot_phone_e164(rec.lot_id, digits);

        period_months := public.pass_period_months(rec.start_date, rec.end_date);
        new_start := rec.end_date + 1;
        new_end := case
            when period_months is not null then
                (new_start + make_interval(months => period_months))::date - 1
            else rec.end_date + (rec.end_date - rec.start_date + 1)
        end;

        if coalesce(rec.pass_renewal_payment_links, false) then
            select * into offer
              from public.pass_renewal_offers o
             where o.monthly_pass_id = rec.id and o.status = 'open';
            if found then
                update public.pass_renewal_offers
                   set period_start = new_start,
                       period_end = new_end,
                       amount = rec.amount,
                       expires_at = (rec.end_date + 8)::timestamp at time zone tz
                 where id = offer.id
                 returning * into offer;
            else
                insert into public.pass_renewal_offers (
                    lot_id, monthly_pass_id, token, period_start, period_end,
                    amount, expires_at
                )
                values (
                    rec.lot_id,
                    rec.id,
                    -- 192 random bits over two UUIDs (pgcrypto may live in a
                    -- different schema on hosted deployments).
                    left(
                        replace(gen_random_uuid()::text, '-', '') ||
                        replace(gen_random_uuid()::text, '-', ''),
                        48
                    ),
                    new_start,
                    new_end,
                    rec.amount,
                    (rec.end_date + 8)::timestamp at time zone tz
                )
                returning * into offer;
            end if;

            queued := public.queue_whatsapp_message(
                rec.lot_id,
                phone,
                'pass_renewal_link',
                jsonb_build_array(
                    coalesce(nullif(btrim(rec.owner_name), ''), 'cliente'),
                    rec.plate,
                    to_char(rec.end_date, 'DD/MM/YYYY'),
                    public.format_money(rec.amount, coalesce(rec.currency, 'COP'))
                ),
                offer.token,
                'pass_renewal:' || offer.id || ':' || target
            );
            if queued then
                update public.pass_renewal_offers
                   set reminders_sent = reminders_sent + 1,
                       last_reminder_at = now()
                 where id = offer.id;
                queued_count := queued_count + 1;
            end if;
        else
            queued := public.queue_whatsapp_message(
                rec.lot_id,
                phone,
                'pass_expiry',
                jsonb_build_array(rec.plate, to_char(rec.end_date, 'DD/MM/YYYY')),
                null,
                'pass_reminder:' || rec.id || ':' || rec.end_date || ':' || target
            );
            if queued then
                queued_count := queued_count + 1;
            end if;
        end if;
    end loop;

    return queued_count;
end;
$$;

-- send_pass_renewal_link
create or replace function public.send_pass_renewal_link(p_pass_id bigint)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    lot integer := public.require_lot_admin();
    pass public.monthly_passes%rowtype;
    settings public.parking_settings%rowtype;
    plate_value text;
    owner_name text;
    owner_phone text;
    tz text;
    today date;
    period_months integer;
    new_start date;
    new_end date;
    offer public.pass_renewal_offers%rowtype;
    digits text;
    phone text;
    queued boolean;
begin
    select * into pass
      from public.monthly_passes mp
     where mp.id = p_pass_id and mp.lot_id = lot;
    if not found then
        raise exception 'PassNotFoundError';
    end if;

    select * into settings from public.parking_settings ps where ps.lot_id = lot;
    if not coalesce(settings.pass_renewal_enabled, false)
       or not coalesce(settings.pass_renewal_payment_links, false) then
        raise exception 'PassRenewalDisabledError';
    end if;
    if not coalesce(settings.whatsapp_auto, false) then
        raise exception 'WhatsappDisabledError';
    end if;

    select v.plate, v.owner_name, v.owner_phone
      into plate_value, owner_name, owner_phone
      from public.vehicles v
     where v.id = pass.vehicle_id;
    digits := regexp_replace(coalesce(owner_phone, ''), '\D', '', 'g');
    if length(digits) not between 7 and 15 then
        raise exception 'MissingOwnerPhoneError';
    end if;
    if exists (
        select 1 from public.monthly_passes child
         where child.renewed_from_id = pass.id
    ) then
        raise exception 'PassAlreadyRenewedError';
    end if;

    tz := coalesce(settings.business_timezone, 'America/Bogota');
    today := (now() at time zone tz)::date;
    period_months := public.pass_period_months(pass.start_date, pass.end_date);
    new_start := pass.end_date + 1;
    new_end := case
        when period_months is not null then
            (new_start + make_interval(months => period_months))::date - 1
        else pass.end_date + (pass.end_date - pass.start_date + 1)
    end;

    select * into offer
      from public.pass_renewal_offers o
     where o.monthly_pass_id = pass.id and o.status = 'open';
    if found then
        update public.pass_renewal_offers
           set period_start = new_start,
               period_end = new_end,
               amount = pass.amount,
               expires_at = (pass.end_date + 8)::timestamp at time zone tz
         where id = offer.id
         returning * into offer;
    else
        insert into public.pass_renewal_offers (
            lot_id, monthly_pass_id, token, period_start, period_end, amount,
            expires_at
        )
        values (
            lot,
            pass.id,
            left(
                replace(gen_random_uuid()::text, '-', '') ||
                replace(gen_random_uuid()::text, '-', ''),
                48
            ),
            new_start,
            new_end,
            pass.amount,
            (pass.end_date + 8)::timestamp at time zone tz
        )
        returning * into offer;
    end if;

    phone := public.lot_phone_e164(lot, digits);

    queued := public.queue_whatsapp_message(
        lot,
        phone,
        'pass_renewal_link',
        jsonb_build_array(
            coalesce(nullif(btrim(owner_name), ''), 'cliente'),
            plate_value,
            to_char(pass.end_date, 'DD/MM/YYYY'),
            public.format_money(pass.amount, coalesce(settings.currency, 'COP'))
        ),
        offer.token,
        'pass_renewal_manual:' || offer.id || ':' || today
    );
    if queued then
        update public.pass_renewal_offers
           set reminders_sent = reminders_sent + 1,
               last_reminder_at = now()
         where id = offer.id;
    end if;

    return jsonb_build_object(
        'offer_id', offer.id,
        'status', offer.status,
        'queued', queued
    );
end;
$$;

-- public_availability
create or replace function public.public_availability(p_lot_id integer)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    base jsonb := public.public_availability_base(p_lot_id);
begin
    if base is null then
        return null;
    end if;
    base := public.pricing_decorate_availability(p_lot_id, base);
    -- The booking page validates phones with the lot country's rule (0162).
    if jsonb_typeof(base -> 'lot') = 'object' then
        base := jsonb_set(base, '{lot,country}', to_jsonb(coalesce(
            (select ps.country from public.parking_settings ps where ps.lot_id = p_lot_id),
            'CO')));
    end if;
    return base || jsonb_build_object(
        'forecast', public.public_forecast_block(p_lot_id)
    );
end;
$$;

revoke all on function public.public_create_reservation_verified(
    integer, text, integer, timestamp with time zone, text, text
) from public, anon, authenticated;
grant execute on function public.public_create_reservation_verified(
    integer, text, integer, timestamp with time zone, text, text
) to service_role;
revoke all on function public.public_join_waitlist_verified(
    integer, text, integer, timestamp with time zone, integer, text, text
) from public, anon, authenticated;
grant execute on function public.public_join_waitlist_verified(
    integer, text, integer, timestamp with time zone, integer, text, text
) to service_role;
revoke all on function public.public_reservation_lookup(integer, bigint, text) from public;
grant execute on function public.public_reservation_lookup(integer, bigint, text)
    to anon, authenticated;
revoke all on function public.public_cancel_reservation(integer, bigint, text, text) from public;
grant execute on function public.public_cancel_reservation(integer, bigint, text, text)
    to anon, authenticated;
revoke all on function public.public_reservation_pricing(integer, bigint, text) from public;
grant execute on function public.public_reservation_pricing(integer, bigint, text)
    to anon, authenticated;
revoke all on function public.public_waitlist_lookup(integer, bigint, text) from public;
grant execute on function public.public_waitlist_lookup(integer, bigint, text)
    to anon, authenticated;
revoke all on function public.public_leave_waitlist(integer, bigint, text) from public;
grant execute on function public.public_leave_waitlist(integer, bigint, text)
    to anon, authenticated;
revoke all on function public.waitlist_claim_entry(bigint, text, boolean)
    from public, anon, authenticated;
revoke all on function public.queue_pass_renewal_reminders()
    from public, anon, authenticated;
grant execute on function public.queue_pass_renewal_reminders() to service_role;
revoke all on function public.send_pass_renewal_link(bigint) from public, anon;
grant execute on function public.send_pass_renewal_link(bigint) to authenticated;
revoke all on function public.public_availability(integer) from public;
grant execute on function public.public_availability(integer) to anon, authenticated;
