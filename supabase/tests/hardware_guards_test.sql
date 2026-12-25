-- Barrier, LPR and device guards (0203, 0204). Own transaction and fixtures.
begin;

insert into auth.users (id, email, raw_app_meta_data) values
    ('00000000-0000-0000-0000-00000000ee01', 'hw-admin@parking.local', '{"role": "operator"}'),
    ('00000000-0000-0000-0000-00000000ee02', 'hw-ana@parking.local', '{"role": "operator"}'),
    ('00000000-0000-0000-0000-00000000ee03', 'hw-beto@parking.local', '{"role": "operator"}');

create function pg_temp.uid(p_who text) returns integer language sql as $$
    select id from public.users where username = 'hw-' || p_who
$$;
create function pg_temp.lot() returns integer language sql as $$
    select id from public.parking_lots where code = 'HW1'
$$;
create function pg_temp.act(p_who text) returns void language plpgsql as $$
begin
    perform set_config('request.jwt.claim.sub',
        (select auth_user_id::text from public.users where username = 'hw-' || p_who), true);
    perform set_config('request.headers',
        jsonb_build_object('x-lot-id', pg_temp.lot())::text, true);
end $$;
create function pg_temp.eq(p_label text, p_actual anyelement, p_expected anyelement)
returns void language plpgsql as $$
begin
    if p_actual is distinct from p_expected then
        raise exception 'hardware: %: expected %, got %', p_label, p_expected, p_actual;
    end if;
end $$;
create function pg_temp.dev(p_name text) returns integer language sql as $$
    select id from public.lot_devices where lot_id = pg_temp.lot() and name = p_name
$$;

do $$
declare
    category integer;
begin
    insert into public.parking_lots (code, name) values ('HW1', 'Hardware 1');
    insert into public.parking_settings (lot_id, name) values (pg_temp.lot(), 'Hardware 1')
    on conflict (lot_id) do nothing;
    delete from public.lot_members where user_id in (
        select id from public.users where username like 'hw-%');
    insert into public.lot_members (lot_id, user_id, role) values
        (pg_temp.lot(), pg_temp.uid('admin'), 'admin'),
        (pg_temp.lot(), pg_temp.uid('ana'), 'operator'),
        (pg_temp.lot(), pg_temp.uid('beto'), 'operator');
    insert into public.categories (name, lot_id) values ('hw-car', pg_temp.lot())
    returning id into category;
    insert into public.tariffs (category_id, lot_id, type, amount)
    values (category, pg_temp.lot(), 'hourly', 5000);
    insert into public.vehicles (plate, category_id)
    select 'HWG' || n, category from generate_series(100, 130) n;

    perform pg_temp.act('admin');
    perform public.register_lot_device('camera', 'cam-in');
    perform public.register_lot_device('camera', 'cam-out');
    perform public.register_lot_device('barrier', 'bar-in');
    perform public.register_lot_device('barrier', 'bar-out');
    perform public.register_lot_device('sensor_hub', 'hub');
    update public.lot_devices set last_seen_at = now() where lot_id = pg_temp.lot();
    perform public.set_lpr_camera_direction(pg_temp.dev('cam-in'), 'entry');
    perform public.set_lpr_camera_direction(pg_temp.dev('cam-out'), 'exit');
    perform public.set_barrier_config(p_device_id => pg_temp.dev('bar-in'),
        p_direction => 'entry', p_camera_device_id => pg_temp.dev('cam-in'),
        p_open_on_checkin => 'lpr_only', p_open_for_pass_entry => true);
    perform public.set_barrier_config(p_device_id => pg_temp.dev('bar-out'),
        p_direction => 'exit', p_camera_device_id => pg_temp.dev('cam-out'),
        p_open_on_paid_exit => 'lpr_only');
    perform public.set_lpr_settings(p_mode => 'assist', p_min_votes => 1);
end $$;

create function pg_temp.reset() returns void language sql as $$
    delete from public.barrier_commands where lot_id = pg_temp.lot()
$$;
create function pg_temp.opens(p_device text) returns integer language sql as $$
    select count(*)::integer from public.barrier_commands
     where device_id = pg_temp.dev(p_device) and status in ('queued', 'delivered', 'executed')
$$;
-- The barrier opened and answered: the next opening would be a new one.
create function pg_temp.executed() returns void language sql as $$
    update public.barrier_commands set status = 'executed', acked_at = now()
     where lot_id = pg_temp.lot() and status in ('queued', 'delivered')
