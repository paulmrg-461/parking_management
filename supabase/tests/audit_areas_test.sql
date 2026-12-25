-- Reports, reservations, users and alerts (0195-0198).
--   0195: a deactivated or deleted account stays out; the last active admin.
--   0196: one active hold per plate from the desk; waitlist jobs per group.
--   0197: cash of the day without online money; the pricing report keeps the
--         tariffs of each exit.
--   0198: every outage and every unhealthy bay sensor alerts.
-- Races live in billing_races.sh. One transaction, rolled back.
begin;

insert into auth.users (id, email, raw_app_meta_data) values
    ('00000000-0000-0000-0000-000000019500', 'aa_owner@parking.local',
     '{"role": "admin", "platform_admin": true}'),
    ('00000000-0000-0000-0000-000000019501', 'aa_boss@parking.local',
     '{"role": "admin", "platform_admin": true}'),
    ('00000000-0000-0000-0000-0000000195a1', 'aa_admin@parking.local', '{"role": "admin"}'),
    ('00000000-0000-0000-0000-0000000195a2', 'aa_admin2@parking.local', '{"role": "admin"}'),
    ('00000000-0000-0000-0000-0000000195b1', 'aa_oper@parking.local', '{"role": "operator"}');

-- GoTrue finished creating the accounts: later updates are plain edits.
select set_config('app.creating_auth_user', '', true);

create function pg_temp.act_as(p_user text, p_lot integer) returns void
language sql as $$
    select set_config('request.jwt.claim.sub', p_user, true),
           set_config('request.headers',
                      jsonb_build_object('x-lot-id', p_lot)::text, true);
$$;
create function pg_temp.uid(p_name text) returns integer
language sql as $$ select id from public.users where username = p_name $$;

insert into public.parking_lots (code, name) values ('AAL', 'Audit areas');
select set_config('aa.lot', (select id::text from public.parking_lots where code = 'AAL'), true);
insert into public.parking_settings (lot_id, name)
values (current_setting('aa.lot')::integer, 'Audit areas') on conflict (lot_id) do nothing;
insert into public.lot_members (lot_id, user_id, role)
select current_setting('aa.lot')::integer, id, role from public.users
 where username in ('aa_admin', 'aa_admin2', 'aa_oper');
insert into public.categories (lot_id, name)
values (current_setting('aa.lot')::integer, 'car');
select set_config('aa.category', (select id::text from public.categories
    where lot_id = current_setting('aa.lot')::integer), true);
insert into public.tariffs (category_id, lot_id, type, amount)
values (current_setting('aa.category')::integer, current_setting('aa.lot')::integer, 'hourly', 5000);

-- ===========================================================================
-- 0195: accounts
-- ===========================================================================
do $$
begin
    update public.users set is_active = false where username = 'aa_oper';
    update auth.users
       set raw_app_meta_data = raw_app_meta_data || '{"role": "admin"}'
     where email = 'aa_oper@parking.local';
    if (select is_active from public.users where username = 'aa_oper') then
        raise exception 'accounts: a metadata change reactivated a deactivated user';
    end if;
    if (select role from public.users where username = 'aa_oper') <> 'admin' then
        raise exception 'accounts: the role is no longer copied';
    end if;
    update public.users set is_active = true where username = 'aa_oper';
    update auth.users
       set raw_app_meta_data = raw_app_meta_data || '{"role": "operator"}'
     where email = 'aa_oper@parking.local';
    if not (select is_active from public.users where username = 'aa_oper') then
        raise exception 'accounts: a metadata change deactivated an active user';
    end if;
end $$;

do $$
begin
    -- The profile stays when it has history; its token lives up to an hour.
    delete from auth.users where email = 'aa_boss@parking.local';
    perform pg_temp.act_as('00000000-0000-0000-0000-000000019501',
                           current_setting('aa.lot')::integer);
    if public.is_platform_admin() or public.current_app_user_id() is not null then
        raise exception 'accounts: a deleted platform admin still has access';
    end if;
    if (select is_active from public.users where username = 'aa_boss') then
        raise exception 'accounts: a deleted account still counts as an active admin';
    end if;
