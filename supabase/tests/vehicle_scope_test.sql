-- Vehicle scope: a member reads only the vehicles their lot served.
--   0184: a pass cannot pull another lot's vehicle into scope.
--   0185: search_vehicles returns exactly what the vehicles_read policy allows.
-- Runs in one transaction and rolls back; no fixture survives.
begin;
set local timezone = 'America/Bogota';

-- --------------------------------------------------------------------------
-- Fixtures: lot A (id 1) and lot B, one admin and one operator each.
-- --------------------------------------------------------------------------
insert into auth.users (id, email, raw_app_meta_data) values
    ('00000000-0000-0000-0000-000000018400', 'vs_owner@parking.local',
     '{"role": "admin", "platform_admin": true}'),
    ('00000000-0000-0000-0000-0000000184a1', 'vs_admin_a@parking.local', '{"role": "admin"}'),
    ('00000000-0000-0000-0000-0000000184a2', 'vs_oper_a@parking.local', '{"role": "operator"}'),
    ('00000000-0000-0000-0000-0000000184b1', 'vs_admin_b@parking.local', '{"role": "admin"}'),
    ('00000000-0000-0000-0000-0000000184b2', 'vs_oper_b@parking.local', '{"role": "operator"}');

insert into public.parking_lots (code, name) values ('VSB', 'Scope lot B');
select set_config('vs.lot_b', (select id::text from public.parking_lots where code = 'VSB'), true);

delete from public.lot_members
 where user_id in (select id from public.users where username like 'vs\_%_a' or username like 'vs\_%_b');
insert into public.lot_members (user_id, lot_id, role)
select u.id,
       case when u.username like '%a' then 1 else current_setting('vs.lot_b')::integer end,
       u.role
  from public.users u
 where u.username in ('vs_admin_a', 'vs_oper_a', 'vs_admin_b', 'vs_oper_b');

insert into public.categories (lot_id, name, capacity)
values (current_setting('vs.lot_b')::integer, 'vs car', 0);
select set_config('vs.cat_b', (select id::text from public.categories where name = 'vs car'), true);

insert into public.vehicles (plate, category_id, owner_name, owner_phone, notes) values
    ('SCPA01', 1, 'Ana Secreta', '3001112222', 'private note of lot A'),
    ('SCPA02', 1, 'Aldo_Percent 100%', '3001112223', null),
    ('SCPB01', 1, 'Berta Visita', '3002223331', null),
    ('SCPB02', 1, 'Bruno Mensual', '3002223332', null),
    ('SCPB03', 1, 'Blanca Reserva', '3002223333', null),
    ('SCPB04', 1, 'Beto Barra\Inversa', '3002223334', null),
    ('SCPB05', 1, 'Bea "Comillas", SAS', '3002223335', null),
    ('SCPAB1', 1, 'Compartido Ambos', '3003334441', null),
    ('SCPNO1', 1, 'Nadie Todavia', '3004445551', null);

insert into public.parking_sessions (vehicle_id, operator_id, lot_id, entry_time, exit_time, status, amount_charged)
select v.id, (select id from public.users where username = 'vs_owner'),
       1, now() - interval '3 days', now() - interval '2 days', 'closed', 1000
  from public.vehicles v where v.plate in ('SCPA01', 'SCPA02', 'SCPAB1');
insert into public.parking_sessions (vehicle_id, operator_id, lot_id, entry_time, exit_time, status, amount_charged)
select v.id, (select id from public.users where username = 'vs_owner'),
       current_setting('vs.lot_b')::integer, now() - interval '3 days', now() - interval '2 days', 'closed', 1000
  from public.vehicles v, generate_series(1, 2)
 where v.plate in ('SCPB01', 'SCPB04', 'SCPB05', 'SCPAB1');
insert into public.monthly_passes (vehicle_id, lot_id, start_date, end_date, amount)
select v.id, current_setting('vs.lot_b')::integer, current_date - 1, current_date + 29, 80000
  from public.vehicles v where v.plate = 'SCPB02';
insert into public.category_reservations (plate, category_id, lot_id, reserved_until)
values ('SCPB03', current_setting('vs.cat_b')::integer,
        current_setting('vs.lot_b')::integer, now() + interval '1 hour');

select set_config('vs.v_' || lower(plate), id::text, true)
  from public.vehicles where plate like 'SCP%';

create function pg_temp.act_as(p_user text, p_lot integer) returns void
language sql as $$
    select set_config('request.jwt.claim.sub', p_user, true),
           set_config('request.headers',
                      case when p_lot is null then '{}'
                           else jsonb_build_object('x-lot-id', p_lot)::text end, true);
$$;

