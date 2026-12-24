-- A lot other than lot 1 is configured and sells from the app.
--   0188: a direct insert without lot_id lands in the lot of the request.
--   0189: a lot admin registers a vehicle and reads it back.
--   0190: a pass can only renew a pass of its own lot.
-- Runs in one transaction and rolls back; no fixture survives.
begin;
set local timezone = 'America/Bogota';

-- --------------------------------------------------------------------------
-- Fixtures: lot 1 and lot B, one admin each, an operator in B and the owner.
-- --------------------------------------------------------------------------
insert into auth.users (id, email, raw_app_meta_data) values
    ('00000000-0000-0000-0000-000000018800', 'sl_owner@parking.local',
     '{"role": "admin", "platform_admin": true}'),
    ('00000000-0000-0000-0000-0000000188a1', 'sl_admin_a@parking.local', '{"role": "admin"}'),
    ('00000000-0000-0000-0000-0000000188b1', 'sl_admin_b@parking.local', '{"role": "admin"}'),
    ('00000000-0000-0000-0000-0000000188b2', 'sl_oper_b@parking.local', '{"role": "operator"}');

create function pg_temp.act_as(p_user text, p_lot integer) returns void
language sql as $$
    select set_config('request.jwt.claim.sub', p_user, true),
           set_config('request.headers',
                      case when p_lot is null then '{}'
                           else jsonb_build_object('x-lot-id', p_lot)::text end, true);
$$;

-- The lot is created the way the app does it.
select pg_temp.act_as('00000000-0000-0000-0000-000000018800', 1);
set local role authenticated;
select set_config('sl.lot_b', public.create_lot('SLB', 'Second lot') ->> 'id', true);
reset role;

delete from public.lot_members
 where user_id in (select id from public.users
                    where username in ('sl_admin_a', 'sl_admin_b', 'sl_oper_b'));
insert into public.lot_members (user_id, lot_id, role)
select u.id,
       case when u.username = 'sl_admin_a' then 1
            else current_setting('sl.lot_b')::integer end,
       u.role
  from public.users u
 where u.username in ('sl_admin_a', 'sl_admin_b', 'sl_oper_b');

-- A category of lot 1 with the name lot B will also use.
insert into public.categories (lot_id, name) values (1, 'sl car');
-- A plate only lot 1 served, with data lot B must not see.
insert into public.vehicles (plate, category_id, owner_name, owner_phone, notes)
select 'SLAA01', id, 'Ana Privada', '3009998877', 'private note of lot A'
  from public.categories where lot_id = 1 and name = 'sl car';
insert into public.parking_sessions
    (vehicle_id, operator_id, lot_id, entry_time, exit_time, status, amount_charged)
select v.id, u.id, 1, now() - interval '3 days', now() - interval '2 days', 'closed', 1000
  from public.vehicles v, public.users u
 where v.plate = 'SLAA01' and u.username = 'sl_owner';
insert into public.monthly_passes (vehicle_id, lot_id, start_date, end_date, amount, auto_renew)
select id, 1, current_date - 40, current_date - 10, 70000, true
  from public.vehicles where plate = 'SLAA01';
select set_config('sl.pass_a', (
    select mp.id::text from public.monthly_passes mp
      join public.vehicles v on v.id = mp.vehicle_id where v.plate = 'SLAA01'), true);

-- ===========================================================================
-- 0188 + 0189: the admin of lot B sets up the lot and sells, with exactly the
-- columns the app sends (no lot_id) and the read back PostgREST adds.
-- ===========================================================================
select pg_temp.act_as('00000000-0000-0000-0000-0000000188b1', current_setting('sl.lot_b')::integer);
set local role authenticated;

do $$
declare
    lot integer := current_setting('sl.lot_b')::integer;
    category public.categories%rowtype;
    tariff public.tariffs%rowtype;
    vehicle public.vehicles%rowtype;
    pass public.monthly_passes%rowtype;
