-- Devices: endless log lines, a firmware loop and false sensor alerts.
--
-- * Every rejected request wrote a `device_events` row, with no limit and 180
--   days of retention: a disabled camera that keeps trying fills the table. Now
--   one row per device, error and 10 minutes (like `auth_failed`).
-- * `device_firmware_manifest` skipped the current version before it picked the
--   newest, so an updated device was offered the previous one, and then the new
--   one again. It now answers nothing when the device has the newest.
-- * `evaluate_bay_mismatches` (0198) alerted every day about the sensors of a
--   hub that an admin disabled.
--
-- Data: none. Locks: none on tables, only functions are replaced. Bodies: 0136
-- and 0198. Same signatures and grants.

create or replace function public.device_log_rejection(
    p_device public.lot_devices, p_error text)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
    if exists (
        select 1 from public.device_events e
         where e.device_id = p_device.id
           and e.created_at > now() - interval '10 minutes'
           and e.event = 'request_rejected'
           and e.detail ->> 'error' = p_error
    ) then
        return;
    end if;
    perform public.device_event(p_device.lot_id, p_device.id, p_device.name,
        'request_rejected', null, jsonb_build_object('error', p_error));
end;
$$;

revoke all on function public.device_log_rejection(public.lot_devices, text)
    from public, anon, authenticated;

create or replace function public.device_accept_request(p_device_id integer, p_seq bigint, p_sent_at timestamptz, p_firmware text default null)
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
        perform public.device_log_rejection(device, 'DeviceDisabledError');
        return jsonb_build_object('ok', false, 'error', 'DeviceDisabledError',
                                  'server_time', now_time);
    end if;
    if p_sent_at is null
       or abs(extract(epoch from now_time - p_sent_at))
          > extract(epoch from public.max_client_clock_skew()) then
        perform public.device_log_rejection(device, 'DeviceClockSkewError');
        return jsonb_build_object('ok', false, 'error', 'DeviceClockSkewError',
                                  'server_time', now_time);
    end if;
    if p_seq is null or p_seq <= device.last_seq then
        perform public.device_log_rejection(device, 'DeviceReplayError');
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

create or replace function public.device_firmware_manifest(p_device_id integer, p_current text default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    device public.lot_devices%rowtype;
    firmware public.device_firmware%rowtype;
begin
    select * into device from public.lot_devices d where d.id = p_device_id;
    if not found then
        raise exception 'InvalidDeviceKindError';
    end if;
    select * into firmware from public.device_firmware f
     where f.kind = device.kind and f.released
     order by f.secure_version desc, f.created_at desc
     limit 1;
    -- The newest one or nothing: never an older one, nor a lower secure version.
    if not found or firmware.version = p_current or exists (
        select 1 from public.device_firmware c
         where c.kind = device.kind and c.version = p_current
           and c.secure_version > firmware.secure_version
    ) then
        return null;
    end if;
    return jsonb_build_object(
        'version', firmware.version,
        'sha256', firmware.sha256,
        'size_bytes', firmware.size_bytes,
        'secure_version', firmware.secure_version,
        'storage_path', firmware.storage_path
    );
end;
$$;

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
            if health in ('stale', 'fault', 'flapping') and hub_status = 'online' then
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
