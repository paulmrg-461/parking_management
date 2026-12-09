-- Security: public booking gets a per-phone ceiling and a cap on active
-- public holds per category.
--
-- 0103 throttled the whole lot per hour and allowed two *active* holds per
-- phone, so one phone could book, cancel and rebook all day, and a burst of
-- fake names/phones under the hourly limit could hold every free space of a
-- category. Two per-lot settings now bound that (both counted only over
-- `source = 'public'` rows; staff holds are never affected):
--
--   * `public_booking_phone_daily_limit` (default 5): public holds one phone
--     may create in a rolling 24 hours, cancelled/expired ones included
--     -> `ReservationLimitError` (the app already maps it).
--   * `public_booking_max_active_holds` (default 10): active public holds per
--     category -> `CategoryFullError` (shown as "full" to the customer).
--
-- Same name, signature and grants as 0103; only the body of the shared
-- service-role function changes, so the anonymous gate and the captcha Edge
-- Function both enforce the limits.

alter table public.parking_settings
    add column if not exists public_booking_phone_daily_limit integer not null default 5;
alter table public.parking_settings
    add column if not exists public_booking_max_active_holds integer not null default 10;
alter table public.parking_settings
    drop constraint if exists parking_settings_public_booking_phone_limit_check;
alter table public.parking_settings
    add constraint parking_settings_public_booking_phone_limit_check
    check (public_booking_phone_daily_limit between 1 and 100);
alter table public.parking_settings
    drop constraint if exists parking_settings_public_booking_holds_check;
alter table public.parking_settings
    add constraint parking_settings_public_booking_holds_check
    check (public_booking_max_active_holds between 1 and 1000);

create index if not exists ix_reservations_public_phone_created
    on public.category_reservations (lot_id, customer_phone, created_at)
    where source = 'public';

-- Latest body: 0103.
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
    phone_local := case
        when length(phone_digits) = 12 and phone_digits like '57%'
            then right(phone_digits, 10)
        else phone_digits
    end;
    if phone_local !~ '^3[0-9]{9}$' then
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

revoke all on function public.public_create_reservation_verified(
    integer, text, integer, timestamp with time zone, text, text
) from public, anon, authenticated;
grant execute on function public.public_create_reservation_verified(
    integer, text, integer, timestamp with time zone, text, text
) to service_role;