begin
    insert into public.categories (name) values ('sl car') returning * into category;
    if category.lot_id <> lot then
        raise exception 'second lot: the category landed in lot %', category.lot_id;
    end if;
    insert into public.tariffs (category_id, type, amount, start_time, end_time)
    values (category.id, 'hourly', 3000, null, null) returning * into tariff;
    if tariff.lot_id <> lot then
        raise exception 'second lot: the tariff landed in lot %', tariff.lot_id;
    end if;
    insert into public.vehicles (plate, category_id, color, brand, owner_phone, owner_name)
    values ('SLBB01', category.id, 'red', 'Mazda', '3001234567', 'Berta Nueva')
    returning * into vehicle;
    if vehicle.id is null or vehicle.owner_name <> 'Berta Nueva' then
        raise exception 'second lot: the vehicle was not read back: %', vehicle;
    end if;
    insert into public.monthly_passes
        (vehicle_id, start_date, end_date, amount, auto_renew, auto_renew_payment_method)
    values (vehicle.id, current_date, current_date + 30, 80000, false, 'cash')
    returning * into pass;
    if pass.lot_id <> lot then
        raise exception 'second lot: the pass landed in lot %', pass.lot_id;
    end if;
end $$;

-- Failure: a second category with the same name in the same lot.
do $$
begin
    begin
        insert into public.categories (name) values ('sl car');
        raise exception 'second lot: a duplicate category was accepted';
    exception when unique_violation then null;
    end;
end $$;

-- Success: a car registered and never seen again is in every read path of the
-- lot, can be edited, checks in, and pays the tariff of the lot.
do $$
declare
    category integer := (select id from public.categories where name = 'sl car');
    vehicle integer;
    edited jsonb;
begin
    insert into public.vehicles (plate, category_id, owner_phone)
    values ('SLBB02', category, '3001234568') returning id into vehicle;
    if not public.vehicle_in_current_lot(vehicle, 'SLBB02')
       or not exists (select 1 from public.vehicles where plate = 'SLBB02')
       or (public.search_vehicles('SLBB02') ->> 'total')::integer <> 1
       or public.vehicle_history('SLBB02') ->> 'plate' <> 'SLBB02' then
        raise exception 'second lot: a registered car is missing from a read path';
    end if;
    edited := public.update_vehicle_details(vehicle, '{"color": "blue"}', 1);
    if edited ->> 'color' <> 'blue' then
        raise exception 'second lot: a registered car could not be edited: %', edited;
    end if;
    perform public.check_in('SLBB02');
end $$;

-- Failure: a plate this lot already reads is a plain duplicate.
do $$
begin
    begin
        insert into public.vehicles (plate, category_id)
        select 'SLBB01', id from public.categories where name = 'sl car';
        raise exception 'second lot: a duplicate plate was accepted';
    exception when unique_violation then null;
    end;
end $$;

-- Security: registering a plate of another lot gives nothing away and changes
-- nothing; it does not enter the scope of the lot either.
do $$
declare
    detail text;
begin
    begin
        insert into public.vehicles (plate, category_id, owner_name, notes)
        select 'SLAA01', id, 'Someone Else', 'overwritten'
          from public.categories where name = 'sl car';
        raise exception 'second lot: a known plate was registered again';
    exception when unique_violation then
        get stacked diagnostics detail = pg_exception_detail;
        if (sqlerrm || detail) ~ 'Ana|300999|private' then
            raise exception 'second lot: the refusal leaks data: % %', sqlerrm, detail;
        end if;
    end;
    if exists (select 1 from public.vehicles where plate = 'SLAA01')
       or (public.search_vehicles('SLAA01') ->> 'total')::integer <> 0 then
        raise exception 'second lot: the attempt pulled the car into scope';
    end if;
end $$;

-- Security: no row for another lot, however it is spelled.
do $$
declare
    statement text;