end $$;

do $$
declare
    lot integer := current_setting('aa.lot')::integer;
begin
    perform pg_temp.act_as('00000000-0000-0000-0000-000000019500', lot);
    perform public.set_lot_member(pg_temp.uid('aa_admin2'), lot, 'operator');
    perform public.set_lot_member(pg_temp.uid('aa_admin2'), lot, 'admin');
    update public.users set is_active = false where username = 'aa_admin2';
    begin
        perform public.set_lot_member(pg_temp.uid('aa_admin'), lot, 'operator');
        raise exception 'accounts: a lot kept only a deactivated admin';
    exception when others then
        if sqlerrm not like '%LastAdminError%' then raise; end if;
    end;
end $$;

-- ===========================================================================
-- 0196: reservations and waitlist
-- ===========================================================================
do $$
declare
    lot integer := current_setting('aa.lot')::integer;
    category integer := current_setting('aa.category')::integer;
    hold jsonb;
    hint text;
begin
    perform pg_temp.act_as('00000000-0000-0000-0000-0000000195b1', lot);
    hold := public.create_reservation('AAH001', category, now() + interval '2 hours');
    begin
        perform public.create_reservation('aah 001', category, now() + interval '3 hours');
        raise exception 'reservations: one plate holds two places';
    exception when others then
        get stacked diagnostics hint = pg_exception_hint;
        if sqlerrm not like '%ReservationLimitError%'
           or hint is distinct from 'ReservationExistsError' then raise; end if;
    end;
    perform public.cancel_reservation((hold ->> 'id')::bigint);
    perform public.create_reservation('AAH001', category, now() + interval '2 hours');
    if (select count(*) from public.category_reservations
         where plate = 'AAH001' and status = 'active') <> 1 then
        raise exception 'reservations: the plate cannot reserve again after a cancel';
    end if;
end $$;

-- One lot that cannot be served does not stop the others.
insert into public.parking_lots (code, name) values ('AAM', 'Audit broken');
select set_config('aa.broken', (select id::text from public.parking_lots where code = 'AAM'), true);
insert into public.parking_settings (lot_id, name)
values (current_setting('aa.broken')::integer, 'Audit broken') on conflict (lot_id) do nothing;
insert into public.categories (lot_id, name) values (current_setting('aa.broken')::integer, 'car');
update public.parking_settings set waitlist_enabled = true
 where lot_id in (current_setting('aa.broken')::integer, current_setting('aa.lot')::integer);
create function pg_temp.break_lot() returns trigger language plpgsql as $$
begin
    if new.source = 'waitlist' and new.lot_id = current_setting('aa.broken')::integer then
        raise exception 'BrokenLot';
    end if;
    return new;
end $$;
create trigger aa_break before insert on public.category_reservations
    for each row execute function pg_temp.break_lot();
insert into public.reservation_waitlist
    (lot_id, category_id, group_name, plate, customer_name, customer_phone, wait_until)
select c.lot_id, c.id, 'car', 'AAW' || c.lot_id, 'Ana', '3001234567', now() + interval '2 hours'
  from public.categories c
 where c.lot_id in (current_setting('aa.broken')::integer, current_setting('aa.lot')::integer);
do $$
declare
    good text;
begin
    perform public.waitlist_expire();
    select status into good from public.reservation_waitlist
     where lot_id = current_setting('aa.lot')::integer;
    if good <> 'offered' then
        raise exception 'waitlist: a broken lot blocked the queue of another: %', good;
    end if;
    if (select status from public.reservation_waitlist
         where lot_id = current_setting('aa.broken')::integer) <> 'waiting' then
        raise exception 'waitlist: the broken turn was lost';
    end if;
end $$;
drop trigger aa_break on public.category_reservations;