-- ===========================================================================
-- 0184: monthly_passes.vehicle_id must be a vehicle the seller can already see
-- ===========================================================================
select pg_temp.act_as('00000000-0000-0000-0000-0000000184b1', current_setting('vs.lot_b')::integer);
set local role authenticated;

-- Security: an unseen vehicle of another lot, an unvisited vehicle and an id
-- that does not exist are refused with the same answer, one by one or in bulk.
do $$
declare
    lot integer := current_setting('vs.lot_b')::integer;
    target integer;
    answers text[] := '{}';
begin
    foreach target in array array[
        current_setting('vs.v_scpa01')::integer,
        current_setting('vs.v_scpno1')::integer,
        2000000000
    ] loop
        begin
            insert into public.monthly_passes (vehicle_id, lot_id, start_date, end_date, amount)
            values (target, lot, current_date, current_date + 30, 1000);
            answers := answers || 'accepted'::text;
        exception when others then
            answers := answers || (sqlstate || ' ' || sqlerrm);
        end;
    end loop;
    if answers[1] not like '42501 %' or answers[1] <> answers[2] or answers[1] <> answers[3] then
        raise exception 'scope: a pass for an unseen vehicle answered %', answers;
    end if;
    begin
        insert into public.monthly_passes (vehicle_id, lot_id, start_date, end_date, amount)
        select x, lot, current_date, current_date + 30, 1000
          from unnest(array[current_setting('vs.v_scpb01')::integer,
                            current_setting('vs.v_scpa01')::integer,
                            current_setting('vs.v_scpa01')::integer]) as x;
        raise exception 'scope: a bulk insert smuggled an unseen vehicle';
    exception when insufficient_privilege then null;
    end;
    if exists (select 1 from public.vehicles where plate = 'SCPA01') then
        raise exception 'scope: lot B reads a vehicle only lot A served';
    end if;
end $$;

-- Security: re-pointing an own pass is the same trick.
do $$
begin
    begin
        update public.monthly_passes
           set vehicle_id = current_setting('vs.v_scpa01')::integer
         where vehicle_id = current_setting('vs.v_scpb02')::integer;
        raise exception 'scope: an own pass was re-pointed to an unseen vehicle';
    exception when insufficient_privilege then null;
    end;
    if exists (select 1 from public.vehicles where owner_phone = '3001112222') then
        raise exception 'scope: lot B reads the owner phone lot A registered';
    end if;
end $$;

-- Success: a sale to any vehicle the lot can read (visit, previous pass or
-- reservation), inserted and read back in one statement like PostgREST does.
do $$
declare
    lot integer := current_setting('vs.lot_b')::integer;
    target text;
    pass_id integer;
begin
    foreach target in array array['SCPB01', 'SCPB02', 'SCPB03', 'SCPAB1'] loop
        insert into public.monthly_passes (vehicle_id, lot_id, start_date, end_date, amount)
        select v.id, lot, current_date + 40, current_date + 70, 80000
          from public.vehicles v where v.plate = target
        returning id into pass_id;
        if pass_id is null then
            raise exception 'scope: the pass for % was not sold', target;
        end if;
    end loop;
    -- Editing keeps the vehicle; correcting it to another served one is fine.
    update public.monthly_passes set amount = 90000, active = false where id = pass_id;
    if not found then
        raise exception 'scope: an own pass could not be edited';
    end if;
    update public.monthly_passes
       set vehicle_id = current_setting('vs.v_scpb01')::integer where id = pass_id;
    if not found then
        raise exception 'scope: a pass could not move to another served vehicle';
    end if;
    delete from public.monthly_passes where id = pass_id;
    if not found then
        raise exception 'scope: an own pass could not be deleted';
    end if;
end $$;

-- Failure: an own pass is still editable when nothing but the pass itself
-- keeps the vehicle in scope.
do $$
begin
    update public.monthly_passes set amount = 81000
     where vehicle_id = current_setting('vs.v_scpb02')::integer;
    if not found then
        raise exception 'scope: a pass-only vehicle lost its pass edits';
    end if;
end $$;

-- Success: a car new to lot B (known to lot A) checks in and buys a pass.
do $$
declare
    pass_id integer;
begin
    perform public.check_in('SCPA02', current_setting('vs.cat_b')::integer);
    insert into public.monthly_passes (vehicle_id, lot_id, start_date, end_date, amount)
    select v.id, current_setting('vs.lot_b')::integer, current_date, current_date + 30, 80000
      from public.vehicles v where v.plate = 'SCPA02'
    returning id into pass_id;
    if pass_id is null then
        raise exception 'scope: a checked-in car could not buy a pass';
    end if;
end $$;

-- Success: the exact columns the app sends (no lot_id: the default is lot 1).
select pg_temp.act_as('00000000-0000-0000-0000-0000000184a1', 1);
do $$
declare
    pass_id integer;
