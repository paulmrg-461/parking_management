-- Alerts of devices and bay sensors that nobody received.
--
-- * The dedupe key of `device_offline` and `device_online` was the device
--   alone, so only the first outage alerted: later ones were dropped in silence
--   until the retention deleted the old notice (90 days read, a year unread).
--   The key now carries the outage: last contact, or the time it was flagged.
-- * `evaluate_bay_mismatches` skipped an unhealthy sensor before the lines that
--   notify it, so `bay_sensor_unhealthy` (one per sensor and day for the lot
--   admins, docs/bay-sensors.md) was never sent.
--
-- Data and locks: none. Bodies: 0129 and 0140. Same signatures and grants.

create or replace function public.notify_offline_devices()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
    device public.lot_devices%rowtype;
    minutes integer;
    flagged integer := 0;
begin
    for device in
        select d.* from public.lot_devices d
          join public.parking_settings ps on ps.lot_id = d.lot_id
         where d.enabled
           and d.last_seen_at is not null
           and d.offline_notified_at is null
           and d.last_seen_at < now() - make_interval(mins => ps.device_offline_minutes)
    loop
        select ps.device_offline_minutes into minutes
          from public.parking_settings ps where ps.lot_id = device.lot_id;
        insert into public.notifications (
            user_id, type, title, body, data, dedupe_key, lot_id
        )
        select u.id, 'device_offline', 'Dispositivo sin conexión',
               device.name || ' dejó de responder.',
               jsonb_build_object(
                   'device_id', device.id, 'device_name', device.name,
                   'last_seen_at', device.last_seen_at),
               'device_offline:' || device.id || ':'
                   || extract(epoch from device.last_seen_at)::bigint || ':user:' || u.id, device.lot_id
          from public.lot_members lm
          join public.users u on u.id = lm.user_id
         where lm.lot_id = device.lot_id and lm.role = 'admin' and u.is_active
        on conflict (dedupe_key) do nothing;
        update public.lot_devices set offline_notified_at = now()
         where id = device.id;
        perform public.device_event(device.lot_id, device.id, device.name,
            'offline', null, jsonb_build_object('last_seen_at', device.last_seen_at));
        flagged := flagged + 1;
    end loop;
    return flagged;
end;
$$;

revoke all on function public.notify_offline_devices() from public, anon, authenticated;
grant execute on function public.notify_offline_devices() to service_role;

