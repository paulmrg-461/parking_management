-- Barrier openings with no car in front, and openings that never happened.
--
-- * A recognised pass opened, and the operator confirming the same read opened
--   again; so did the retry of a confirmation whose answer was lost. One LPR
--   event now opens once.
-- * Late data opened: reads that waited in the outbox of the camera (the "20
--   seconds" rule looked at the time of arrival), and check-ins or check-outs
--   made offline and synced hours later. Limits: 20 s for a pass, 2 minutes for
--   an automatic check-in or a paid exit, 15 minutes for a stay without a read.
--   A skipped read leaves a `cancelled` command with `late_read`.
-- * A command past its time that the job had not expired yet swallowed the next
--   opening, in silence.
-- * Two commands in one second: the firmware refuses the second as a replay.
--   `issued_at` now grows by at least one second per barrier.
-- * `confirm_lpr_entry` did not lock the event, and accepted another plate on a
--   confirmed one: one car, two stays. `device_lpr_attach_snapshot` did not lock
--   it either: a photo that arrived during the confirmation got no evidence row.
-- * New `expired_lpr_snapshots`: what `purge_lpr_events` would return, without
--   deleting. The janitor deletes the files first and the rows after, and its
--   dry run no longer deletes rows.
--
-- Data: none. Locks: none on tables, only functions are replaced. Bodies: 0132,
-- 0134 and 0137. Same signatures and grants.

create or replace function public.barrier_issue_command(p_lot_id integer, p_device_id integer, p_source text, p_reason text default null, p_session_id integer default null, p_lpr_event_id bigint default null, p_requested_by integer default null)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    device public.lot_devices%rowtype;
    config public.barrier_config%rowtype;
    command public.barrier_commands%rowtype;
    minutes integer;
    last_issued timestamptz;
    issued timestamptz;
    status text;
begin
    if p_source not in ('checkin','paid_exit','pass_recognised','manual','online_payment') then
        return null;
    end if;
    select * into device from public.lot_devices d
     where d.id = p_device_id and d.lot_id = p_lot_id and d.kind = 'barrier';
    if not found then
        return null;
    end if;
    select * into config from public.barrier_config c where c.device_id = device.id;
    if not found then
        return null;
    end if;

    -- An overdue command that the job has not expired yet is not an opening.
    perform public.expire_device_barrier_commands(device.id);

    -- One open command per barrier: a second issuer gets the same command.
    select * into command from public.barrier_commands c
     where c.device_id = device.id and c.status in ('queued', 'delivered')
     order by c.issued_at desc
     limit 1;
    if found then
        return public.barrier_command_json(command);
    end if;

    select coalesce(device_offline_minutes, 5) into minutes
      from public.parking_settings where lot_id = p_lot_id;
    status := public.device_status(
        device.enabled, device.last_seen_at, coalesce(minutes, 5));
    if status <> 'online' then
        insert into public.barrier_commands (
            lot_id, device_id, device_name, source, reason, session_id,
            lpr_event_id, requested_by, status, expires_at, result
        ) values (
            p_lot_id, device.id, device.name, p_source, p_reason, p_session_id,
            p_lpr_event_id, p_requested_by, 'expired',
            now() + make_interval(secs => config.command_ttl_seconds),
            jsonb_build_object('error', 'offline')
        ) returning * into command;
        perform public.barrier_notify_failed(command.id);
        return public.barrier_command_json(command);
    end if;

    -- The firmware refuses a command that is not from a later second than the
    -- last one it accepted.
    select c.issued_at into last_issued from public.barrier_commands c
     where c.lot_id = p_lot_id and c.device_id = device.id
       and c.issued_at > now() - interval '1 hour'
     order by c.issued_at desc
     limit 1;
    issued := greatest(now(), date_trunc('second', last_issued) + interval '1 second');

    insert into public.barrier_commands (
        lot_id, device_id, device_name, source, reason, session_id,
        lpr_event_id, requested_by, status, issued_at, expires_at
    ) values (
        p_lot_id, device.id, device.name, p_source, p_reason, p_session_id,
        p_lpr_event_id, p_requested_by, 'queued', issued,
        issued + make_interval(secs => config.command_ttl_seconds)
    ) returning * into command;
    return public.barrier_command_json(command);
end;
$$;

create or replace function public.barrier_on_lpr_event()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
    config public.barrier_config%rowtype;
    source text;
    captured timestamptz;
begin
    begin
        -- A retry that writes the same status again is not a new decision.
        if tg_op = 'UPDATE' and new.status is not distinct from old.status then
            return new;
        end if;
        if new.direction = 'entry' then
            if new.status in ('done', 'confirmed') and new.session_id is not null then
                source := 'checkin';
            elsif new.has_pass
                  and new.status in ('pending', 'done')
                  and new.direction = 'entry'
                  and coalesce(new.reason, '')::text
                      not in ('duplicate_session', 'blacklisted')
                  and new.created_at >= now() - interval '20 seconds' then
                source := 'pass_recognised';
            else
                return new;
            end if;
            select * into config from public.barrier_config c
             where c.lot_id = new.lot_id
               and c.camera_device_id = new.device_id
               and c.direction = 'entry';
            if not found or config.open_on_checkin = 'never' then
                return new;
            end if;
            if source = 'pass_recognised' then
                if not config.open_for_pass_entry or new.confidence < 0.95 then
                    return new;
                end if;
            end if;
        elsif new.direction = 'exit' and new.reason = 'exit_paid'
              and new.status in ('pending', 'done', 'confirmed') then
            source := 'paid_exit';
            select * into config from public.barrier_config c
             where c.lot_id = new.lot_id
               and c.camera_device_id = new.device_id
               and c.direction = 'exit';
            if not found or config.open_on_paid_exit = 'never' then
                return new;
            end if;
        else
            return new;
        end if;

        -- One opening per event: a pass that already opened is not opened again
        -- when the operator confirms the read.
        if exists (
            select 1 from public.barrier_commands c
             where c.lot_id = new.lot_id
               and c.device_id = config.device_id
               and c.lpr_event_id = new.id
               and c.issued_at >= new.created_at
               and c.status in ('queued', 'delivered', 'executed')
        ) then
            return new;
        end if;

        -- A camera without network sends its reads later: by then the car left
        -- and an opening would let another one through. The skipped opening
        -- stays in the history. A person who confirms the read still opens.
        if tg_op = 'INSERT' then
            select max(r.captured_at) into captured from public.lpr_reads r
             where r.device_id = new.device_id
               and r.plate = new.plate
               and r.event_id is null;
            if captured < now() - (case when source = 'pass_recognised'
                then interval '20 seconds' else interval '2 minutes' end) then
                insert into public.barrier_commands (
                    lot_id, device_id, device_name, source, session_id,
                    lpr_event_id, status, expires_at, result
                )
                select new.lot_id, d.id, d.name, source, new.session_id,
                       new.id, 'cancelled', now(),
                       jsonb_build_object('error', 'late_read')
                  from public.lot_devices d where d.id = config.device_id;
                return new;
            end if;
        end if;

        perform public.barrier_issue_command(
            new.lot_id, config.device_id, source, null,
            new.session_id, new.id, null);
    exception when others then
        raise warning 'barrier_on_lpr_event: %', sqlerrm;
    end;
    return new;
end;
$$;

create or replace function public.barrier_on_session_closed()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
    event public.lpr_events%rowtype;
    config public.barrier_config%rowtype;
    single integer;
begin
    begin
        select * into event from public.lpr_events e
         where e.session_id = new.id
           and e.lot_id = new.lot_id
           and e.reason = 'exit_unpaid'
           and e.created_at >= now() - interval '15 minutes'
         order by e.created_at desc
         limit 1;
        if found then
            select * into config from public.barrier_config c
             where c.lot_id = new.lot_id
               and c.camera_device_id = event.device_id
               and c.direction = 'exit'
               and c.open_on_paid_exit <> 'never';
            if found then
                perform public.barrier_issue_command(
                    new.lot_id, config.device_id, 'paid_exit', null,
                    new.id, event.id, null);
                return new;
            end if;
        end if;
        -- An offline exit that syncs later: nobody is at the barrier now.
        if new.exit_time < now() - interval '15 minutes' then
            return new;
        end if;
        single := public.barrier_single_device(
            new.lot_id, 'exit', 'open_on_paid_exit');
        if single is not null then
            perform public.barrier_issue_command(
                new.lot_id, single, 'paid_exit', null, new.id, null, null);
        end if;
    exception when others then
        raise warning 'barrier_on_session_closed: %', sqlerrm;
    end;
    return new;
end;
$$;

create or replace function public.barrier_on_session_opened()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
    single integer;
    entry_plate text;
begin
    begin
        -- An offline check-in that syncs later: the car is already inside.
        if new.entry_time < now() - interval '15 minutes' then
            return new;
        end if;
        single := public.barrier_single_device(
            new.lot_id, 'entry', 'open_on_checkin');
        if single is not null then
            select v.plate into entry_plate
              from public.vehicles v where v.id = new.vehicle_id;
            -- Its pass already opened, and this is the operator confirming it.
            if exists (
                select 1 from public.barrier_commands c
                  join public.lpr_events e on e.id = c.lpr_event_id
                 where c.lot_id = new.lot_id
                   and c.device_id = single
                   and c.source = 'pass_recognised'
                   and c.status in ('queued', 'delivered', 'executed')
                   and c.issued_at >= now() - interval '15 minutes'
                   and e.plate = entry_plate
                   and e.session_id is null
            ) then
                return new;
            end if;
            -- An automatic check-in from a read that the camera sent late (the
            -- read was stored by this same transaction).
            if exists (
                select 1 from public.lpr_reads r
                  join public.lpr_camera_config k
                    on k.device_id = r.device_id and k.lot_id = new.lot_id
                 where r.plate = entry_plate
                   and r.event_id is null
                   and r.direction = 'entry'
                   and r.captured_at = new.entry_time
                   and r.captured_at < now() - interval '2 minutes'
                   and r.created_at = now()
            ) then
                return new;
            end if;
            perform public.barrier_issue_command(
                new.lot_id, single, 'checkin', null, new.id, null, null);
        end if;
    exception when others then
        raise warning 'barrier_on_session_opened: %', sqlerrm;
    end;
    return new;
end;
$$;

create or replace function public.confirm_lpr_entry(p_event_id bigint, p_plate text default null, p_category_id integer default null)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    actor integer := public.require_app_user();
    lot integer := public.current_lot_id();
    event public.lpr_events%rowtype;
    settings public.lpr_settings%rowtype;
    target_plate text;
    category integer;
    result jsonb;
    new_session integer;
begin
    select * into event from public.lpr_events e
     where e.id = p_event_id and e.lot_id = lot
     for update;
    if not found then
        raise exception 'LprEventNotFoundError';
    end if;
    if event.status in ('done', 'blocked', 'dismissed', 'expired') then
        raise exception 'LprEventResolvedError';
    end if;
    if event.direction <> 'entry' then
        raise exception 'LprEventKindError';
    end if;
    target_plate := upper(regexp_replace(coalesce(p_plate, event.plate), '\s', '', 'g'));
    if target_plate !~ '^[A-Z0-9]{4,10}$' then
        raise exception 'InvalidPlateError';
    end if;
    -- Only the retry of the same confirmation may pass again: anything else
    -- would open a second stay from one car.
    if event.status = 'confirmed'
       and (event.resolved_by is distinct from actor or target_plate <> event.plate) then
        raise exception 'LprEventResolvedError';
    end if;
    settings := public.lpr_effective_settings(lot);
    category := coalesce(p_category_id, settings.default_category_id);
    if p_category_id is not null and not exists (
        select 1 from public.categories c
         where c.id = p_category_id and c.lot_id = lot
    ) then
        raise exception 'CategoryNotFoundError';
    end if;

    result := public.check_in(
        p_plate => target_plate,
        p_category_id => category,
        p_client_entry_time => event.created_at,
        p_lot_id => lot,
        p_idempotency_key => 'lpr-confirm:' || event.id::text
    );
    new_session := (result ->> 'id')::integer;

    update public.lpr_events e
       set status = 'confirmed',
           plate = target_plate,
           session_id = new_session,
           vehicle_id = (result ->> 'vehicle_id')::integer,
           resolved_by = actor,
           resolved_at = coalesce(e.resolved_at, now())
     where e.id = event.id;

    if event.snapshot_path is not null and not exists (
        select 1 from public.evidence_photos p
         where p.session_id = new_session and p.file_path = event.snapshot_path
    ) then
        insert into public.evidence_photos (session_id, file_path, taken_at)
        values (new_session, event.snapshot_path, now());
    end if;

    return result || jsonb_build_object('event_id', event.id);
end;
$$;

create or replace function public.device_lpr_attach_snapshot(p_device_id integer, p_event_id bigint, p_path text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    device public.lot_devices%rowtype;
    event public.lpr_events%rowtype;
    expected text;
begin
    select * into device from public.lot_devices d
     where d.id = p_device_id and d.enabled;
    if not found or device.kind <> 'camera' then
        raise exception 'LprEventNotFoundError';
    end if;
    select * into event from public.lpr_events e
     where e.id = p_event_id
       and e.device_id = device.id
       and e.lot_id = device.lot_id
     for update;
    if not found then
        raise exception 'LprEventNotFoundError';
    end if;
    expected := 'lpr/' || device.lot_id || '/' || device.id || '/' || event.id || '.jpg';
    if p_path is null or p_path <> expected then
        raise exception 'InvalidSnapshotPathError';
    end if;
    if event.snapshot_path is not null then
        raise exception 'SnapshotAlreadyAttachedError';
    end if;
    if exists (
        select 1 from public.evidence_photos p
         where p.file_path = p_path
           and (event.session_id is null or p.session_id <> event.session_id)
    ) then
        raise exception 'InvalidSnapshotPathError';
    end if;

    update public.lpr_events set snapshot_path = p_path where id = event.id;
    if event.session_id is not null
       and not exists (
           select 1 from public.evidence_photos p
            where p.file_path = p_path and p.session_id = event.session_id
       ) then
        insert into public.evidence_photos (session_id, file_path, taken_at)
        values (event.session_id, p_path, now());
    end if;
    return jsonb_build_object(
        'event_id', event.id,
        'session_id', event.session_id
    );
end;
$$;

create or replace function public.expired_lpr_snapshots(p_days integer default 30)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
    select coalesce(jsonb_agg(distinct e.snapshot_path), '[]'::jsonb)
      from public.lpr_events e
     where e.created_at < now() - make_interval(
               days => greatest(coalesce(p_days, 30), 1))
       and e.snapshot_path is not null
       and not exists (
           select 1 from public.evidence_photos p
            where p.file_path = e.snapshot_path
       );
$$;

revoke all on function public.expired_lpr_snapshots(integer)
    from public, anon, authenticated;
grant execute on function public.expired_lpr_snapshots(integer) to service_role;