begin
    insert into public.monthly_passes
        (vehicle_id, start_date, end_date, amount, auto_renew, auto_renew_payment_method)
    select v.id, current_date, current_date + 30, 80000, false, 'cash'
      from public.vehicles v where v.plate = 'SCPA01'
    returning id into pass_id;
    if pass_id is null then
        raise exception 'scope: the sale the app makes was refused';
    end if;
end $$;
select pg_temp.act_as('00000000-0000-0000-0000-0000000184b1', current_setting('vs.lot_b')::integer);

-- Security: operators still sell nothing, and no lot sells for another.
do $$
begin
    begin
        insert into public.monthly_passes (vehicle_id, lot_id, start_date, end_date, amount)
        values (current_setting('vs.v_scpb01')::integer, 1, current_date, current_date + 30, 1000);
        raise exception 'scope: the admin of lot B sold a pass of lot A';
    exception when insufficient_privilege then null;
    end;
end $$;
select pg_temp.act_as('00000000-0000-0000-0000-0000000184b2', current_setting('vs.lot_b')::integer);
do $$
begin
    begin
        insert into public.monthly_passes (vehicle_id, lot_id, start_date, end_date, amount)
        values (current_setting('vs.v_scpb01')::integer, current_setting('vs.lot_b')::integer,
                current_date, current_date + 30, 1000);
        raise exception 'scope: an operator sold a pass';
    exception when insufficient_privilege then null;
    end;
end $$;

-- Success: the platform admin registers a car in the registry and sells it a
-- pass before any visit (insert + read back, as the registry page does).
select pg_temp.act_as('00000000-0000-0000-0000-000000018400', current_setting('vs.lot_b')::integer);
do $$
declare
    vehicle integer;
    pass_id integer;
begin
    insert into public.vehicles (plate, category_id)
    values ('SCPNEW', current_setting('vs.cat_b')::integer) returning id into vehicle;
    insert into public.monthly_passes (vehicle_id, lot_id, start_date, end_date, amount)
    values (vehicle, current_setting('vs.lot_b')::integer, current_date - 31, current_date - 1, 80000)
    returning id into pass_id;
    update public.monthly_passes set auto_renew = true where id = pass_id;
end $$;
reset role;

-- Success: the renewal job (definer) is not subject to the seller's scope.
do $$
begin
    perform public.renew_monthly_passes();
    if (select count(*) from public.monthly_passes mp
          join public.vehicles v on v.id = mp.vehicle_id where v.plate = 'SCPNEW') <> 2 then
        raise exception 'scope: the renewal job no longer renews';
    end if;
end $$;

-- ===========================================================================
-- 0185: search_vehicles
-- ===========================================================================