$$;
create function pg_temp.pass_for(p_plate text) returns void language sql as $$
    insert into public.monthly_passes (vehicle_id, lot_id, start_date, end_date, amount, active)
    select id, pg_temp.lot(), current_date - 5, current_date + 5, 1000, true
      from public.vehicles where plate = p_plate
$$;
create function pg_temp.read(
    p_camera text, p_plate text, p_age interval default '0 seconds', p_confidence numeric default 0.98
) returns jsonb language sql as $$
    select public.device_ingest_lpr_read(
        pg_temp.dev(p_camera), gen_random_uuid(), p_plate, p_confidence, now() - p_age)
$$;
create function pg_temp.stay(p_plate text, p_entry timestamptz default now()) returns integer
language sql as $$
    insert into public.parking_sessions (vehicle_id, operator_id, lot_id, entry_time, status, category_id)
    select id, pg_temp.uid('ana'), pg_temp.lot(), p_entry, 'open', category_id
      from public.vehicles where plate = p_plate
    returning id
$$;

-- An overdue command nobody expired yet must not swallow the next opening.
do $$
begin
    perform pg_temp.reset();
    insert into public.barrier_commands (lot_id, device_id, device_name, source, issued_at, expires_at)
    values (pg_temp.lot(), pg_temp.dev('bar-out'), 'bar-out', 'paid_exit',
            now() - interval '40 seconds', now() - interval '10 seconds');
    perform public.barrier_issue_command(pg_temp.lot(), pg_temp.dev('bar-out'), 'paid_exit');
    perform pg_temp.eq('a fresh command after an overdue one', (
        select count(*)::integer from public.barrier_commands
         where device_id = pg_temp.dev('bar-out') and status = 'queued' and expires_at > now()), 1);
    perform pg_temp.eq('the overdue one alerts', (
        select count(*)::integer > 0 from public.notifications
         where lot_id = pg_temp.lot() and type = 'barrier_command_failed'), true);
end $$;

-- The firmware refuses a command that is not signed in a later second.
do $$
begin
    perform pg_temp.reset();
    for i in 1 .. 3 loop
        perform public.barrier_issue_command(pg_temp.lot(), pg_temp.dev('bar-in'), 'checkin');
        perform pg_temp.executed();
    end loop;
    perform pg_temp.eq('one second per command', (
        select count(distinct floor(extract(epoch from issued_at)))::integer
          from public.barrier_commands where device_id = pg_temp.dev('bar-in')), 3);
end $$;

-- A pass opened for the car: confirming its read later opens nothing.
do $$
declare
    event_id bigint;
begin
    perform pg_temp.act('ana');
    perform pg_temp.reset();
    perform pg_temp.pass_for('HWG100');
    event_id := (pg_temp.read('cam-in', 'HWG100') -> 'event' ->> 'id')::bigint;
    perform pg_temp.eq('the pass opens', pg_temp.opens('bar-in'), 1);
    perform pg_temp.executed();
    perform public.confirm_lpr_entry(event_id);
    perform pg_temp.eq('confirming does not open again', pg_temp.opens('bar-in'), 1);
end $$;

-- The same with the rule that opens for every check-in.
do $$
declare
    event_id bigint;
begin
    perform pg_temp.act('admin');
    perform public.set_barrier_config(p_device_id => pg_temp.dev('bar-in'), p_open_on_checkin => 'always');
    perform pg_temp.act('ana');
    perform pg_temp.reset();
    perform pg_temp.pass_for('HWG101');
    event_id := (pg_temp.read('cam-in', 'HWG101') -> 'event' ->> 'id')::bigint;
    perform pg_temp.executed();
    perform public.confirm_lpr_entry(event_id);
    perform pg_temp.eq('always: confirming does not open again', pg_temp.opens('bar-in'), 1);
end $$;

-- An offline check-in or check-out that syncs hours later opens nothing.
do $$
declare
    session_id integer;
