-- Security: admin notifications go to the admins OF THE LOT (0153).
--
-- These jobs picked recipients with the global `users.role = 'admin'` plus any
-- membership of the lot, so a lot-2 admin that is an operator in lot 1 got
-- lot 1's cash differences and overstays. Recipients are now the
-- `lot_members.role = 'admin'` rows of the lot (the 0153 backfill raised
-- every pre-existing admin's memberships, so nobody stops receiving them).
-- Bodies are the latest definitions with only the recipient filter changed.

CREATE OR REPLACE FUNCTION public.close_shift(p_counted_cash integer DEFAULT 0, p_notes text DEFAULT NULL::text, p_idempotency_key text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    uid integer := public.require_app_user();
    shift public.shifts%rowtype;
    totals jsonb;
    expected integer;
    counted integer := coalesce(p_counted_cash, 0);
    currency_code text;
begin
    totals := public.claim_idempotent(p_idempotency_key, uid, 'rpc/close_shift');
    if totals is not null then
        return totals;
    end if;

    if counted < 0 then
        raise exception 'InvalidCountedCashError';
    end if;

    -- FOR UPDATE waits for in-flight check-outs / movements / pass payments
    -- (they hold FOR SHARE); the totals below run in a later statement and
    -- therefore see their committed rows.
    select * into shift
      from public.shifts s
     where s.operator_id = uid
       and s.lot_id = public.current_lot_id()
       and s.closed_at is null
     order by s.opened_at desc
     limit 1
     for update;
    if not found then
        raise exception 'NoOpenShiftError';
    end if;

    totals := public.shift_totals(shift.id);
    expected := (totals ->> 'expected_cash')::integer;

    update public.shifts
       set closed_at = now(),
           counted_cash = counted,
           expected_cash = expected,
           difference = counted - expected,
           notes = nullif(btrim(coalesce(p_notes, '')), '')
     where id = shift.id;

    select ps.currency into currency_code
      from public.parking_settings ps
     where ps.lot_id = shift.lot_id;

    insert into public.notifications (user_id, type, title, body, data, dedupe_key, lot_id)
    select u.id,
           'shift_closed',
           'Turno cerrado',
           'Diferencia de caja: ' || public.format_money(counted - expected, currency_code),
           jsonb_build_object(
               'shift_id', shift.id,
               'counted_cash', counted,
               'expected_cash', expected,
               'difference', counted - expected
           ),
           'shift_close:' || shift.id || ':user:' || u.id,
           shift.lot_id
      from public.users u
     where u.is_active
       and exists (
           select 1 from public.lot_members lm
            where lm.user_id = u.id and lm.lot_id = shift.lot_id
              and lm.role = 'admin'
       )
    on conflict (dedupe_key) do nothing;

    totals := public.shift_totals(shift.id);
    if p_idempotency_key is not null then
        perform public.remember_idempotent(
            p_idempotency_key, uid, 'rpc/close_shift', 200, totals
        );
    end if;
    return totals;
end;
$function$;

revoke all on function public.close_shift(integer,text,text) from public, anon;
grant execute on function public.close_shift(integer,text,text) to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.detect_cash_anomalies()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    lot record;
    cfg public.anomaly_settings%rowtype;
    created integer := 0;
    fresh record;
begin
    if not pg_try_advisory_xact_lock(hashtext('detect_cash_anomalies')) then
        return 0;
    end if;
    for lot in select l.id from public.parking_lots l where l.active loop
        insert into public.anomaly_settings (lot_id) values (lot.id)
        on conflict (lot_id) do nothing;
        select * into cfg from public.anomaly_settings s where s.lot_id = lot.id;
        continue when not cfg.enabled;

        if not ('shift_shortage' = any (cfg.disabled_rules)) then
            created := created + public.anomaly_rule_shift_shortage(lot.id, cfg);
        end if;
        if not ('lost_ticket_rate' = any (cfg.disabled_rules)) then
            created := created + public.anomaly_rule_lost_ticket_rate(lot.id, cfg);
        end if;
        if not ('post_close_adjustment' = any (cfg.disabled_rules)) then
            created := created + public.anomaly_rule_post_close_adjustment(lot.id, cfg);
        end if;
        if not ('zero_charge' = any (cfg.disabled_rules)) then
            created := created + public.anomaly_rule_zero_charge(lot.id, cfg);
        end if;
        if not ('short_lost_ticket' = any (cfg.disabled_rules)) then
            created := created + public.anomaly_rule_short_lost_ticket(lot.id, cfg);
        end if;
        if not ('discount_rate' = any (cfg.disabled_rules)) then
            created := created + public.anomaly_rule_discount_rate(lot.id, cfg);
        end if;
        if not ('shift_open_long' = any (cfg.disabled_rules)) then
            created := created + public.anomaly_rule_shift_open_long(lot.id, cfg);
        end if;
        if not ('session_open_long' = any (cfg.disabled_rules)) then
            created := created + public.anomaly_rule_session_open_long(lot.id, cfg);
        end if;

        select count(*) as total,
               count(*) filter (where a.severity = 'high') as high,
               max(a.id) as last_id
          into fresh
          from public.cash_anomalies a
         where a.lot_id = lot.id
           and a.notified_at is null
           and a.severity in ('medium', 'high');
        if fresh.total > 0 then
            insert into public.notifications (
                user_id, type, title, body, data, dedupe_key, lot_id
            )
            select u.id, 'cash_anomaly', 'Anomalías de caja detectadas',
                   fresh.total || ' nuevas (' || fresh.high
                       || ' de severidad alta)',
                   jsonb_build_object(
                       'count', fresh.total,
                       'high', fresh.high,
                       'last_id', fresh.last_id
                   ),
                   'cash_anomaly:' || lot.id || ':' || fresh.last_id
                       || ':user:' || u.id,
                   lot.id
              from public.users u
             where u.is_active
               and exists (
                   select 1 from public.lot_members lm
                    where lm.user_id = u.id
                      and lm.lot_id = lot.id
                      and lm.role = 'admin'
               )
            on conflict (dedupe_key) do nothing;
        end if;
        update public.cash_anomalies a
           set notified_at = now()
         where a.lot_id = lot.id and a.notified_at is null;
    end loop;
    return created;
end;
$function$;

revoke all on function public.detect_cash_anomalies() from public, anon, authenticated;
grant execute on function public.detect_cash_anomalies() to service_role;

CREATE OR REPLACE FUNCTION public.notify_expiring_monthly_passes()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    changed integer;
begin
    insert into public.notifications (user_id, type, title, body, data, dedupe_key, lot_id)
    select u.id,
           'monthly_pass_expiring',
           'Mensualidad por vencer',
           'La mensualidad del vehículo ' || v.plate || ' vence el ' ||
               to_char(mp.end_date, 'DD/MM/YYYY'),
           jsonb_build_object(
               'monthly_pass_id', mp.id,
               'vehicle_id', mp.vehicle_id,
               'plate', v.plate,
               'end_date', mp.end_date
           ),
           'pass_expiry:' || mp.id || ':' || mp.end_date || ':user:' || u.id,
           mp.lot_id
      from public.monthly_passes mp
      join public.vehicles v on v.id = mp.vehicle_id
      left join public.parking_settings ps on ps.lot_id = mp.lot_id
      join public.users u on u.is_active
     where mp.active
       and not mp.auto_renew
       and exists (
           select 1 from public.lot_members lm
            where lm.user_id = u.id and lm.lot_id = mp.lot_id
              and lm.role = 'admin'
       )
       and mp.end_date = (
           now() at time zone coalesce(ps.business_timezone, 'America/Bogota')
       )::date + 3
    on conflict (dedupe_key) do nothing;
    get diagnostics changed = row_count;
    return changed;
end;
$function$;

revoke all on function public.notify_expiring_monthly_passes() from public, anon, authenticated;
grant execute on function public.notify_expiring_monthly_passes() to service_role;

CREATE OR REPLACE FUNCTION public.notify_overstays()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    changed integer;
begin
    insert into public.notifications (user_id, type, title, body, data, dedupe_key, lot_id)
    select u.id,
           'overstay',
           'Vehículo ' || v.plate || ' lleva más de ' ||
               coalesce(ps.overstay_hours, 24) || ' h',
           'Ingresó el ' || to_char(
               s.entry_time at time zone coalesce(ps.business_timezone, 'America/Bogota'),
               'DD/MM/YYYY HH24:MI'
           ),
           jsonb_build_object(
               'session_id', s.id,
               'plate', v.plate,
               'entry_time', s.entry_time,
               'hours', coalesce(ps.overstay_hours, 24)
           ),
           'overstay:' || s.id || ':' ||
               (now() at time zone coalesce(ps.business_timezone, 'America/Bogota'))::date ||
               ':user:' || u.id,
           s.lot_id
      from public.parking_sessions s
      join public.vehicles v on v.id = s.vehicle_id
      join public.parking_settings ps on ps.lot_id = s.lot_id
      join public.users u on u.is_active
     where s.status = 'open'
       and s.entry_time < now() - make_interval(
           hours => coalesce(ps.overstay_hours, 24)
       )
       and exists (
           select 1 from public.lot_members lm
            where lm.user_id = u.id and lm.lot_id = s.lot_id
              and lm.role = 'admin'
       )
    on conflict (dedupe_key) do nothing;

    get diagnostics changed = row_count;
    return changed;
end;
$function$;

revoke all on function public.notify_overstays() from public, anon, authenticated;
grant execute on function public.notify_overstays() to service_role;

CREATE OR REPLACE FUNCTION public.renew_monthly_passes()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    changed integer;
begin
    create temp table if not exists renewed_passes (
        id bigint,
        vehicle_id integer,
        start_date date,
        end_date date,
        amount integer,
        renewed_from_id bigint,
        lot_id integer
    ) on commit drop;

    truncate renewed_passes;

    -- A pass renews the day after its last valid day in the lot's timezone,
    -- so it stays active (and free at check-out) through its end date.
    with candidates as (
        select mp.*,
               (mp.end_date - mp.start_date + 1) as duration_days,
               public.pass_period_months(mp.start_date, mp.end_date) as period_months
          from public.monthly_passes mp
          left join public.parking_settings ps on ps.lot_id = mp.lot_id
         where mp.active
           and mp.auto_renew
           and mp.end_date < (now() at time zone coalesce(ps.business_timezone, 'America/Bogota'))::date
           and not exists (
               select 1 from public.monthly_passes child
                where child.renewed_from_id = mp.id
           )
    ),
    inserted as (
        insert into public.monthly_passes (
            vehicle_id, start_date, end_date, amount, active, auto_renew,
            renewed_from_id, lot_id
        )
        select c.vehicle_id,
               c.end_date + 1,
               case
                   when c.period_months is not null then
                       (c.end_date + 1 + make_interval(months => c.period_months))::date - 1
                   else c.end_date + c.duration_days
               end,
               c.amount,
               true,
               c.auto_renew,
               c.id,
               c.lot_id
          from candidates c
        on conflict (renewed_from_id) do nothing
        returning id, vehicle_id, start_date, end_date, amount, renewed_from_id, lot_id
    )
    insert into renewed_passes (
        id, vehicle_id, start_date, end_date, amount, renewed_from_id, lot_id
    )
    select id, vehicle_id, start_date, end_date, amount, renewed_from_id, lot_id
      from inserted;

    select count(*) into changed from renewed_passes;

    -- Only the passes renewed above (all already past their end date).
    update public.monthly_passes mp
       set active = false
     where mp.id in (select renewed_from_id from renewed_passes);

    insert into public.notifications (user_id, type, title, body, data, dedupe_key, lot_id)
    select u.id,
           'monthly_pass_renewed',
           'Mensualidad renovada',
           'Vehículo ' || v.plate || ': ' ||
               to_char(rp.start_date, 'DD/MM/YYYY') || ' - ' ||
               to_char(rp.end_date, 'DD/MM/YYYY'),
           jsonb_build_object(
               'monthly_pass_id', rp.id,
               'vehicle_id', rp.vehicle_id,
               'plate', v.plate,
               'start_date', rp.start_date,
               'end_date', rp.end_date,
               'amount', rp.amount
           ),
           'pass_renew:' || rp.renewed_from_id || ':' || rp.id || ':user:' || u.id,
           rp.lot_id
      from renewed_passes rp
      join public.vehicles v on v.id = rp.vehicle_id
      join public.users u on u.is_active
     where exists (
         select 1 from public.lot_members lm
          where lm.user_id = u.id and lm.lot_id = rp.lot_id
            and lm.role = 'admin'
     )
    on conflict (dedupe_key) do nothing;

    return changed;
end;
$function$;

revoke all on function public.renew_monthly_passes() from public, anon, authenticated;
grant execute on function public.renew_monthly_passes() to service_role;
