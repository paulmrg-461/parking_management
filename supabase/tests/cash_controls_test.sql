-- Cash controls: withdrawal limit (0191), exits only an admin may close (0192)
-- and the notice of back-dated exits (0193). Own transaction and fixtures.
-- Independent of the hour: hourly tariff only, and the cases that need a given
-- local hour or day choose the lot's time zone instead of the time.
begin;

insert into auth.users (id, email, raw_app_meta_data) values
    ('00000000-0000-0000-0000-00000000cc01', 'cc-admin@parking.local', '{"role": "operator"}'),
    ('00000000-0000-0000-0000-00000000cc02', 'cc-ana@parking.local', '{"role": "operator"}'),
    ('00000000-0000-0000-0000-00000000cc03', 'cc-beto@parking.local', '{"role": "operator"}'),
    ('00000000-0000-0000-0000-00000000cc04', 'cc-owner@parking.local',
     '{"role": "admin", "platform_admin": "true"}'),
    ('00000000-0000-0000-0000-00000000cc05', 'cc-admin2@parking.local', '{"role": "operator"}');

create function pg_temp.uid(p_who text) returns integer language sql as $$
    select id from public.users where username = 'cc-' || p_who
$$;
create function pg_temp.lot(p_code text) returns integer language sql as $$
    select id from public.parking_lots where code = p_code
$$;
create function pg_temp.act(p_who text, p_lot text default 'CC1') returns void
language plpgsql as $$
begin
    perform set_config('request.jwt.claim.sub',
        (select auth_user_id::text from public.users where username = 'cc-' || p_who), true);
    perform set_config('request.headers',
        jsonb_build_object('x-lot-id', pg_temp.lot(p_lot))::text, true);
end $$;
create function pg_temp.eq(p_label text, p_actual anyelement, p_expected anyelement)
returns void language plpgsql as $$
begin
    if p_actual is distinct from p_expected then
        raise exception 'cash: %: expected %, got %', p_label, p_expected, p_actual;
    end if;
end $$;
-- The error as "message|hint|detail".
create function pg_temp.error_of(p_sql text) returns text language plpgsql as $$
declare
    hint_text text;
    detail_text text;
begin
    execute p_sql;
    return 'no error';
exception when others then
    get stacked diagnostics hint_text = pg_exception_hint, detail_text = pg_exception_detail;
    return sqlerrm || '|' || hint_text || '|' || detail_text;
end $$;

do $$
declare
    lot integer;
    category integer;
begin
    insert into public.parking_lots (code, name) values ('CC1', 'Cash 1'), ('CC2', 'Cash 2');
    insert into public.parking_settings (lot_id, name)
    select id, name from public.parking_lots where code in ('CC1', 'CC2')
    on conflict (lot_id) do nothing;
    delete from public.lot_members where user_id in (
        select id from public.users where username like 'cc-%');
    -- Beto administers lot 2 and is an operator of lot 1.
    insert into public.lot_members (lot_id, user_id, role) values
        (pg_temp.lot('CC1'), pg_temp.uid('admin'), 'admin'),
        (pg_temp.lot('CC1'), pg_temp.uid('admin2'), 'admin'),
        (pg_temp.lot('CC1'), pg_temp.uid('ana'), 'operator'),
        (pg_temp.lot('CC1'), pg_temp.uid('beto'), 'operator'),
        (pg_temp.lot('CC2'), pg_temp.uid('beto'), 'admin');
    foreach lot in array array[pg_temp.lot('CC1'), pg_temp.lot('CC2')] loop
        insert into public.categories (name, lot_id) values ('cc-car', lot) returning id into category;
        insert into public.tariffs (category_id, lot_id, type, amount)
        values (category, lot, 'hourly', 5000);
    end loop;
end $$;

-- An open stay that started `p_ago` ago (90 minutes = 2 hours = 10000).
create function pg_temp.stay(p_plate text, p_ago interval default '90 minutes', p_lot text default 'CC1')
returns integer language plpgsql as $$
declare
    result integer;
    category integer := (select id from public.categories
                          where name = 'cc-car' and lot_id = pg_temp.lot(p_lot));
begin
    insert into public.vehicles (plate, category_id) values (p_plate, category)
    on conflict (plate) do nothing;
    insert into public.parking_sessions (vehicle_id, operator_id, lot_id, status, entry_time, category_id)
    select v.id, pg_temp.uid('ana'), pg_temp.lot(p_lot), 'open', now() - p_ago, category
      from public.vehicles v where v.plate = p_plate
    returning id into result;
    return result;