begin
    foreach statement in array array[
        $q$insert into public.categories (name, lot_id) values ('sl forged', 1)$q$,
        $q$insert into public.vehicles (plate, category_id, registered_lot_id)
           select 'SLFORG', id, 1 from public.categories where name = 'sl car'$q$,
        $q$insert into public.vehicles (plate, category_id, registered_lot_id)
           select 'SLFORG', id, null from public.categories where name = 'sl car'$q$
    ] loop
        begin
            execute statement;
            raise exception 'second lot: accepted %', statement;
        exception when insufficient_privilege then null;
        end;
    end loop;
end $$;

-- Security: a header of a lot the caller does not belong to, or no header.
do $$
declare
    header integer;
begin
    foreach header in array array[1, null]::integer[] loop
        perform pg_temp.act_as('00000000-0000-0000-0000-0000000188b1', header);
        begin
            insert into public.categories (name) values ('sl forged');
            raise exception 'second lot: accepted header %', header;
        exception when others then
            if sqlerrm <> 'LotRequiredError' then raise; end if;
        end;
        begin
            insert into public.vehicles (plate, category_id) values ('SLFORG', 1);
            raise exception 'second lot: registered with header %', header;
        exception when insufficient_privilege then null;
                  when others then
            if sqlerrm <> 'LotRequiredError' then raise; end if;
        end;
    end loop;
end $$;

-- Security: an operator still configures and registers nothing.
select pg_temp.act_as('00000000-0000-0000-0000-0000000188b2', current_setting('sl.lot_b')::integer);
do $$
declare
    statement text;
begin
    foreach statement in array array[
        $q$insert into public.categories (name) values ('sl oper')$q$,
        $q$insert into public.vehicles (plate, category_id)
           select 'SLOPER', id from public.categories where name = 'sl car'$q$
    ] loop
        begin
            execute statement;
            raise exception 'second lot: an operator ran %', statement;
        exception when insufficient_privilege then null;
        end;
    end loop;
end $$;

-- Security: a car lot B registered and never served stays out of lot 1.
select pg_temp.act_as('00000000-0000-0000-0000-0000000188a1', 1);
do $$
declare
    vehicle integer := (current_setting('sl.pass_a')::integer);
begin
    if exists (select 1 from public.vehicles where plate = 'SLBB01')
       or (public.search_vehicles('SLBB01') ->> 'total')::integer <> 0 then
        raise exception 'second lot: lot 1 reads a car lot B registered';
    end if;
end $$;
reset role;
select set_config('sl.car_b', (select id::text from public.vehicles where plate = 'SLBB01'), true);
set local role authenticated;
do $$
begin
    begin
        perform public.update_vehicle_details(
            current_setting('sl.car_b')::integer, '{"color": "x"}', null);
        raise exception 'second lot: lot 1 edited a car lot B registered';
    exception when others then
        if sqlerrm <> 'VehicleNotFoundError' then raise; end if;
    end;
end $$;

-- Success: lot 1 keeps working as before.
do $$
declare
    landed integer;
begin
    insert into public.categories (name) values ('sl moto') returning lot_id into landed;
    if landed <> 1 then
        raise exception 'second lot: a category of lot 1 landed in lot %', landed;
    end if;
end $$;

-- Success: the platform admin writes in the active lot, not in lot 1.
select pg_temp.act_as('00000000-0000-0000-0000-000000018800', current_setting('sl.lot_b')::integer);
do $$
declare
    lot integer := current_setting('sl.lot_b')::integer;
    category public.categories%rowtype;
    landed integer;
begin
    insert into public.categories (name) values ('sl truck') returning * into category;
    insert into public.tariffs (category_id, type, amount)
    values (category.id, 'daily', 9000) returning lot_id into landed;
    if category.lot_id <> lot or landed <> lot then
        raise exception 'second lot: the platform admin wrote in % and %', category.lot_id, landed;
    end if;
end $$;
-- ... and still registers a vehicle without any header.
select pg_temp.act_as('00000000-0000-0000-0000-000000018800', null);
do $$
declare
    vehicle integer;
