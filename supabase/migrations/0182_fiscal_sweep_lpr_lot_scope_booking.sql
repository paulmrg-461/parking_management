-- Four independent defects, one function each:
--
--   1. `enqueue_pending_fiscal_documents`: after an accepted credit note the
--      sweeper issued a new document by itself. It now skips every source that
--      ever had a pos/invoice; `issue_fiscal_document` still reissues by hand.
--   2. `device_ingest_lpr_read`: the pass is checked on the lot's business day
--      (`parking_settings.business_timezone`), not on a fixed Bogota day.
--   3. `resolve_lot`: an explicit lot follows the rule of `current_lot_id`
--      (0160): a member, or a platform admin on an existing lot.
--   4. Public booking and waitlist: the capacity check no longer looks at the
--      plate, so an anonymous caller cannot learn whether a vehicle is parked
--      in some lot. The answer is the same as for any other plate. Staff holds
--      (`create_reservation`) keep VehicleAlreadyInsideError.
--
-- Bodies: 0125, 0132, 0025, 0162.

create or replace function public.enqueue_pending_fiscal_documents()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
    settings public.fiscal_settings%rowtype;
    created integer := 0;
    row_id bigint;
    resolution public.fiscal_resolutions%rowtype;
    tz text;
    today date;
    remaining bigint;
begin
    for settings in
        select * from public.fiscal_settings fs
         where fs.mode = 'always' and fs.started_at is not null
    loop
        if not exists (
            select 1 from public.fiscal_resolutions r
             where r.lot_id = settings.lot_id
               and r.doc_type = 'pos'
               and r.active
        ) then
            continue;
        end if;

        for row_id in
            select s.id from public.parking_sessions s
             where s.lot_id = settings.lot_id
               and s.status = 'closed'
               and coalesce(s.amount_charged, 0) > 0
               and coalesce(s.payment_method, '') <> 'exempt'
               and s.closed_recorded_at is not null
               and s.closed_recorded_at >= settings.started_at
               and s.closed_recorded_at <= now() - interval '10 minutes'
               and not exists (
                   select 1 from public.fiscal_documents d
                    where d.source_kind = 'session' and d.source_id = s.id
                      and d.doc_type in ('pos', 'invoice'))
             order by s.id
        loop
            begin
                perform public.fiscal_create_document(
                    settings.lot_id, 'session', row_id, null, null);
                created := created + 1;
            exception when others then
                null;
            end;
        end loop;

        for row_id in
            select p.id from public.monthly_pass_payments p
             where p.lot_id = settings.lot_id
               and p.status = 'paid'
               and coalesce(p.amount, 0) > 0
               and p.paid_at is not null
               and p.paid_at >= settings.started_at
               and p.paid_at <= now() - interval '10 minutes'
               and not exists (
                   select 1 from public.fiscal_documents d
                    where d.source_kind = 'pass_payment' and d.source_id = p.id
                      and d.doc_type in ('pos', 'invoice'))
             order by p.id
        loop
            begin
                perform public.fiscal_create_document(
                    settings.lot_id, 'pass_payment', row_id, null, null);
                created := created + 1;
            exception when others then
                null;
            end;
        end loop;
    end loop;

    -- Warn before the authorization runs out (once per resolution, day and admin).
    for settings in
        select * from public.fiscal_settings fs where fs.mode <> 'off'
    loop
        select coalesce(business_timezone, 'America/Bogota') into tz
          from public.parking_settings where lot_id = settings.lot_id;
        tz := coalesce(tz, 'America/Bogota');
        today := (now() at time zone tz)::date;
        for resolution in
            select * from public.fiscal_resolutions r
             where r.lot_id = settings.lot_id and r.active
        loop
            remaining := resolution.range_to - resolution.next_number + 1;
            if remaining < 50 or resolution.valid_to - today <= 30 then
                perform public.fiscal_notify_admins(
                    settings.lot_id,
                    'fiscal_resolution_low',
                    'Resolución de numeración por agotarse',
                    'La resolución ' || resolution.resolution_number
                        || ' de ' || resolution.doc_type
                        || ' tiene ' || greatest(remaining, 0) || ' números.',
                    jsonb_build_object(
                        'resolution_id', resolution.id,
                        'doc_type', resolution.doc_type,
                        'remaining', greatest(remaining, 0),
                        'valid_to', resolution.valid_to
                    ),
                    'fiscal_res:' || resolution.id || ':' || today
                );
            end if;
        end loop;
    end loop;

    return created;