end $$;
create function pg_temp.pass_for(p_plate text, p_start date, p_end date) returns void
language sql as $$
    insert into public.monthly_passes (vehicle_id, start_date, end_date, amount, lot_id)
    select id, p_start, p_end, 100000, pg_temp.lot('CC1') from public.vehicles where plate = p_plate
$$;
create function pg_temp.is_open(p_session integer) returns boolean language sql as $$
    select status = 'open' from public.parking_sessions where id = p_session
$$;

-- ---------------------------------------------------------------------------
-- 1. Withdrawals (0191)
-- ---------------------------------------------------------------------------
do $$
declare
    shift bigint;
    totals jsonb;
    first jsonb;
    refused constant text := 'InvalidCashMovementAmount|WithdrawalExceedsCashError|';
begin
    perform pg_temp.act('ana');
    shift := (public.open_shift(10000) ->> 'id')::bigint;

    -- Security: over the expected cash, also by one and also for an admin.
    perform pg_temp.eq('one over is refused',
        pg_temp.error_of($q$select public.add_cash_movement('withdrawal', 10001, 'x')$q$),
        refused || '10000');
    perform pg_temp.eq('a refused withdrawal leaves no row',
        (select count(*)::integer from public.cash_movements where shift_id = shift), 0);

    -- The limit is the expected cash of the shift page: float + cash sales
    -- (never card) + deposits - withdrawals.
    perform public.check_out(pg_temp.stay('CCW001'));
    perform public.check_out(pg_temp.stay('CCW002'), p_payment_method => 'transfer');
    perform public.add_cash_movement('deposit', 3000, 'base');
    first := public.add_cash_movement('withdrawal', 20000, 'banco', 'cc-wd-1');
    perform pg_temp.eq('expected after a withdrawal', (first ->> 'expected_cash')::integer, 3000);
    perform pg_temp.eq('the refusal names the page figure',
        pg_temp.error_of($q$select public.add_cash_movement('withdrawal', 3001, 'x')$q$),
        refused || (public.current_shift() ->> 'expected_cash'));

    -- Success: exactly all of it.
    perform pg_temp.eq('all the cash can leave',
        (public.add_cash_movement('withdrawal', 3000, 'banco') ->> 'expected_cash')::integer, 0);
    perform pg_temp.eq('an empty drawer gives nothing',
        pg_temp.error_of($q$select public.add_cash_movement('withdrawal', 1, 'x')$q$),
        refused || '0');

    -- A retry of an accepted one replays, though it no longer fits.
    perform pg_temp.eq('the retry replays',
        public.add_cash_movement('withdrawal', 20000, 'banco', 'cc-wd-1'), first);
    perform pg_temp.eq('the retry writes nothing',
        (select count(*)::integer from public.cash_movements where shift_id = shift), 3);
    -- A refused key is free again: the same attempt passes once there is cash.
    perform pg_temp.error_of($q$select public.add_cash_movement('withdrawal', 500, 'x', 'cc-wd-2')$q$);
    perform public.add_cash_movement('deposit', 500, 'base');
    perform pg_temp.eq('a refused attempt can be retried',
        (public.add_cash_movement('withdrawal', 500, 'x', 'cc-wd-2') ->> 'expected_cash')::integer, 0);

    -- Adjustments and the older errors stay as they were.
    perform public.add_cash_movement('adjustment', 999999, 'nota');
    perform pg_temp.eq('an invalid amount keeps its error',
        pg_temp.error_of($q$select public.add_cash_movement('withdrawal', 0, 'x')$q$),
        'InvalidCashMovementAmount||');

    -- A drawer that is already negative (older rows): 0 is available.
    insert into public.cash_movements (shift_id, type, amount, reason, created_by)
    values (shift, 'withdrawal', 700, 'old', pg_temp.uid('ana'));
    perform pg_temp.eq('a negative drawer offers 0',
        pg_temp.error_of($q$select public.add_cash_movement('withdrawal', 1, 'x')$q$),
        refused || '0');
    totals := public.close_shift(0);
    perform pg_temp.eq('a negative drawer still closes', (totals ->> 'expected_cash')::integer, -700);
    perform pg_temp.eq('no open shift',
        pg_temp.error_of($q$select public.add_cash_movement('withdrawal', 1, 'x')$q$),
        'NoOpenShiftError||');

    perform pg_temp.act('admin');
    perform public.open_shift(100);
    perform pg_temp.eq('an admin is refused too',
        pg_temp.error_of($q$select public.add_cash_movement('withdrawal', 101, 'x')$q$),
        refused || '100');
    perform pg_temp.act('owner');
    perform public.open_shift(100);
    perform pg_temp.eq('the platform admin is refused too',
        pg_temp.error_of($q$select public.add_cash_movement('withdrawal', 101, 'x')$q$),
        refused || '100');
end $$;

rollback;
