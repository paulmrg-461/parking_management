-- A retried manual opening never opens the barrier twice.
--
-- BarrierBusyError only protected the seconds a command is pending: when the
-- answer of the first call was lost and the barrier had already opened, the
-- operator's retry issued a second physical opening. The RPC now takes an
-- idempotency key bound to the barrier and the reason (0174).
--
-- A replay answers with the original command as it is NOW (executed, expired,
-- ...), never with the status stored at the first call, and it neither issues
-- a command, notifies the admins nor counts for the hourly limit. A refused
-- call stores nothing, so its key stays usable.
--
-- The key is a trailing DEFAULT NULL parameter: a client that sends none keeps
-- the previous behaviour. The old signature is dropped to avoid an ambiguous
-- overload.

-- Same outcome as expire_barrier_commands() for one barrier. The job runs
-- every so often; until then an overdue command still reads 'queued' and
-- blocks the next opening, although the device can no longer receive it.
create function public.expire_device_barrier_commands(p_device_id integer)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
    overdue uuid;
begin
    for overdue in
        update public.barrier_commands c
           set status = 'expired',
               result = coalesce(c.result, '{}'::jsonb)
                   || jsonb_build_object('error', 'expired')
         where c.device_id = p_device_id
           and c.status in ('queued', 'delivered')
           and c.expires_at < now()
        returning c.id
    loop
        perform public.barrier_notify_failed(overdue);
    end loop;
end;
$$;

revoke all on function public.expire_device_barrier_commands(integer)
    from public, anon, authenticated;
grant execute on function public.expire_device_barrier_commands(integer)
    to postgres, service_role;

-- ---------------------------------------------------------------------------
-- request_manual_barrier_open (latest body: 0138).
-- ---------------------------------------------------------------------------
drop function if exists public.request_manual_barrier_open(integer, text);

create function public.request_manual_barrier_open(
    p_device_id integer,
    p_reason text,
    p_idempotency_key text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    actor integer := public.require_app_user();
    lot integer := public.current_lot_id();
    device public.lot_devices%rowtype;
    original public.barrier_commands%rowtype;
    minutes integer;
    status text;
    reason text := btrim(coalesce(p_reason, ''));
    recent integer;
    command jsonb;
    command_id uuid;
    user_name text;
    response jsonb;
    request_hash text := md5(jsonb_build_object(
        'device', p_device_id,
        'reason', reason
    )::text);
begin
    response := public.claim_idempotent(
        p_idempotency_key, actor, 'rpc/request_manual_barrier_open', request_hash);

    select * into device from public.lot_devices d
     where d.id = p_device_id and d.lot_id = lot and d.kind = 'barrier';
    if not found then
        raise exception 'DeviceNotFoundError';
    end if;
    -- Two operators asking at once: the second waits here, then sees the
    -- command of the first. Not FOR UPDATE on the lot_devices row: every command
    -- insert references it, so the automatic opening of a check-in or check-out
    -- would wait too. Nothing else takes this lock.
    perform pg_advisory_xact_lock(hashtext('barrier_manual_open'), device.id);
    perform public.expire_device_barrier_commands(device.id);

    if response is not null then
        select * into original from public.barrier_commands c
         where c.id = (response ->> 'command_id')::uuid and c.lot_id = lot;
        if not found then
            raise exception 'BarrierCommandNotFoundError';
        end if;
        return response || jsonb_build_object(
            'status', original.status,
            'replayed', true
        );
    end if;

    if char_length(reason) < 3 or char_length(reason) > 200 then
        raise exception 'BarrierReasonRequiredError';
    end if;
    select coalesce(device_offline_minutes, 5) into minutes
      from public.parking_settings where lot_id = lot;
    status := public.device_status(
        device.enabled, device.last_seen_at, coalesce(minutes, 5));
    if status <> 'online' then
        raise exception 'BarrierOfflineError';
    end if;
    if exists (
        select 1 from public.barrier_commands c
         where c.device_id = device.id and c.status in ('queued', 'delivered')
    ) then
        raise exception 'BarrierBusyError';
    end if;
    select count(*) into recent from public.barrier_commands c
     where c.lot_id = lot
       and c.source = 'manual'
       and c.requested_by = actor
       and c.issued_at > now() - interval '1 hour';
    if recent >= 10 then
        raise exception 'BarrierRateLimitedError';
    end if;

    command := public.barrier_issue_command(
        lot, device.id, 'manual', reason, null, null, actor);
    command_id := (command ->> 'id')::uuid;
    select display_name into user_name from public.users u where u.id = actor;
    perform public.barrier_notify(
        lot,
        'barrier_manual_open',
        'Barrera abierta manualmente',
        device.name || ': ' || coalesce(user_name, 'Operador')
            || ' la abrió. Motivo: ' || reason,
        jsonb_build_object(
            'command_id', command_id,
            'device_id', device.id
        ),
        'barrier_manual_open:' || command_id,
        true
    );
    response := jsonb_build_object(
        'command_id', command_id,
        'expires_at', command ->> 'expires_at',
        'status', command ->> 'status',
        'replayed', false
    );
    if p_idempotency_key is not null then
        perform public.remember_idempotent(
            p_idempotency_key, actor, 'rpc/request_manual_barrier_open',
            200, response, request_hash);
    end if;
    return response;
end;
$$;

revoke all on function public.request_manual_barrier_open(integer, text, text)
    from public, anon;
grant execute on function public.request_manual_barrier_open(integer, text, text)
    to authenticated, service_role;