create or replace function public.device_accept_request(
    p_device_id integer,
    p_seq bigint,
    p_sent_at timestamp with time zone,
    p_firmware text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    device public.lot_devices%rowtype;
    minutes integer;
    now_time timestamptz := now();
    window_start timestamptz;
    retry integer;
    admins integer;
begin
    select * into device from public.lot_devices d
     where d.id = p_device_id for update;
    if not found then
        return jsonb_build_object('ok', false, 'error', 'DeviceUnauthorizedError',
                                  'server_time', now_time);
    end if;
    select coalesce(device_offline_minutes, 5) into minutes
      from public.parking_settings where lot_id = device.lot_id;
    minutes := coalesce(minutes, 5);

    if not device.enabled then
        perform public.device_event(device.lot_id, device.id, device.name,
            'request_rejected', null, jsonb_build_object('error', 'DeviceDisabledError'));
        return jsonb_build_object('ok', false, 'error', 'DeviceDisabledError',
                                  'server_time', now_time);
    end if;
    if p_sent_at is null
       or abs(extract(epoch from now_time - p_sent_at))
          > extract(epoch from public.max_client_clock_skew()) then
        perform public.device_event(device.lot_id, device.id, device.name,
            'request_rejected', null, jsonb_build_object('error', 'DeviceClockSkewError'));
        return jsonb_build_object('ok', false, 'error', 'DeviceClockSkewError',
                                  'server_time', now_time);
    end if;
    if p_seq is null or p_seq <= device.last_seq then
        perform public.device_event(device.lot_id, device.id, device.name,
            'request_rejected', null, jsonb_build_object('error', 'DeviceReplayError'));
        return jsonb_build_object('ok', false, 'error', 'DeviceReplayError',
                                  'last_seq', device.last_seq, 'server_time', now_time);
    end if;

    window_start := device.rate_window_start;
    if now_time - window_start >= interval '1 minute' then
        window_start := now_time;
        device.rate_window_count := 0;
    end if;
    if device.rate_window_count >= device.rate_per_minute then
        retry := greatest(
            ceil(extract(epoch from window_start + interval '1 minute' - now_time))::integer,
            1);
        return jsonb_build_object('ok', false, 'error', 'DeviceRateLimitedError',
                                  'retry_after_s', retry, 'server_time', now_time);
    end if;

    if device.offline_notified_at is not null then
        perform public.device_event(device.lot_id, device.id, device.name,
            'online', null);
        insert into public.notifications (
            user_id, type, title, body, data, dedupe_key, lot_id
        )
        select u.id, 'device_online', 'Dispositivo en línea',
               device.name || ' volvió a conectarse.',
               jsonb_build_object('device_id', device.id, 'device_name', device.name),
               'device_online:' || device.id || ':'
                   || extract(epoch from device.offline_notified_at)::bigint || ':user:' || u.id, device.lot_id
          from public.lot_members lm
          join public.users u on u.id = lm.user_id
         where lm.lot_id = device.lot_id and lm.role = 'admin' and u.is_active
        on conflict (dedupe_key) do nothing;
    end if;

    update public.lot_devices
       set last_seen_at = now_time,
           last_seq = p_seq,
           firmware_version = coalesce(
               nullif(left(btrim(p_firmware), 40), ''), firmware_version),
           rate_window_start = window_start,
           rate_window_count = device.rate_window_count + 1,
           offline_notified_at = null
     where id = device.id;

    return jsonb_build_object(
        'ok', true,
        'device_id', device.id,
        'lot_id', device.lot_id,
        'kind', device.kind,
        'name', device.name,
        'server_time', now_time
    );
end;
$$;

revoke all on function public.device_accept_request(integer, bigint, timestamptz, text)
    from public, anon, authenticated;
grant execute on function public.device_accept_request(integer, bigint, timestamptz, text)
    to service_role;

create or replace function public.evaluate_bay_mismatches()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
    lot integer;
    settings public.bay_sensor_settings%rowtype;
    sensor public.bay_sensors%rowtype;
    spot public.parking_spots%rowtype;
    open_session public.parking_sessions%rowtype;
    hub public.lot_devices%rowtype;
    minutes integer;
    hub_status text;
    eff text;
    health text;
    stable_for interval;
    grace interval;
    opened integer := 0;
begin
    for lot in
        select distinct s.lot_id from public.bay_sensors s order by 1
    loop
        perform pg_advisory_xact_lock(hashtext('bay_eval'), lot);
        settings := public.bay_sensor_effective_settings(lot);
        grace := make_interval(mins => settings.mismatch_grace_minutes);

        -- A sensor that stopped being reliable cannot keep raising alerts.
        update public.bay_mismatches m
           set status = 'resolved',
               resolved_reason = 'sensor_unreliable',
               resolved_at = now()
          from public.bay_sensors s
         where m.status = 'open'
           and m.sensor_id = s.id
           and s.lot_id = lot
           and public.bay_health(s, settings) <> 'ok';

        for sensor in
            select * from public.bay_sensors s
             where s.lot_id = lot and s.spot_id is not null
             order by s.id
        loop
            health := public.bay_health(sensor, settings);

            select * into hub from public.lot_devices d
             where d.id = sensor.hub_device_id;
            select coalesce(device_offline_minutes, 5) into minutes
              from public.parking_settings where lot_id = lot;
            hub_status := public.device_status(
                hub.enabled, hub.last_seen_at, coalesce(minutes, 5));
            if health in ('stale', 'fault', 'flapping') and hub_status <> 'offline' then
                perform public.bay_notify(
                    lot,
                    'bay_sensor_unhealthy',
                    'Sensor de cupo con problemas',
                    coalesce(hub.name, 'Hub') || ' canal ' || sensor.channel
                        || ': ' || health,
                    jsonb_build_object(
                        'sensor_id', sensor.id,
                        'health', health
                    ),
                    'bay_sensor_unhealthy:' || sensor.id || ':'
                        || to_char(now(), 'YYYYMMDD'),
                    true
                );
            end if;

            -- Only a reliable sensor is compared with the sessions.
            continue when health <> 'ok';

            eff := public.bay_effective_state(
                sensor, settings.debounce_seconds, settings.stale_minutes);
            stable_for := case
                when eff = coalesce(sensor.reported_state, '')
                    then now() - coalesce(sensor.reported_since, now())
                else interval '0'
            end;
            select * into spot from public.parking_spots p where p.id = sensor.spot_id;
            select * into open_session from public.parking_sessions s
             where s.lot_id = lot and s.spot_id = spot.id and s.status = 'open'
             order by s.entry_time limit 1;

            if public.bay_sync_mismatch(
                lot, spot.id, sensor.id, null,
                'occupied_unassigned',
                eff = 'occupied' and spot.status = 'active'
                    and open_session.id is null and stable_for >= grace,
                settings.cooldown_minutes) then
                opened := opened + 1;
            end if;
            if public.bay_sync_mismatch(
                lot, spot.id, sensor.id, open_session.id,
                'assigned_empty',
                eff = 'free' and open_session.id is not null
                    and open_session.entry_time <= now() - grace
                    and stable_for >= grace,
                settings.cooldown_minutes) then
                opened := opened + 1;
            end if;
            if public.bay_sync_mismatch(
                lot, spot.id, sensor.id, null,
                'occupied_out_of_service',
                eff = 'occupied' and spot.status = 'out_of_service'
                    and stable_for >= grace,
                settings.cooldown_minutes) then
                opened := opened + 1;
            end if;
        end loop;
    end loop;
    return opened;
end;
$$;
revoke all on function public.evaluate_bay_mismatches() from public, anon, authenticated;
grant execute on function public.evaluate_bay_mismatches() to service_role;