-- What the app reads today: the RLS-filtered table with the same filter.
create function pg_temp.via_policy(p_term text) returns jsonb
language sql as $$
    with pattern as (
        select '%' || replace(replace(replace(coalesce(btrim(p_term), ''),
                   '\', '\\'), '%', '\%'), '_', '\_') || '%' as value
    )
    select jsonb_build_object(
        'total', count(*),
        'items', coalesce(jsonb_agg(jsonb_build_object(
            'id', v.id, 'plate', v.plate, 'category_id', v.category_id,
            'color', v.color, 'brand', v.brand, 'owner_phone', v.owner_phone,
            'owner_name', v.owner_name, 'version', v.version) order by v.id), '[]'::jsonb))
      from public.vehicles v, pattern
     where btrim(coalesce(p_term, '')) = ''
        or v.plate ilike pattern.value
        or v.owner_name ilike pattern.value
        or v.owner_phone ilike pattern.value;
$$;

create temp table vs_callers (sub text, lot integer) on commit drop;
insert into vs_callers values
    ('00000000-0000-0000-0000-0000000184a1', 1),
    ('00000000-0000-0000-0000-0000000184a2', 1),
    ('00000000-0000-0000-0000-0000000184b1', current_setting('vs.lot_b')::integer),
    ('00000000-0000-0000-0000-0000000184b2', current_setting('vs.lot_b')::integer),
    ('00000000-0000-0000-0000-000000018400', current_setting('vs.lot_b')::integer),
    ('00000000-0000-0000-0000-000000018400', null);
grant select on vs_callers to authenticated;
set local role authenticated;

-- Success: for every caller and term, the RPC equals the policy. If someone
-- changes vehicle_in_current_lot and not the RPC (or the reverse), this fails.
do $$
declare
    caller record;
    term text;
    expected jsonb;
    got jsonb;
begin
    for caller in select * from vs_callers loop
        perform pg_temp.act_as(caller.sub, caller.lot);
        foreach term in array array[
            null, '', '  ', 'scp', 'SCPA', 'pb0', ' SCPB01 ', '01', 'A', 'secreta',
            'ana sec', '300', '222333', 'compartido', 'SCPNO1', 'zzz', '%', '_',
            '100%', 'o_p', '\', 'a\i', '"', '", sas', '*', ',', '(', ''''
        ] loop
            expected := pg_temp.via_policy(term);
            got := public.search_vehicles(term, 1000, 0);
            if got is distinct from expected then
                raise exception 'search: caller % lot % term [%]: rpc % policy %',
                    caller.sub, caller.lot, term, got, expected;
            end if;
        end loop;
    end loop;
end $$;

-- Security: lot B gets neither rows nor counts of lot A, not even a hint.
do $$
declare
    term text;
begin
    perform pg_temp.act_as('00000000-0000-0000-0000-0000000184b2', current_setting('vs.lot_b')::integer);
    foreach term in array array['SCPA01', 'secreta', '3001112222', 'SCPNO1', 'nadie'] loop
        if public.search_vehicles(term) <> '{"total": 0, "items": []}'::jsonb then
            raise exception 'search: lot B found [%]: %', term, public.search_vehicles(term);
        end if;
    end loop;
    if public.search_vehicles('SCPB')::text ~ 'notes|blacklist|created' then
        raise exception 'search: the RPC returns more than the list shows';
    end if;
end $$;

-- Security: wildcards in the term are literal characters.
do $$
begin
    perform pg_temp.act_as('00000000-0000-0000-0000-0000000184a2', 1);
    if (public.search_vehicles('100%') ->> 'total')::integer <> 1
       or (public.search_vehicles('Aldo_') ->> 'total')::integer <> 1
       or (public.search_vehicles('Ana_Secreta') ->> 'total')::integer <> 0
       or (public.search_vehicles('SCP%01') ->> 'total')::integer <> 0 then
        raise exception 'search: a LIKE wildcard in the term was not escaped';
    end if;
    perform pg_temp.act_as('00000000-0000-0000-0000-0000000184b2', current_setting('vs.lot_b')::integer);
    if (public.search_vehicles('Barra\Inv') ->> 'total')::integer <> 1 then
        raise exception 'search: a backslash in the term was not escaped';
    end if;
end $$;

-- Success: pages are ordered by id, disjoint, and share one total.
do $$
declare
    whole jsonb;
    page jsonb;
    ids jsonb := '[]'::jsonb;
    step integer;
begin
    whole := public.search_vehicles('SCPB', 1000, 0);
    if (whole ->> 'total')::integer <> 5 then
        raise exception 'search: expected the 5 cars of lot B, got %', whole;
    end if;
    for step in 0..2 loop
        page := public.search_vehicles('SCPB', 2, step * 2);
        if page -> 'total' <> whole -> 'total' then
            raise exception 'search: page % has another total: %', step, page;
        end if;
        ids := ids || (page -> 'items');
    end loop;
    if ids <> whole -> 'items' then
        raise exception 'search: the pages do not add up to the list: %', ids;
    end if;
    -- Failure: past the end is an empty page that keeps the total; nonsense
    -- paging is clamped instead of raising.
    if public.search_vehicles('SCPB', 2, 50) <> '{"total": 5, "items": []}'::jsonb then
        raise exception 'search: past the end: %', public.search_vehicles('SCPB', 2, 50);
    end if;
    if jsonb_array_length(public.search_vehicles('SCPB', -3, -9) -> 'items') <> 1
       or jsonb_array_length(public.search_vehicles('SCPB', null, null) -> 'items') <> 5 then
        raise exception 'search: the paging arguments were not clamped';
    end if;
end $$;

-- Security: no header, a lot the caller does not belong to, no session.
do $$
declare
    attempt record;
begin
    for attempt in
        select * from (values
            ('00000000-0000-0000-0000-0000000184b2', null::integer, 'LotRequiredError'),
            ('00000000-0000-0000-0000-0000000184b2', 1, 'LotRequiredError'),
            ('', 1, 'InvalidTokenError')) as t(sub, lot, error)
    loop
        perform pg_temp.act_as(attempt.sub, attempt.lot);
        begin
            perform public.search_vehicles('SCP');
            raise exception 'search: answered without %', attempt.error;
        exception when others then
            if sqlerrm <> attempt.error then raise; end if;
        end;
    end loop;
end $$;
reset role;

do $$
begin
    if has_function_privilege('anon', 'public.search_vehicles(text,integer,integer)', 'execute')
       or not has_function_privilege('authenticated', 'public.search_vehicles(text,integer,integer)', 'execute') then
        raise exception 'search: wrong grants';
    end if;
end $$;

rollback;
