-- Jobs count days in the lot's business timezone, not the database session's.
--
-- `current_date` follows the connection's TimeZone (UTC for jobs.sh, whatever
-- psql/pg_cron uses elsewhere). Between 19:00 and 24:00 in Bogota that is
-- already tomorrow, so the "expires in 3 days" alert fired a day early and
-- the overstay dedupe key rolled over at 19:00 local, sending a second alert
-- for the same car the same evening. Both now use the same expression as
-- `renew_monthly_passes` (0073): the lot's `parking_settings.business_timezone`
-- with the America/Bogota default.

-- Latest body: 0024.
create or replace function public.notify_expiring_monthly_passes()
returns integer
language plpgsql
security definer
set search_path = public
as $$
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
      join public.users u on u.role = 'admin' and u.is_active
     where mp.active
       and not mp.auto_renew
       and exists (
           select 1 from public.lot_members lm
            where lm.user_id = u.id and lm.lot_id = mp.lot_id
       )
       and mp.end_date = (
           now() at time zone coalesce(ps.business_timezone, 'America/Bogota')
       )::date + 3
    on conflict (dedupe_key) do nothing;
    get diagnostics changed = row_count;
    return changed;
end;
$$;

-- Latest body: 0032.
create or replace function public.notify_overstays()
returns integer
language plpgsql
security definer
set search_path = public
as $$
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
      join public.users u on u.role = 'admin' and u.is_active
     where s.status = 'open'
       and s.entry_time < now() - make_interval(
           hours => coalesce(ps.overstay_hours, 24)
       )
       and exists (
           select 1 from public.lot_members lm
            where lm.user_id = u.id and lm.lot_id = s.lot_id
       )
    on conflict (dedupe_key) do nothing;

    get diagnostics changed = row_count;
    return changed;
end;
$$;

-- Jobs, not an API: jobs.sh runs them as postgres; service_role for an
-- external scheduler. (0149 sweeps the rest of the internal functions.)
revoke all on function public.notify_expiring_monthly_passes() from public, anon, authenticated;
revoke all on function public.notify_overstays() from public, anon, authenticated;
grant execute on function public.notify_expiring_monthly_passes() to postgres, service_role;
grant execute on function public.notify_overstays() to postgres, service_role;