begin
    perform pg_temp.act('admin');
    perform public.set_barrier_config(p_device_id => pg_temp.dev('bar-in'), p_open_on_checkin => 'always');
    perform public.set_barrier_config(p_device_id => pg_temp.dev('bar-out'), p_open_on_paid_exit => 'always');
    perform pg_temp.reset();
    session_id := pg_temp.stay('HWG102', now() - interval '3 hours');
    perform pg_temp.eq('a late check-in', pg_temp.opens('bar-in'), 0);
    update public.parking_sessions set status = 'closed', exit_time = now() - interval '2 hours'
     where id = session_id;
    perform pg_temp.eq('a late check-out', pg_temp.opens('bar-out'), 0);
    -- The usual delay of a slow network still opens.
    session_id := pg_temp.stay('HWG103', now() - interval '3 minutes');
    perform pg_temp.eq('a recent check-in', pg_temp.opens('bar-in'), 1);
    update public.parking_sessions set status = 'closed', exit_time = now() where id = session_id;
    perform pg_temp.eq('a recent check-out', pg_temp.opens('bar-out'), 1);
    -- A car read at the exit now is there, whatever the time of its charge.
    perform pg_temp.reset();
    session_id := pg_temp.stay('HWG104', now() - interval '3 hours');
    perform pg_temp.read('cam-out', 'HWG104');
    update public.parking_sessions set status = 'closed', exit_time = now() - interval '1 hour'
     where id = session_id;
    perform pg_temp.eq('a waiting car', pg_temp.opens('bar-out'), 1);
    perform public.set_barrier_config(p_device_id => pg_temp.dev('bar-in'), p_open_on_checkin => 'lpr_only');
    perform public.set_barrier_config(p_device_id => pg_temp.dev('bar-out'), p_open_on_paid_exit => 'lpr_only');
end $$;

-- A lost answer: the operator confirms the same read again.
do $$
declare
    event_id bigint;
begin
    perform pg_temp.act('ana');
    perform pg_temp.reset();
    event_id := (pg_temp.read('cam-in', 'HWG105') -> 'event' ->> 'id')::bigint;
    perform public.confirm_lpr_entry(event_id);
    perform pg_temp.eq('the first confirmation opens', pg_temp.opens('bar-in'), 1);
    perform pg_temp.executed();
    perform public.confirm_lpr_entry(event_id);
    perform pg_temp.eq('the retry does not', pg_temp.opens('bar-in'), 1);

    -- Another operator with an old screen cannot open a second stay from it.
    perform pg_temp.act('beto');
    begin
        perform public.confirm_lpr_entry(event_id, 'HWG106');
        raise exception 'hardware: a confirmed read opened a second stay';
    exception when others then
        if sqlerrm <> 'LprEventResolvedError' then raise; end if;
    end;
    perform pg_temp.eq('one stay per read', (
        select count(*)::integer from public.parking_sessions s
          join public.vehicles v on v.id = s.vehicle_id
         where v.plate = 'HWG106'), 0);
end $$;

-- Reads that waited in the outbox of the camera: the car is gone.
do $$
declare
    session_id integer;
begin
    perform pg_temp.act('ana');
    perform pg_temp.reset();
    perform pg_temp.pass_for('HWG107');
    perform pg_temp.read('cam-in', 'HWG107', '25 seconds');
    perform pg_temp.eq('an old pass read', pg_temp.opens('bar-in'), 0);

    session_id := pg_temp.stay('HWG108', now() - interval '1 hour');
    update public.parking_sessions set status = 'closed', exit_time = now() - interval '9 minutes'
     where id = session_id;
    perform pg_temp.read('cam-out', 'HWG108', '8 minutes');
    perform pg_temp.eq('an old paid exit read', pg_temp.opens('bar-out'), 0);
    perform pg_temp.eq('it stays in the history', (
        select count(*)::integer from public.barrier_commands
         where device_id = pg_temp.dev('bar-out') and status = 'cancelled'
           and result ->> 'error' = 'late_read'), 1);

    session_id := pg_temp.stay('HWG109', now() - interval '1 hour');
    update public.parking_sessions set status = 'closed', exit_time = now() - interval '5 minutes'
     where id = session_id;
    perform pg_temp.read('cam-out', 'HWG109', '30 seconds');
    perform pg_temp.eq('a slow read still opens', pg_temp.opens('bar-out'), 1);
end $$;

-- The same in automatic mode with the rule that opens for every check-in.
do $$
begin
    perform pg_temp.act('admin');
    perform public.set_barrier_config(p_device_id => pg_temp.dev('bar-in'), p_open_on_checkin => 'always');
    perform public.set_lpr_settings(p_mode => 'auto', p_min_votes => 1,
        p_acting_user_id => pg_temp.uid('ana'));
    perform pg_temp.reset();
    perform pg_temp.eq('auto: a late read still records the stay',
        pg_temp.read('cam-in', 'HWG110', '8 minutes') -> 'event' ->> 'status', 'done');
    perform pg_temp.eq('auto: a late read opens nothing', pg_temp.opens('bar-in'), 0);
    perform pg_temp.read('cam-in', 'HWG111');
    perform pg_temp.eq('auto: a fresh read opens', pg_temp.opens('bar-in'), 1);
    perform public.set_lpr_settings(p_mode => 'assist', p_min_votes => 1);
    perform public.set_barrier_config(p_device_id => pg_temp.dev('bar-in'), p_open_on_checkin => 'lpr_only');