end;
$$;

revoke all on function public.enqueue_pending_fiscal_documents()
    from public, anon, authenticated;
grant execute on function public.enqueue_pending_fiscal_documents() to service_role;

create or replace function public.device_ingest_lpr_read(
    p_device_id integer,
    p_client_ref uuid,
    p_plate text,
    p_confidence numeric,
    p_captured_at timestamptz,
    p_track_id text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    device public.lot_devices%rowtype;
    config public.lpr_camera_config%rowtype;
    settings public.lpr_settings%rowtype;
    normalized text := upper(regexp_replace(coalesce(p_plate, ''), '\s', '', 'g'));
    read_row public.lpr_reads%rowtype;
    existing public.lpr_reads%rowtype;
    event public.lpr_events%rowtype;
    vehicle public.vehicles%rowtype;
    open_session public.parking_sessions%rowtype;
    paid_session public.parking_sessions%rowtype;
    has_vehicle boolean := false;
    event_status text;
    event_reason text;
    event_session integer;
    event_vehicle integer;
    has_pass boolean := false;
    lot_today date;
    detail jsonb := '{}'::jsonb;
    votes integer := 0;
    mean_conf numeric := 0;
    acting public.users%rowtype;
    acting_ok boolean := false;
    checkin jsonb;
    previous_sub text;
    previous_claims text;
    previous_headers text;
begin
    perform pg_advisory_xact_lock(hashtext('lpr'), p_device_id);

    select * into device from public.lot_devices d where d.id = p_device_id;
    if not found or not device.enabled or device.kind <> 'camera' then
        raise exception 'InvalidDeviceKindError';
    end if;
    select * into config from public.lpr_camera_config c
     where c.device_id = device.id;
    if not found then
        raise exception 'LprDirectionNotSetError';
    end if;
    if normalized !~ '^[A-Z0-9]{4,10}$' then
        raise exception 'InvalidPlateError';
    end if;
    if p_confidence is null or p_confidence <= 0 or p_confidence > 1 then
        raise exception 'InvalidConfidenceError';
    end if;
    if p_captured_at is null
       or p_captured_at > now() + public.max_client_clock_skew() then
        raise exception 'InvalidReadTimeError';
    end if;

    -- Idempotent retry: the same client_ref returns the stored outcome.
    select * into existing from public.lpr_reads r
     where r.device_id = device.id and r.client_ref = p_client_ref;
    if found then
        if existing.event_id is not null then
            select * into event from public.lpr_events e
             where e.id = existing.event_id;
            return jsonb_build_object(
                'read_id', existing.id,
                'outcome', 'replayed',
                'event', public.lpr_event_json(event),
                'snapshot_wanted', event.snapshot_path is null
            );
        end if;
        return jsonb_build_object(
            'read_id', existing.id,
            'outcome', 'replayed',
            'event', null,
            'snapshot_wanted', false
        );
    end if;

    settings := public.lpr_effective_settings(device.lot_id);

    insert into public.lpr_reads (
        lot_id, device_id, client_ref, direction, plate, confidence,
        captured_at, track_id, outcome
    ) values (
        device.lot_id, device.id, p_client_ref, config.direction, normalized,
        p_confidence, p_captured_at, left(btrim(coalesce(p_track_id, '')), 40),
        'recorded'
    ) returning * into read_row;

    -- A read that arrives late is stored as a fact but never votes.
    if p_captured_at < now() - interval '15 minutes' then
        update public.lpr_reads set outcome = 'stale' where id = read_row.id;
        return jsonb_build_object('read_id', read_row.id, 'outcome', 'stale',
                                  'event', null, 'snapshot_wanted', false);
    end if;

    if p_confidence < settings.min_confidence then
        update public.lpr_reads
           set outcome = 'ignored_low_confidence'
         where id = read_row.id;
        return jsonb_build_object('read_id', read_row.id,
                                  'outcome', 'ignored_low_confidence',
                                  'event', null, 'snapshot_wanted', false);
    end if;

    -- Debounce: a car sitting in front of the camera produces one event.
    select * into event from public.lpr_events e
     where e.lot_id = device.lot_id
       and e.direction = config.direction
       and e.plate = normalized
       and e.created_at >= now() - make_interval(secs => settings.cooldown_seconds)
     order by e.created_at desc, e.id desc
     limit 1;
    if found then
        update public.lpr_reads
           set outcome = 'debounced', event_id = event.id
         where id = read_row.id;
        return jsonb_build_object(
            'read_id', read_row.id,
            'outcome', 'debounced',
            'event', public.lpr_event_json(event),
            'snapshot_wanted', event.snapshot_path is null
        );
    end if;

    -- Votes: unattached, confident reads of this camera inside the window.
    select count(*), coalesce(avg(confidence), 0)
      into votes, mean_conf
      from public.lpr_reads r
     where r.device_id = device.id
       and r.plate = normalized
       and r.event_id is null
       and r.confidence >= settings.min_confidence
       and r.captured_at between
           p_captured_at - make_interval(secs => settings.vote_window_seconds)
           and p_captured_at;
    if votes < settings.min_votes then
        return jsonb_build_object('read_id', read_row.id, 'outcome', 'recorded',
                                  'event', null, 'snapshot_wanted', false);
    end if;

    select * into vehicle from public.vehicles v where v.plate = normalized;
    has_vehicle := found;
    if has_vehicle then
        select (now() at time zone coalesce(ps.business_timezone, 'America/Bogota'))::date
          into lot_today
          from public.parking_settings ps where ps.lot_id = device.lot_id;
        lot_today := coalesce(lot_today, (now() at time zone 'America/Bogota')::date);
        has_pass := exists (
            select 1 from public.monthly_passes mp
             where mp.vehicle_id = vehicle.id
               and mp.lot_id = device.lot_id
               and mp.active
               and mp.start_date <= lot_today
               and mp.end_date >= lot_today
        );
    end if;

    if config.direction = 'entry' then
        if has_vehicle and vehicle.is_blacklisted then
            event_status := 'blocked';
            event_reason := 'blacklisted';
        elsif has_vehicle and exists (
            select 1 from public.parking_sessions s
             where s.vehicle_id = vehicle.id and s.status = 'open'
        ) then
            event_status := 'pending';
            event_reason := 'duplicate_session';
        elsif settings.mode = 'assist' then
            event_status := 'pending';
            event_reason := 'assist_mode';
        elsif mean_conf < settings.auto_confidence then
            event_status := 'pending';
            event_reason := 'low_confidence';
        elsif not has_vehicle and settings.default_category_id is null then
            event_status := 'pending';
            event_reason := 'unknown_plate';
        else
            if settings.acting_user_id is not null then
                select * into acting from public.users u
                 where u.id = settings.acting_user_id and u.is_active
                   and exists (
                       select 1 from public.lot_members lm
                        where lm.lot_id = device.lot_id
                          and lm.user_id = u.id
                          and lm.role in ('operator', 'admin')
                   );
                acting_ok := found and acting.auth_user_id is not null;
            end if;
            if not acting_ok then
                event_status := 'pending';
                event_reason := 'no_system_operator';
            else
                previous_sub := current_setting('request.jwt.claim.sub', true);
                previous_claims := current_setting('request.jwt.claims', true);
                previous_headers := current_setting('request.headers', true);
                begin
                    perform set_config('request.jwt.claim.sub',
                        acting.auth_user_id::text, true);
                    perform set_config('request.jwt.claims',
                        json_build_object('sub', acting.auth_user_id,
                                          'role', 'authenticated')::text, true);
                    perform set_config('request.headers',
                        json_build_object('x-lot-id', device.lot_id)::text, true);
                    checkin := public.check_in(
                        p_plate => normalized,
                        p_category_id => case when has_vehicle then null
                                              else settings.default_category_id end,
                        p_client_entry_time => p_captured_at,
                        p_lot_id => device.lot_id,
                        p_idempotency_key => 'lpr-read:' || p_client_ref::text
                    );
                    event_status := 'done';
                    event_reason := null;
                    event_session := (checkin ->> 'id')::integer;
                    event_vehicle := (checkin ->> 'vehicle_id')::integer;
                exception when others then
                    if sqlerrm like '%ParkingFullError%'
                       or sqlerrm like '%CategoryFullError%' then
                        event_status := 'pending';
                        event_reason := 'lot_full';
                    else
                        event_status := 'pending';
                        event_reason := 'error';
                        detail := jsonb_build_object('error', sqlerrm);
                    end if;
                end;
                perform set_config('request.jwt.claim.sub',
                    coalesce(previous_sub, ''), true);
                perform set_config('request.jwt.claims',
                    coalesce(previous_claims, ''), true);
                perform set_config('request.headers',
                    coalesce(previous_headers, ''), true);
            end if;
        end if;
    else
        if has_vehicle and vehicle.is_blacklisted then
            event_status := 'blocked';
            event_reason := 'blacklisted';
        else
            if has_vehicle then
                select * into open_session from public.parking_sessions s
                 where s.vehicle_id = vehicle.id
                   and s.lot_id = device.lot_id
                   and s.status = 'open'
                 order by s.entry_time desc
                 limit 1;
            end if;
            if open_session.id is not null then
                event_status := 'pending';
                event_reason := 'exit_unpaid';
                event_session := open_session.id;
            else
                if has_vehicle then
                    select * into paid_session from public.parking_sessions s
                     where s.vehicle_id = vehicle.id
                       and s.lot_id = device.lot_id
                       and s.status = 'closed'
                       and s.exit_time >= now() - make_interval(
                           mins => settings.exit_paid_window_minutes)
                     order by s.exit_time desc
                     limit 1;
                end if;
                if paid_session.id is not null then
                    event_status := 'done';
                    event_reason := 'exit_paid';
                    event_session := paid_session.id;
                else
                    event_status := 'pending';
                    event_reason := 'no_open_session';
                end if;
            end if;
        end if;
    end if;

    insert into public.lpr_events (
        lot_id, device_id, direction, plate, confidence, votes, status,
        reason, session_id, vehicle_id, has_pass, detail
    ) values (
        device.lot_id, device.id, config.direction, normalized, mean_conf,
        votes, event_status, event_reason, event_session, event_vehicle,
        has_pass, detail
    ) returning * into event;

    update public.lpr_reads
       set event_id = event.id, outcome = 'decided'
     where device_id = device.id
       and plate = normalized
       and event_id is null
       and confidence >= settings.min_confidence
       and captured_at between
           p_captured_at - make_interval(secs => settings.vote_window_seconds)
           and p_captured_at;

    if event.status in ('pending', 'blocked') then
        perform public.lpr_notify(event.id);
    end if;

    return jsonb_build_object(
        'read_id', read_row.id,
        'outcome', 'decided',
        'event', public.lpr_event_json(event),
        'snapshot_wanted', true
    );
end;
$$;

revoke all on function public.device_ingest_lpr_read(integer, uuid, text, numeric, timestamptz, text)
    from public, anon, authenticated;
grant execute on function public.device_ingest_lpr_read(integer, uuid, text, numeric, timestamptz, text)
    to service_role;

create or replace function public.resolve_lot(p_lot_id integer)
returns integer
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    uid integer := public.current_app_user_id();
begin
    if p_lot_id is null then
        return public.current_lot_id();
    end if;
    if uid is null then
        raise exception 'InvalidTokenError';
    end if;
    if not (
        exists (
            select 1 from public.lot_members lm
             where lm.user_id = uid and lm.lot_id = p_lot_id
        )
        or (
            public.is_platform_admin()
            and exists (select 1 from public.parking_lots l where l.id = p_lot_id)
        )
    ) then
        raise exception 'LotRequiredError';
    end if;
    return p_lot_id;
end;
$$;

revoke all on function public.resolve_lot(integer) from public, anon;
grant execute on function public.resolve_lot(integer) to authenticated, service_role;

-- Capacity for a caller who must not learn about a plate. `*` can never be a
-- stored plate, so reservation_capacity_check only answers about space, and
-- its capacity rules and locks stay in one place.
create or replace function public.public_capacity_check(
    p_lot integer,
    p_category_id integer
)
returns void
language sql
security definer
set search_path = public
as $$
    select public.reservation_capacity_check(p_lot, p_category_id, '*');
$$;

revoke all on function public.public_capacity_check(integer, integer)
    from public, anon, authenticated;
grant execute on function public.public_capacity_check(integer, integer) to service_role;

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

    perform public.public_capacity_check(p_lot_id, p_category_id);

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
        perform public.public_capacity_check(p_lot_id, p_category_id);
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

revoke all on function public.public_join_waitlist_verified(
    integer, text, integer, timestamp with time zone, integer, text, text
) from public, anon, authenticated;
grant execute on function public.public_join_waitlist_verified(
    integer, text, integer, timestamp with time zone, integer, text, text
) to service_role;