do $$
declare
    lot integer := current_setting('aa.lot')::integer;
begin
    -- Served by a check-in, ended, and waited too long.
    update public.category_reservations set status = 'used'
     where lot_id = lot and source = 'waitlist';
    perform public.waitlist_expire();
    if (select status from public.reservation_waitlist
         where lot_id = lot) <> 'claimed' then
        raise exception 'waitlist: a used offer was not closed as claimed';
    end if;
    update public.reservation_waitlist
       set offer_until = now() - interval '1 minute'
     where lot_id = current_setting('aa.broken')::integer and status = 'offered';
    if not found then
        raise exception 'waitlist: the repaired lot was not served';
    end if;
    perform public.waitlist_expire();
    if (select w.status || ' ' || r.status
          from public.reservation_waitlist w
          join public.category_reservations r on r.id = w.reservation_id
         where w.lot_id = current_setting('aa.broken')::integer) <> 'expired expired' then
        raise exception 'waitlist: an ended offer keeps its place';
    end if;
end $$;

-- ===========================================================================
-- 0197: reports
-- ===========================================================================
insert into public.vehicles (plate, category_id)
select p, current_setting('aa.category')::integer
  from unnest(array['AAR001', 'AAR002', 'AAR003']) p;
do $$
declare
    lot integer := current_setting('aa.lot')::integer;
    category integer := current_setting('aa.category')::integer;
    pricing constant jsonb := '{"v": 1, "rule_id": 7, "rule_name": "Peak", "kind": "multiplier",
        "multiplier_bps": 12000, "surcharge_amount": 0, "floor_bps": 10000,
        "ceiling_bps": 15000, "round_to": 1, "source": "checkin"}';
    session_id integer;
    today jsonb;
    cash integer;
    report jsonb;
    -- A calendar day on both sides, whatever the hour of the run.
    d0 date := current_date - 1;
    d1 date := current_date + 1;
begin
    perform pg_temp.act_as('00000000-0000-0000-0000-0000000195a1', lot);
    -- 10000 in cash at the desk after 7000 online: the drawer got 3000.
    insert into public.parking_sessions (vehicle_id, operator_id, lot_id, category_id,
        entry_time, exit_time, status, amount_charged, online_paid_amount, payment_method)
    select id, pg_temp.uid('aa_oper'), lot, category, now(), now(), 'closed',
           10000, 7000, 'cash'
      from public.vehicles where plate = 'AAR001';
    today := public.dashboard_today();
    select (item ->> 'amount')::integer into cash
      from jsonb_array_elements(public.report_revenue(d0, d1) -> 'by_payment') item
     where item ->> 'payment_method' = 'cash';
    if (today ->> 'cash_revenue')::integer <> 3000 or cash <> 3000
       or (today ->> 'revenue')::integer <> 10000 then
        raise exception 'reports: the cash of the day has online money: % (report %)', today, cash;
    end if;

    -- Two billable hours at 5000 with +20 %: 12000, 2000 more.
    select (public.check_in('AAR002', category,
        p_client_entry_time => now() - interval '90 minutes') ->> 'id')::integer into session_id;
    alter table public.parking_sessions disable trigger trg_parking_sessions_pricing_lock_guard;
    update public.parking_sessions set pricing_lock = pricing where id = session_id;
    alter table public.parking_sessions enable trigger trg_parking_sessions_pricing_lock_guard;
    perform public.check_out(session_id);
    -- An exit older than 0197: only the lock and the gross amount.
    insert into public.parking_sessions (vehicle_id, operator_id, lot_id, category_id,
        entry_time, exit_time, status, amount_charged, gross_amount, payment_method, pricing_lock)
    select id, pg_temp.uid('aa_oper'), lot, category, now() - interval '30 minutes', now(),
           'closed', 6000, 6000, 'cash', pricing
      from public.vehicles where plate = 'AAR003';
    report := public.report_pricing_impact(d0, d1);
    if (report ->> 'extra_revenue')::integer <> 3000 or report ->> 'locked_sessions' <> '2' then
        raise exception 'reports: wrong pricing impact: %', report;
    end if;
    update public.tariffs set amount = 6000 where category_id = category;
    if public.report_pricing_impact(d0, d1) <> report then
        raise exception 'reports: a new tariff rewrote the past: %',
            public.report_pricing_impact(d0, d1);
    end if;
    update public.tariffs set active = false where category_id = category;
    if public.report_pricing_impact(d0, d1) <> report then
        raise exception 'reports: an inactive tariff rewrote the past';
    end if;
    if public.report_pricing_impact(d0 - 30, d0 - 29) -> 'by_rule' <> '[]'::jsonb then
        raise exception 'reports: an empty period has rules';
    end if;
    perform pg_temp.act_as('00000000-0000-0000-0000-0000000195b1', lot);
    begin
        perform public.report_pricing_impact(d0, d1);
        raise exception 'reports: an operator read the pricing report';
    exception when others then
        if sqlerrm not like '%AdminRequiredError%' then raise; end if;
    end;