end $$;

-- The newest firmware never gets an older one offered.
do $$
declare
    barrier integer := pg_temp.dev('bar-in');
begin
    insert into public.device_firmware (kind, version, sha256, size_bytes, storage_path, secure_version, released, created_at)
    values ('barrier', '90.0.0', repeat('a', 64), 10, 'b/90.0.0', 90, true, now() - interval '2 days'),
           ('barrier', '90.1.0', repeat('b', 64), 10, 'b/90.1.0', 90, true, now() - interval '1 day');
    perform pg_temp.eq('an old barrier updates',
        public.device_firmware_manifest(barrier, '90.0.0') ->> 'version', '90.1.0');
    perform pg_temp.eq('the newest stays',
        public.device_firmware_manifest(barrier, '90.1.0'), null::jsonb);
end $$;

-- A device that retries all day writes one line per error and window.
do $$
declare
    camera integer := pg_temp.dev('cam-in');
begin
    for i in 1 .. 20 loop
        perform public.device_accept_request(camera, 0, now());
        perform public.device_accept_request(camera, 0, now() - interval '1 hour');
    end loop;
    perform pg_temp.eq('rejections are logged once per error', (
        select count(*)::integer from public.device_events
         where device_id = camera and event = 'request_rejected'), 2);
    perform pg_temp.eq('and still answered',
        public.device_accept_request(camera, 0, now()) ->> 'error', 'DeviceReplayError');
    update public.device_events set created_at = now() - interval '11 minutes' where device_id = camera;
    perform public.device_accept_request(camera, 0, now());
    perform pg_temp.eq('a new window logs again', (
        select count(*)::integer from public.device_events
         where device_id = camera and event = 'request_rejected'), 3);
end $$;

-- A hub that an admin switched off is not a broken sensor.
do $$
declare
    spot integer;
begin
    insert into public.parking_spots (lot_id, group_name, code, grid_row, grid_col)
    values (pg_temp.lot(), 'car', 'HW-1', 0, 0) returning id into spot;
    insert into public.bay_sensors (lot_id, hub_device_id, channel, spot_id, reported_state, reported_since, last_report_at)
    values (pg_temp.lot(), pg_temp.dev('hub'), 1, spot, 'free', now() - interval '3 hours', now() - interval '2 hours');
    update public.lot_devices set enabled = false where id = pg_temp.dev('hub');
    perform public.evaluate_bay_mismatches();
    perform pg_temp.eq('no alert from a disabled hub', (
        select count(*)::integer from public.notifications
         where lot_id = pg_temp.lot() and type = 'bay_sensor_unhealthy'), 0);
    update public.lot_devices set enabled = true where id = pg_temp.dev('hub');
    perform public.evaluate_bay_mismatches();
    perform pg_temp.eq('an alert from a hub in use', (
        select count(*)::integer from public.notifications
         where lot_id = pg_temp.lot() and type = 'bay_sensor_unhealthy'), 1);
end $$;

-- The preview of the purge lists the photos and deletes nothing.
do $$
declare
    before integer;
begin
    insert into public.lpr_events (lot_id, device_id, direction, plate, confidence, votes, status, snapshot_path, created_at)
    values (pg_temp.lot(), pg_temp.dev('cam-in'), 'entry', 'HWG120', 0.9, 1, 'expired', 'lpr/hw/1.jpg', now() - interval '40 days');
    select count(*) into before from public.lpr_events;
    perform pg_temp.eq('the preview lists the photo',
        public.expired_lpr_snapshots(30) ? 'lpr/hw/1.jpg', true);
    perform pg_temp.eq('the preview keeps the events', (select count(*)::integer from public.lpr_events), before);
    perform pg_temp.eq('the purge returns the same photo',
        public.purge_lpr_events(30) ? 'lpr/hw/1.jpg', true);
    perform pg_temp.eq('only the service role previews',
        has_function_privilege('authenticated', 'public.expired_lpr_snapshots(integer)', 'execute')
        or has_function_privilege('anon', 'public.expired_lpr_snapshots(integer)', 'execute'), false);
end $$;

rollback;
