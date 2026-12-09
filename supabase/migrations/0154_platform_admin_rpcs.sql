-- Security: platform-only RPCs and lot-scoped admin reads (see 0153).
--
-- Platform admin only (require_platform_admin): create_lot, update_lot,
-- list_lots, set_lot_member, diagnostics_snapshot, list_client_error_reports,
-- release_device_firmware (fleet-wide), report_revenue_all (every lot).
-- Lot admin, own lot only: list_audit_log and list_whatsapp_messages filter by
-- the request's lot unless the caller is a platform admin (before, any admin
-- read every lot's audit trail and messages).
-- Cross-lot vehicle reads (vehicle_history, vehicle_in_current_lot) are global
-- for platform admins only.
-- check_out discounts need an admin of the checkout's lot; blacklisting a
-- vehicle needs an admin of the request's lot. Both read the global
-- users.role before.
--
-- Bodies are the latest definitions with only those lines changed; grants
-- are restated explicitly (0149 convention).

CREATE OR REPLACE FUNCTION public.create_lot(p_code text, p_name text, p_address text DEFAULT ''::text, p_timezone text DEFAULT 'America/Bogota'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    actor integer := public.require_platform_admin();
    code text := upper(btrim(coalesce(p_code, '')));
    lot public.parking_lots%rowtype;
begin
    if code !~ '^[A-Z0-9]{2,10}$' then
        raise exception 'InvalidLotCodeError';
    end if;
    if nullif(btrim(coalesce(p_name, '')), '') is null then
        raise exception 'InvalidDataError';
    end if;

    begin
        insert into public.parking_lots (code, name, address, timezone)
        values (code, btrim(p_name), coalesce(p_address, ''), coalesce(p_timezone, 'America/Bogota'))
        returning * into lot;
    exception when unique_violation then
        raise exception 'DuplicateLotCodeError';
    end;

    insert into public.parking_settings (lot_id, name, address)
    values (lot.id, lot.name, lot.address)
    on conflict (lot_id) do nothing;

    insert into public.lot_members (user_id, lot_id, role)
    values (actor, lot.id, 'admin')
    on conflict (user_id, lot_id) do update set role = 'admin';

    return jsonb_build_object(
        'id', lot.id,
        'code', lot.code,
        'name', lot.name,
        'address', lot.address,
        'timezone', lot.timezone,
        'active', lot.active
    );
end;
$function$;

revoke all on function public.create_lot(text,text,text,text) from public, anon;
grant execute on function public.create_lot(text,text,text,text) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.update_lot(p_id integer, p_name text DEFAULT NULL::text, p_address text DEFAULT NULL::text, p_timezone text DEFAULT NULL::text, p_active boolean DEFAULT NULL::boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    lot public.parking_lots%rowtype;
begin
    perform public.require_platform_admin();
    select * into lot from public.parking_lots l where l.id = p_id for update;
    if not found then
        raise exception 'LotNotFoundError';
    end if;
    update public.parking_lots
       set name = coalesce(nullif(btrim(coalesce(p_name, '')), ''), name),
           address = coalesce(p_address, address),
           timezone = coalesce(nullif(btrim(coalesce(p_timezone, '')), ''), timezone),
           active = coalesce(p_active, active)
     where id = lot.id
     returning * into lot;
    return jsonb_build_object(
        'id', lot.id,
        'code', lot.code,
        'name', lot.name,
        'address', lot.address,
        'timezone', lot.timezone,
        'active', lot.active
    );
end;
$function$;

revoke all on function public.update_lot(integer,text,text,text,boolean) from public, anon;
grant execute on function public.update_lot(integer,text,text,text,boolean) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.list_lots()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    result jsonb;
begin
    perform public.require_platform_admin();
    select coalesce(jsonb_agg(item order by item ->> 'name'), '[]'::jsonb)
      into result
      from (
        select jsonb_build_object(
                   'id', l.id,
                   'code', l.code,
                   'name', l.name,
                   'address', l.address,
                   'timezone', l.timezone,
                   'active', l.active,
                   'members', (select count(*) from public.lot_members lm where lm.lot_id = l.id)
               ) as item
          from public.parking_lots l
      ) rows;
    return result;
end;
$function$;

revoke all on function public.list_lots() from public, anon;
grant execute on function public.list_lots() to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.set_lot_member(p_user_id integer, p_lot_id integer, p_role text DEFAULT 'operator'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    role_value text := coalesce(p_role, 'operator');
    existing_role text;
begin
    perform public.require_platform_admin();
    if role_value not in ('operator', 'admin') then
        raise exception 'InvalidDataError';
    end if;
    if not exists (select 1 from public.parking_lots l where l.id = p_lot_id) then
        raise exception 'LotNotFoundError';
    end if;
    if not exists (select 1 from public.users u where u.id = p_user_id) then
        raise exception 'UserNotFoundError';
    end if;

    select lm.role into existing_role
      from public.lot_members lm
     where lm.user_id = p_user_id and lm.lot_id = p_lot_id;

    if existing_role = 'admin' and role_value <> 'admin' then
        if not exists (
            select 1 from public.lot_members lm
             where lm.lot_id = p_lot_id
               and lm.role = 'admin'
               and lm.user_id <> p_user_id
        ) then
            raise exception 'LastAdminError';
        end if;
    end if;

    insert into public.lot_members (user_id, lot_id, role)
    values (p_user_id, p_lot_id, role_value)
    on conflict (user_id, lot_id) do update set role = excluded.role;

    return jsonb_build_object(
        'user_id', p_user_id,
        'lot_id', p_lot_id,
        'role', role_value
    );
end;
$function$;

revoke all on function public.set_lot_member(integer,integer,text) from public, anon;
grant execute on function public.set_lot_member(integer,integer,text) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.diagnostics_snapshot()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    result jsonb;
begin
    perform public.require_platform_admin();

    select jsonb_build_object(
        'migrations', (select count(*) from public.schema_migrations),
        'last_migration_at', (select max(applied_at) from public.schema_migrations),
        'lots', (select count(*) from public.parking_lots),
        'active_lots', (select count(*) from public.parking_lots where active),
        'open_sessions', (
            select count(*) from public.parking_sessions where status = 'open'
        ),
        'stale_sessions_24h', (
            select count(*) from public.parking_sessions
             where status = 'open' and entry_time < now() - interval '24 hours'
        ),
        'open_shifts_12h', (
            select count(*) from public.shifts
             where closed_at is null and opened_at < now() - interval '12 hours'
        ),
        'pending_pass_payments', (
            select count(*) from public.monthly_pass_payments where status = 'pending'
        ),
        'active_reservations', (
            select count(*) from public.category_reservations
             where status = 'active' and reserved_until > now()
        ),
        'notifications', jsonb_build_object(
            'pending_push', (
                select count(*) from public.notifications
                 where pushed_at is null and push_attempts = 0
            ),
            'dead_push', (
                select count(*) from public.notifications
                 where push_attempts >= 3 and pushed_at is null
            ),
            'unread', (
                select count(*) from public.notifications where read_at is null
            ),
            'total', (select count(*) from public.notifications)
        ),
        'client_errors_24h', (
            select count(*) from public.client_error_reports
             where created_at > now() - interval '24 hours'
        ),
        'whatsapp', jsonb_build_object(
            'pending', (
                select count(*) from public.whatsapp_messages
                 where status = 'pending'
            ),
            'failed', (
                select count(*) from public.whatsapp_messages
                 where status = 'failed'
            ),
            'sent_24h', (
                select count(*) from public.whatsapp_messages
                 where status = 'sent'
                   and sent_at > now() - interval '24 hours'
            ),
            'oldest_pending_at', (
                select min(created_at) from public.whatsapp_messages
                 where status = 'pending'
            )
        ),
        'idempotency_keys', (select count(*) from public.idempotency_keys),
        'storage', (
            select coalesce(jsonb_agg(item order by item ->> 'bucket'), '[]'::jsonb)
              from (
                select jsonb_build_object(
                           'bucket', o.bucket_id,
                           'objects', count(*),
                           'bytes', coalesce(sum((o.metadata ->> 'size')::bigint), 0)
                       ) as item
                  from storage.objects o
                 group by o.bucket_id
              ) buckets
        )
    ) into result;

    return result;
end;
$function$;

revoke all on function public.diagnostics_snapshot() from public, anon;
grant execute on function public.diagnostics_snapshot() to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.list_client_error_reports(p_limit integer DEFAULT 50, p_days integer DEFAULT 7)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    result jsonb;
begin
    perform public.require_platform_admin();
    select coalesce(jsonb_agg(item order by item ->> 'created_at' desc), '[]'::jsonb)
      into result
      from (
        select jsonb_build_object(
                   'id', r.id,
                   'platform', r.platform,
                   'message', r.message,
                   'stack', r.stack,
                   'context', r.context,
                   'app_version', r.app_version,
                   'created_at', r.created_at,
                   'actor', u.username
               ) as item
          from (
            select *
              from public.client_error_reports
             where created_at > now() - make_interval(days => greatest(coalesce(p_days, 1), 1))
             order by created_at desc
             limit greatest(coalesce(p_limit, 50), 1)
          ) r
          left join public.users u on u.id = r.user_id
      ) rows;
    return result;
end;
$function$;

revoke all on function public.list_client_error_reports(integer,integer) from public, anon;
grant execute on function public.list_client_error_reports(integer,integer) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.release_device_firmware(p_kind text, p_version text, p_sha256 text, p_size_bytes integer, p_storage_path text, p_secure_version integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    actor integer := public.require_platform_admin();
    firmware public.device_firmware%rowtype;
begin
    if p_kind not in ('camera', 'barrier', 'sensor_hub') then
        raise exception 'InvalidDataError';
    end if;
    if p_version is null or p_version !~ '^[0-9]+\.[0-9]+\.[0-9]+$' then
        raise exception 'InvalidDataError';
    end if;
    if p_sha256 is null or p_sha256 !~ '^[0-9a-f]{64}$' then
        raise exception 'InvalidDataError';
    end if;
    if p_size_bytes is null or p_size_bytes <= 0
       or p_storage_path is null
       or char_length(p_storage_path) not between 1 and 200 then
        raise exception 'InvalidDataError';
    end if;
    begin
        insert into public.device_firmware (
            kind, version, sha256, size_bytes, storage_path,
            secure_version, released, created_by
        ) values (
            p_kind, p_version, p_sha256, p_size_bytes, p_storage_path,
            greatest(coalesce(p_secure_version, 0), 0), true, actor
        ) returning * into firmware;
    exception when unique_violation then
        raise exception 'ConflictError';
    end;
    return to_jsonb(firmware);
end;
$function$;

revoke all on function public.release_device_firmware(text,text,text,integer,text,integer) from public, anon;
grant execute on function public.release_device_firmware(text,text,text,integer,text,integer) to authenticated, service_role;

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
          join public.vehicles v on v.id = s.vehicle_id
          join public.categories c on c.id = v.category_id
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

revoke all on function public.report_revenue_all(date,date) from public, anon;
grant execute on function public.report_revenue_all(date,date) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.list_audit_log(p_limit integer DEFAULT 100, p_start_date date DEFAULT NULL::date, p_end_date date DEFAULT NULL::date, p_table text DEFAULT NULL::text, p_actor text DEFAULT NULL::text, p_search text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    tz text;
    window_start timestamptz;
    window_end timestamptz;
    actor_name text := nullif(btrim(coalesce(p_actor, '')), '');
    search_term text := nullif(btrim(coalesce(p_search, '')), '');
    result jsonb;
    all_lots boolean;
begin
    perform public.require_admin();
    -- Lot admins read their lot only; platform admins read every lot.
    all_lots := public.is_platform_admin();
    select coalesce(business_timezone, 'America/Bogota') into tz
      from public.parking_settings
     where lot_id = public.current_lot_id();
    tz := coalesce(tz, 'America/Bogota');
    window_start := case
        when p_start_date is null then null
        else p_start_date::timestamp at time zone tz
    end;
    window_end := case
        when p_end_date is null then null
        else (p_end_date + 1)::timestamp at time zone tz
    end;

    select coalesce(jsonb_agg(item order by created_at desc), '[]'::jsonb)
      into result
      from (
        select a.created_at,
               jsonb_build_object(
                   'id', a.id,
                   'actor', u.username,
                   'action', a.action,
                   'table_name', a.table_name,
                   'entity_id', a.entity_id,
                   'lot', l.name,
                   'before', a.before,
                   'after', a.after,
                   'created_at', a.created_at
               ) as item
          from public.audit_log a
          left join public.users u on u.id = a.actor_id
          left join public.parking_lots l on l.id = a.lot_id
         where (all_lots or a.lot_id = public.current_lot_id())
           and (window_start is null or a.created_at >= window_start)
           and (window_end is null or a.created_at < window_end)
           and (p_table is null or a.table_name = p_table)
           and (actor_name is null or lower(u.username) = lower(actor_name))
           and (
               search_term is null
               or a.entity_id ilike '%' || search_term || '%'
               or a.table_name ilike '%' || search_term || '%'
               or coalesce(u.username, '') ilike '%' || search_term || '%'
               or coalesce(u.display_name, '') ilike '%' || search_term || '%'
               or coalesce(a.after ->> 'plate', '') ilike '%' || search_term || '%'
               or coalesce(a.before ->> 'plate', '') ilike '%' || search_term || '%'
               or coalesce(a.after ->> 'name', '') ilike '%' || search_term || '%'
               or coalesce(a.before ->> 'name', '') ilike '%' || search_term || '%'
           )
         order by a.created_at desc
         limit greatest(coalesce(p_limit, 100), 1)
      ) rows;

    return result;
end;
$function$;

revoke all on function public.list_audit_log(integer,date,date,text,text,text) from public, anon;
grant execute on function public.list_audit_log(integer,date,date,text,text,text) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.list_whatsapp_messages(p_limit integer DEFAULT 50, p_days integer DEFAULT 7)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    result jsonb;
    all_lots boolean;
begin
    perform public.require_admin();
    -- Lot admins read their lot only; platform admins read every lot.
    all_lots := public.is_platform_admin();
    select coalesce(jsonb_agg(item order by item ->> 'created_at' desc), '[]'::jsonb)
      into result
      from (
        select jsonb_build_object(
                   'id', m.id,
                   'to_phone', m.to_phone,
                   'template', m.template,
                   'language', m.language,
                   'params', m.params,
                   'status', m.status,
                   'attempts', m.attempts,
                   'error', m.error,
                   'created_at', m.created_at,
                   'sent_at', m.sent_at,
                   'actor', u.username,
                   'lot', l.name
               ) as item
          from (
            select *
              from public.whatsapp_messages
             where (all_lots or lot_id = public.current_lot_id())
               and created_at > now() - make_interval(days => greatest(coalesce(p_days, 1), 1))
             order by created_at desc
             limit greatest(coalesce(p_limit, 50), 1)
          ) m
          left join public.users u on u.id = m.user_id
          left join public.parking_lots l on l.id = m.lot_id
      ) rows;
    return result;
end;
$function$;

revoke all on function public.list_whatsapp_messages(integer,integer) from public, anon;
grant execute on function public.list_whatsapp_messages(integer,integer) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.vehicle_history(p_plate text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    normalized text := upper(regexp_replace(coalesce(p_plate, ''), '\s', '', 'g'));
    vehicle public.vehicles%rowtype;
    category_name text;
    result jsonb;
    all_lots boolean;
    lot integer;
begin
    perform public.require_app_user();
    if normalized = '' then
        raise exception 'VehicleNotFoundError';
    end if;
    all_lots := public.is_platform_admin();
    lot := public.current_lot_id();

    select * into vehicle from public.vehicles v where v.plate = normalized;
    if not found then
        raise exception 'VehicleNotFoundError';
    end if;
    if not all_lots and not public.vehicle_in_current_lot(vehicle.id, vehicle.plate) then
        raise exception 'VehicleNotFoundError';
    end if;
    select c.name into category_name
      from public.categories c where c.id = vehicle.category_id;

    select jsonb_build_object(
        'plate', vehicle.plate,
        'vehicle_id', vehicle.id,
        'category_id', vehicle.category_id,
        'category_name', category_name,
        'color', vehicle.color,
        'brand', vehicle.brand,
        'is_blacklisted', vehicle.is_blacklisted,
        'notes', vehicle.notes,
        'owner_phone', vehicle.owner_phone,
        'owner_name', vehicle.owner_name,
        'visits', count(*),
        'current_lot_visits', count(*) filter (where s.lot_id = lot),
        'total_spent', coalesce(sum(s.amount_charged) filter (where s.status = 'closed'), 0),
        'open_sessions', count(*) filter (where s.status = 'open'),
        'sessions', coalesce(
            jsonb_agg(
                jsonb_build_object(
                    'id', s.id,
                    'entry_time', s.entry_time,
                    'exit_time', s.exit_time,
                    'status', s.status,
                    'amount_charged', s.amount_charged,
                    'gross_amount', s.gross_amount,
                    'fare_adjustments', s.fare_adjustments,
                    'ticket_number', s.ticket_number,
                    'payment_method', s.payment_method,
                    'lost_ticket', s.lost_ticket,
                    'discount_amount', s.discount_amount,
                    'discount_reason', s.discount_reason,
                    'lot_id', s.lot_id,
                    'lot_name', (select l.name from public.parking_lots l where l.id = s.lot_id),
                    'photo_count', (
                        select count(*)
                          from public.evidence_photos e
                         where e.session_id = s.id
                           and s.lot_id = lot
                    ),
                    'duration_seconds', case
                        when s.exit_time is not null
                            then extract(epoch from s.exit_time - s.entry_time)::bigint
                        else extract(epoch from now() - s.entry_time)::bigint
                    end
                )
                order by s.entry_time desc
            ) filter (where s.id is not null),
            '[]'::jsonb
        )
    ) into result
      from public.parking_sessions s
     where s.vehicle_id = vehicle.id
       and (all_lots or s.lot_id = lot);

    return result;
end;
$function$;

revoke all on function public.vehicle_history(text) from public, anon;
grant execute on function public.vehicle_history(text) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.vehicle_in_current_lot(p_vehicle_id integer, p_plate text)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    lot integer;
begin
    -- Platform admins first: they may read any lot, without a header.
    if public.is_platform_admin() then
        return true;
    end if;
    lot := public.current_lot_id();
    return exists (
            select 1 from public.parking_sessions s
             where s.vehicle_id = p_vehicle_id and s.lot_id = lot
        )
        or exists (
            select 1 from public.monthly_passes mp
             where mp.vehicle_id = p_vehicle_id and mp.lot_id = lot
        )
        or exists (
            select 1 from public.category_reservations r
             where r.plate = p_plate and r.lot_id = lot
        );
end;
$function$;

revoke all on function public.vehicle_in_current_lot(integer,text) from public, anon;
grant execute on function public.vehicle_in_current_lot(integer,text) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.check_out(p_session_id integer, p_client_exit_time timestamp with time zone DEFAULT NULL::timestamp with time zone, p_idempotency_key text DEFAULT NULL::text, p_payment_method text DEFAULT 'cash'::text, p_discount_amount integer DEFAULT 0, p_discount_reason text DEFAULT NULL::text, p_lost_ticket boolean DEFAULT false, p_lost_ticket_reason text DEFAULT NULL::text, p_lot_id integer DEFAULT NULL::integer, p_card_type text DEFAULT NULL::text, p_cash_received integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    actor_id integer := public.require_app_user();
    lot_value integer := public.resolve_lot(p_lot_id);
    session public.parking_sessions%rowtype;
    vehicle public.vehicles%rowtype;
    exit_at timestamptz;
    quote jsonb;
    gross integer;
    discount integer := greatest(coalesce(p_discount_amount, 0), 0);
    amount integer;
    has_pass boolean;
    lost boolean := coalesce(p_lost_ticket, false);
    lost_reason text;
    tz text;
    response jsonb;
    replay jsonb;
    method text := coalesce(nullif(btrim(p_payment_method), ''), 'cash');
    card_kind text := nullif(lower(btrim(coalesce(p_card_type, ''))), '');
    cash_in integer := nullif(p_cash_received, 0);
    cash_back integer;
    shift integer;
    paid integer;
    paid_at timestamptz;
    grace integer;
    desk_due integer;
    settle jsonb;
begin
    if method not in ('cash', 'card', 'transfer', 'monthly_pass', 'exempt') then
        raise exception 'InvalidPaymentMethod';
    end if;
    if method = 'card' then
        if card_kind is null or card_kind not in ('debit', 'credit') then
            raise exception 'InvalidCardTypeError';
        end if;
    else
        card_kind := null;
    end if;
    if coalesce(p_discount_amount, 0) < 0 then
        raise exception 'InvalidDiscountError';
    end if;
    if lost then
        lost_reason := nullif(btrim(coalesce(p_lost_ticket_reason, '')), '');
        if lost_reason is null then
            raise exception 'LostTicketReasonRequired';
        end if;
        if method = 'monthly_pass' then
            raise exception 'LostTicketPassMethodError';
        end if;
    end if;

    if p_idempotency_key is not null then
        replay := public.replay_idempotent(p_idempotency_key, actor_id, 'rpc/check_out');
        if replay is not null then
            return replay;
        end if;
    end if;

    select * into session
      from public.parking_sessions s
     where s.id = p_session_id
     for update;
    if not found then
        raise exception 'SessionNotFoundError';
    end if;
    if session.status = 'closed' then
        raise exception 'SessionAlreadyClosedError';
    end if;
    if session.lot_id <> lot_value then
        raise exception 'LotRequiredError';
    end if;

    select * into vehicle from public.vehicles v where v.id = session.vehicle_id;
    if not found then
        raise exception 'VehicleNotFoundError';
    end if;

    if p_client_exit_time is not null
       and now() - p_client_exit_time > interval '12 hours' then
        raise exception 'StaleExitTimeError';
    end if;
    exit_at := coalesce(p_client_exit_time, now());
    if exit_at <= session.entry_time or exit_at > now() + interval '5 minutes' then
        raise exception 'InvalidExitTimeError';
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
           and mp.start_date <= (exit_at at time zone tz)::date
           and mp.end_date >= (exit_at at time zone tz)::date
    ) into has_pass;
    if lost then
        has_pass := false;
    end if;

    if has_pass then
        method := 'monthly_pass';
        discount := 0;
    end if;

    if discount > 0 then
        if not public.is_lot_admin(lot_value) then
            raise exception 'AdminRequiredError';
        end if;
        if p_discount_reason is null or length(btrim(p_discount_reason)) = 0 then
            raise exception 'DiscountReasonRequiredError';
        end if;
    end if;

    quote := public.fare_quote(session.id, exit_at, discount, lost);
    has_pass := (quote ->> 'has_pass')::boolean;
    gross := (quote ->> 'gross')::integer - (quote ->> 'adjustments_total')::integer;

    paid := session.online_paid_amount;
    paid_at := session.online_paid_at;
    settle := public.online_settlement_amounts(gross, paid, paid_at, exit_at, grace);
    gross := (settle ->> 'charged')::integer;
    desk_due := (settle ->> 'desk_due')::integer;

    amount := greatest(gross - discount, 0);
    desk_due := greatest(desk_due - discount, 0);

    if paid > 0 and desk_due = 0 then
        method := 'online';
        cash_in := null;
        card_kind := null;
        cash_back := null;
    end if;

    if method = 'cash' then
        if cash_in is not null and cash_in < desk_due then
            raise exception 'InvalidCashReceivedError';
        end if;
        cash_back := case when cash_in is null then null else cash_in - desk_due end;
    else
        cash_in := null;
        cash_back := null;
    end if;

    select s.id into shift
      from public.shifts s
     where s.operator_id = actor_id
       and s.lot_id = session.lot_id
       and s.closed_at is null
     order by s.opened_at desc
     limit 1
     for share;

    update public.parking_sessions
       set status = 'closed',
           exit_time = exit_at,
           closed_recorded_at = now(),
           amount_charged = amount,
           gross_amount = (quote ->> 'gross')::integer,
           fare_adjustments = quote -> 'adjustments',
           payment_method = method,
           card_type = card_kind,
           cash_received = cash_in,
           cash_change = cash_back,
           discount_amount = discount,
           discount_reason = case when discount > 0 then btrim(p_discount_reason) end,
           discount_by = case when discount > 0 then actor_id end,
           discount_at = case when discount > 0 then now() end,
           lost_ticket = lost,
           lost_ticket_reason = lost_reason,
           shift_id = shift,
           ticket_number = 'TCK-' ||
               (select code from public.parking_lots where id = session.lot_id) ||
               '-' || lpad(session.id::text, 6, '0')
     where id = session.id
     returning * into session;

    -- Register what the quote actually applied and forfeit the rest.
    update public.merchant_validations v
       set status = 'applied',
           amount = (line ->> 'amount')::integer,
           applied_at = now()
      from jsonb_array_elements(quote -> 'adjustments') line
     where v.session_id = session.id
       and v.status = 'pending'
       and (line ->> 'type') = 'merchant'
       and v.id = (line ->> 'ref_id')::bigint;
    update public.merchant_validations
       set status = 'forfeited',
           amount = 0,
           applied_at = now()
     where session_id = session.id
       and status = 'pending';

    if paid > 0 and has_pass then
        insert into public.notifications (user_id, type, title, body, data, dedupe_key, lot_id)
        select u.id,
               'online_payment_review',
               'Pago en línea por revisar',
               'La sesión de ' || vehicle.plate || ' tenía mensualidad y un pago en línea.',
               jsonb_build_object(
                   'session_id', session.id,
                   'plate', vehicle.plate,
                   'amount', paid
               ),
               'online_pass:' || session.id || ':user:' || u.id,
               session.lot_id
          from public.lot_members lm
          join public.users u on u.id = lm.user_id
         where lm.lot_id = session.lot_id
           and lm.role = 'admin'
           and u.is_active
        on conflict (dedupe_key) do nothing;
    end if;

    response := jsonb_build_object(
        'id', session.id,
        'plate', vehicle.plate,
        'entry_time', session.entry_time,
        'exit_time', session.exit_time,
        'amount_charged', session.amount_charged,
        'gross_amount', session.gross_amount,
        'fare_adjustments', session.fare_adjustments,
        'pricing', quote -> 'pricing',
        'ticket_number', session.ticket_number,
        'payment_method', session.payment_method,
        'card_type', session.card_type,
        'cash_received', session.cash_received,
        'cash_change', session.cash_change,
        'lot_id', session.lot_id,
        'discount_amount', session.discount_amount,
        'discount_reason', session.discount_reason,
        'lost_ticket', session.lost_ticket,
        'lost_ticket_reason', session.lost_ticket_reason,
        'online_paid_amount', session.online_paid_amount
    );

    if p_idempotency_key is not null then
        perform public.remember_idempotent(p_idempotency_key, actor_id, 'rpc/check_out', 200, response);
    end if;

    return response;
end;
$function$;

revoke all on function public.check_out(integer,timestamp with time zone,text,text,integer,text,boolean,text,integer,text,integer) from public, anon;
grant execute on function public.check_out(integer,timestamp with time zone,text,text,integer,text,boolean,text,integer,text,integer) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.update_vehicle_flags(p_plate text, p_blacklisted boolean DEFAULT NULL::boolean, p_notes text DEFAULT NULL::text, p_owner_phone text DEFAULT NULL::text, p_owner_name text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    normalized text := upper(regexp_replace(coalesce(p_plate, ''), '\s', '', 'g'));
    vehicle public.vehicles%rowtype;
    phone text;
    normalized_name text;
begin
    perform public.require_app_user();
    if normalized = '' then
        raise exception 'VehicleNotFoundError';
    end if;
    if p_blacklisted is not null
       and not public.is_admin() then
        raise exception 'AdminRequiredError';
    end if;

    if p_owner_phone is not null then
        phone := nullif(btrim(p_owner_phone), '');
        if phone is not null
           and length(regexp_replace(phone, '\D', '', 'g')) not between 7 and 15 then
            raise exception 'InvalidPhoneError';
        end if;
    end if;

    if p_owner_name is not null then
        normalized_name := nullif(btrim(p_owner_name), '');
        if normalized_name is not null and length(normalized_name) < 2 then
            raise exception 'InvalidOwnerNameError';
        end if;
    end if;

    select * into vehicle
      from public.vehicles v
     where v.plate = normalized
     for update;
    if not found then
        raise exception 'VehicleNotFoundError';
    end if;

    update public.vehicles
       set is_blacklisted = coalesce(p_blacklisted, is_blacklisted),
           notes = case
               when p_notes is null then notes
               else nullif(btrim(p_notes), '')
           end,
           owner_phone = case
               when p_owner_phone is null then owner_phone
               else phone
           end,
           owner_name = case
               when p_owner_name is null then owner_name
               else normalized_name
           end
     where id = vehicle.id
     returning * into vehicle;

    return jsonb_build_object(
        'plate', vehicle.plate,
        'is_blacklisted', vehicle.is_blacklisted,
        'notes', vehicle.notes,
        'owner_phone', vehicle.owner_phone,
        'owner_name', vehicle.owner_name
    );
end;
$function$;

revoke all on function public.update_vehicle_flags(text,boolean,text,text,text) from public, anon;
grant execute on function public.update_vehicle_flags(text,boolean,text,text,text) to authenticated, service_role;