end $$;

-- ===========================================================================
-- 0198: alerts
-- ===========================================================================
do $$
declare
    lot integer := current_setting('aa.lot')::integer;
    hub integer;
    spot integer;
    alerts integer;
begin
    insert into public.lot_devices (lot_id, kind, name, key_prefix, key_hash, last_seen_at)
    values (lot, 'sensor_hub', 'Audit hub', 'aa0000000195', repeat('a', 64),
            now() - interval '3 hours')
    returning id into hub;
    perform public.notify_offline_devices();
    perform public.notify_offline_devices();
    perform public.device_accept_request(hub, 1, now());
    update public.lot_devices set last_seen_at = now() - interval '1 hour' where id = hub;
    perform public.notify_offline_devices();
    update public.lot_devices set offline_notified_at = now() + interval '1 minute' where id = hub;
    perform public.device_accept_request(hub, 2, now());
    select count(*) into alerts from public.notifications
     where lot_id = lot and type = 'device_offline' and user_id = pg_temp.uid('aa_admin');
    if alerts <> 2 then
        raise exception 'alerts: two outages sent % alerts', alerts;
    end if;
    select count(*) into alerts from public.notifications
     where lot_id = lot and type = 'device_online' and user_id = pg_temp.uid('aa_admin');
    if alerts <> 2 then
        raise exception 'alerts: two reconnections sent % notices', alerts;
    end if;
    if exists (select 1 from public.notifications
                where type like 'device%' and user_id = pg_temp.uid('aa_oper')) then
        raise exception 'alerts: an operator got a device alert';
    end if;

    insert into public.parking_spots (lot_id, code, group_name, grid_row, grid_col)
    values (lot, 'AA1', 'heavy', 1, 1) returning id into spot;
    insert into public.bay_sensors (lot_id, hub_device_id, channel, spot_id,
                                    reported_state, reported_since, last_report_at)
    values (lot, hub, 1, spot, 'error', now(), now());
    perform public.evaluate_bay_mismatches();
    perform public.evaluate_bay_mismatches();
    select count(*) into alerts from public.notifications
     where lot_id = lot and type = 'bay_sensor_unhealthy';
    if alerts <> 1 then
        raise exception 'alerts: a faulty bay sensor sent % alerts to the active admin', alerts;
    end if;
    if exists (select 1 from public.bay_mismatches where spot_id = spot) then
        raise exception 'alerts: an unreliable sensor raised a mismatch';
    end if;
    delete from public.notifications where type = 'bay_sensor_unhealthy';
    update public.lot_devices set last_seen_at = now() - interval '1 hour' where id = hub;
    perform public.evaluate_bay_mismatches();
    if exists (select 1 from public.notifications where type = 'bay_sensor_unhealthy') then
        raise exception 'alerts: sensors of an offline hub alert one by one';
    end if;
end $$;

rollback;