begin
    insert into public.vehicles (plate, category_id)
    values ('SLNOLOT', (select c.id from public.vehicles v
                          join lateral (select v.category_id as id) c on true
                         where v.plate = 'SLBB01'))
    returning id into vehicle;
    if vehicle is null then
        raise exception 'second lot: the platform admin could not register a car';
    end if;
end $$;
reset role;

-- Success: rows written by the server without a user (seed, cron, restore) keep
-- the old default, whatever header happens to be set.
do $$
declare
    landed integer;
    registered integer;
begin
    perform pg_temp.act_as('', current_setting('sl.lot_b')::integer);
    insert into public.categories (name) values ('sl seed') returning lot_id into landed;
    insert into public.vehicles (plate, category_id)
    select 'SLSEED', id from public.categories where name = 'sl seed'
    returning registered_lot_id into registered;
    if landed <> 1 or registered is not null then
        raise exception 'second lot: a server write landed in % / %', landed, registered;
    end if;
end $$;

-- Security: a check-in (definer) replayed for lot B while lot 1 is active does
-- not register the car in lot 1.
insert into public.lot_members (user_id, lot_id, role)
select id, 1, 'operator' from public.users where username = 'sl_oper_b';
select pg_temp.act_as('00000000-0000-0000-0000-0000000188b2', 1);
select set_config('sl.cat_b', (
    select id::text from public.categories
     where name = 'sl car' and lot_id = current_setting('sl.lot_b')::integer), true);
set local role authenticated;
do $$
begin
    perform public.check_in('SLREPL', current_setting('sl.cat_b')::integer,
                            p_lot_id => current_setting('sl.lot_b')::integer);
    if exists (select 1 from public.vehicles where plate = 'SLREPL') then
        raise exception 'second lot: a replayed check-in registered the car in the active lot';
    end if;
end $$;
reset role;

-- ===========================================================================
-- 0190: renewed_from_id must be a pass of the same lot
-- ===========================================================================
select pg_temp.act_as('00000000-0000-0000-0000-0000000188b1', current_setting('sl.lot_b')::integer);
set local role authenticated;
do $$
declare
    car integer := current_setting('sl.car_b')::integer;
    own integer := (select id from public.monthly_passes where vehicle_id = car);
    child integer;
    target integer;
    answers text[] := '{}';
begin
    -- Security: a pass of lot 1 and an id that does not exist answer alike.
    foreach target in array array[current_setting('sl.pass_a')::integer, 2000000000] loop
        begin
            insert into public.monthly_passes
                (vehicle_id, start_date, end_date, amount, renewed_from_id)
            values (car, current_date + 31, current_date + 60, 1000, target);
            answers := answers || 'accepted'::text;
        exception when others then
            answers := answers || (sqlstate || ' ' || sqlerrm);
        end;
        begin
            update public.monthly_passes set renewed_from_id = target where id = own;
            answers := answers || 'accepted'::text;
        exception when others then
            answers := answers || (sqlstate || ' ' || sqlerrm);
        end;
    end loop;
    if array(select distinct unnest(answers)) <> array['P0001 PassNotFoundError'] then
        raise exception 'renewal: a pass of another lot answered %', answers;
    end if;
    -- Success: a renewal of an own pass.
    insert into public.monthly_passes
        (vehicle_id, start_date, end_date, amount, renewed_from_id)
    values (car, current_date + 31, current_date + 60, 80000, own) returning id into child;
    if child is null then
        raise exception 'renewal: an own pass could not be renewed';
    end if;
end $$;
reset role;

-- Success: nothing blocks the renewal of lot 1.
do $$
begin
    perform public.renew_monthly_passes();
    if not exists (select 1 from public.monthly_passes
                    where renewed_from_id = current_setting('sl.pass_a')::integer
                      and lot_id = 1) then
        raise exception 'renewal: the pass of lot 1 was not renewed';
    end if;
end $$;

rollback;
