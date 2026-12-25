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

-- ---------------------------------------------------------------------------
-- 2. Exempt and pass-less monthly_pass (0192)
-- ---------------------------------------------------------------------------
create function pg_temp.close_as(p_session integer, p_method text, p_more text default '')
returns text language sql as $$
    select pg_temp.error_of(format(
        'select public.check_out(p_session_id => %s, p_payment_method => %L %s)',
        p_session, p_method, p_more))
$$;
create function pg_temp.method_of(p_session integer) returns text language sql as $$
    select payment_method from public.parking_sessions where id = p_session
$$;

do $$
declare
    refused constant text := 'AdminRequiredError|ExitMethodAdminError|';
    s integer;
    first jsonb;
begin
    -- Security: an operator, also one who administers another lot, also with a
    -- lost ticket or a zero fare to hide it.
    perform pg_temp.act('ana');
    s := pg_temp.stay('CCX001');
    perform pg_temp.eq('operator exempt', pg_temp.close_as(s, 'exempt'), refused);
    perform pg_temp.eq('operator pass without a pass', pg_temp.close_as(s, 'monthly_pass'), refused);
    perform pg_temp.eq('operator exempt lost ticket', pg_temp.close_as(s, 'exempt',
        $q$, p_lost_ticket => true, p_lost_ticket_reason => 'x'$q$), refused);
    perform pg_temp.act('beto');
    perform pg_temp.eq('admin of another lot', pg_temp.close_as(s, 'exempt'), refused);
    perform pg_temp.act('beto', 'CC2');
    perform pg_temp.eq('the lot of the stay decides, not the header', pg_temp.close_as(s, 'exempt',
        format(', p_lot_id => %s', pg_temp.lot('CC1'))), refused);
    perform pg_temp.eq('the stay is still open', pg_temp.is_open(s), true);

    -- A refused offline entry is not stored: the car can be closed another way,
    -- and an admin may close it as it was meant.
    perform pg_temp.act('ana');
    perform pg_temp.eq('refused with a key', pg_temp.close_as(s, 'exempt',
        $q$, p_idempotency_key => 'cc-ex-1', p_client_exit_time => now() - interval '5 minutes'$q$), refused);
    perform pg_temp.eq('the refused key is not kept',
        (select count(*)::integer from public.idempotency_keys where key = 'cc-ex-1'), 0);
    perform pg_temp.act('admin');
    perform public.check_out(s, p_payment_method => 'exempt');
    perform pg_temp.eq('admin exempt', pg_temp.method_of(s), 'exempt');
    s := pg_temp.stay('CCX002');
    perform public.check_out(s, p_payment_method => 'monthly_pass');
    perform pg_temp.eq('admin pass without a pass', pg_temp.method_of(s), 'monthly_pass');
    perform pg_temp.act('owner');
    s := pg_temp.stay('CCX003');
    perform public.check_out(s, p_payment_method => 'exempt');
    perform pg_temp.eq('platform admin exempt', pg_temp.method_of(s), 'exempt');

    -- A valid pass: whatever the operator sends, as today.
    perform pg_temp.act('ana');
    s := pg_temp.stay('CCX004');
    perform pg_temp.pass_for('CCX004', current_date - 5, current_date + 5);
    perform public.check_out(s, p_payment_method => 'monthly_pass');
    perform pg_temp.eq('valid pass', pg_temp.method_of(s), 'monthly_pass');
    s := pg_temp.stay('CCX005');
    perform pg_temp.pass_for('CCX005', current_date - 5, current_date + 5);
    perform public.check_out(s, p_payment_method => 'exempt');
    perform pg_temp.eq('valid pass sent as exempt', pg_temp.method_of(s), 'monthly_pass');
    s := pg_temp.stay('CCX006');
    perform pg_temp.pass_for('CCX006', current_date - 5, current_date + 5);
    perform public.check_out(s);
    perform pg_temp.eq('valid pass sent as cash', pg_temp.method_of(s), 'monthly_pass');

    -- Paid online: the server stores `online`, the desk chose nothing.
    s := pg_temp.stay('CCX007');
    update public.parking_sessions
       set online_paid_amount = 10000, online_paid_at = now() - interval '2 minutes' where id = s;
    perform public.check_out(s, p_payment_method => 'exempt');
    perform pg_temp.eq('paid online', pg_temp.method_of(s), 'online');

    -- A 100 % validation leaves nothing to pay and keeps the method.
    s := pg_temp.stay('CCX008');
    insert into public.merchants (lot_id, name, benefit_kind, benefit_value)
    values (pg_temp.lot('CC1'), 'CC shop', 'percentage', 100);
    perform public.add_merchant_validation(
        (select id from public.merchants where name = 'CC shop'), s);
    first := public.check_out(s);
    perform pg_temp.eq('full validation is free', (first ->> 'amount_charged')::integer, 0);
    perform pg_temp.eq('full validation closes as cash', first ->> 'payment_method', 'cash');

    -- A receipt stored before this rule still replays for the operator.
    perform pg_temp.act('admin');
    s := pg_temp.stay('CCX009');
    first := public.check_out(s, p_payment_method => 'exempt', p_idempotency_key => 'cc-ex-old');
    update public.idempotency_keys set user_id = pg_temp.uid('ana') where key = 'cc-ex-old';
    perform pg_temp.act('ana');
    perform pg_temp.eq('the old receipt replays', public.check_out(s, p_payment_method => 'exempt',
        p_idempotency_key => 'cc-ex-old', p_client_exit_time => now() - interval '40 minutes'), first);
end $$;

-- The pass is judged at the exit time: it ended yesterday, the car left
-- yesterday, and the operator records it after midnight.
do $$
declare
    zone text := (select name from pg_catalog.pg_timezone_names
                   where name ~ '^(Africa|America|Asia|Australia|Pacific)/'
                     and extract(hour from now() at time zone name) between 1 and 6
                   order by name limit 1);
    midnight timestamptz := date_trunc('day', now() at time zone zone) at time zone zone;
    yesterday date := (now() at time zone zone)::date - 1;
    s integer;
begin
    update public.parking_settings set business_timezone = zone where lot_id = pg_temp.lot('CC1');
    perform pg_temp.act('ana');
    s := pg_temp.stay('CCY001', '10 hours');
    perform pg_temp.pass_for('CCY001', yesterday - 20, yesterday);
    perform pg_temp.eq('ended pass, exit now', pg_temp.close_as(s, 'monthly_pass'),
        'AdminRequiredError|ExitMethodAdminError|');
    perform public.check_out(s, midnight - interval '10 minutes', null, 'monthly_pass');
    perform pg_temp.eq('ended pass, exit yesterday', pg_temp.method_of(s), 'monthly_pass');
    delete from public.notifications where lot_id = pg_temp.lot('CC1');
end $$;

-- ---------------------------------------------------------------------------
-- 3. Back-dated exits (0193)
-- ---------------------------------------------------------------------------
create function pg_temp.notices(p_admin text default 'admin')
returns setof public.notifications language sql as $$
    select * from public.notifications
     where type = 'exit_backdated' and user_id = pg_temp.uid(p_admin) order by id
$$;

do $$
declare
    s integer;
    receipt jsonb;
    n public.notifications%rowtype;
begin
    perform pg_temp.act('ana');
    -- 15 minutes exactly is fine; so are the present, the future and no time.
    perform public.check_out(pg_temp.stay('CCZ001'), now() - interval '15 minutes');
    perform public.check_out(pg_temp.stay('CCZ002'));
    perform public.check_out(pg_temp.stay('CCZ003'), now() + interval '1 minute');
    perform pg_temp.eq('no notice up to 15 minutes', (select count(*)::integer from pg_temp.notices()), 0);
    -- An admin, of the lot or of the platform, is not reported.
    perform pg_temp.act('admin');
    perform public.check_out(pg_temp.stay('CCZ004'), now() - interval '1 hour');
    perform pg_temp.act('owner');
    perform public.check_out(pg_temp.stay('CCZ005'), now() - interval '1 hour');
    perform pg_temp.eq('no notice about an admin', (select count(*)::integer from pg_temp.notices()), 0);

    -- One exit: not blocked, priced at its own time (45 minutes = 1 hour).
    perform pg_temp.act('ana');
    s := pg_temp.stay('CCZ006');
    receipt := public.check_out(s, now() - interval '45 minutes', 'cc-late-1');
    perform pg_temp.eq('the price does not change', (receipt ->> 'amount_charged')::integer, 5000);
    select * into n from pg_temp.notices();
    perform pg_temp.eq('the notice', n.title || ' / ' || n.body,
        'Salida con hora anterior / Cc-Ana registró la salida de CCZ006 ($5.000) con una hora '
        || '45 min anterior al registro. Puede ser una salida sin conexión.');
    perform pg_temp.eq('the data', n.data - 'exits' - 'day', jsonb_build_object(
        'operator_id', pg_temp.uid('ana'), 'operator', 'Cc-Ana', 'count', 1,
        'total', 5000, 'max_minutes', 45, 'plate', 'CCZ006'));
    perform pg_temp.eq('the lot', n.lot_id, pg_temp.lot('CC1'));
    -- Security: the lot's admins only.
    perform pg_temp.eq('who is told', (select array_agg(user_id order by user_id)
        from public.notifications where type = 'exit_backdated'),
        (select array_agg(id order by id) from public.users where username in ('cc-admin', 'cc-admin2')));

    -- The same key again counts once and leaves a read notice read.
    update public.notifications set read_at = now(), pushed_at = now(), push_attempts = 2,
                                    created_at = now() - interval '1 hour'
     where type = 'exit_backdated';
    perform pg_temp.eq('the replay', public.check_out(s, now() - interval '45 minutes', 'cc-late-1'), receipt);
    select * into n from pg_temp.notices();
    perform pg_temp.eq('a replay does not count', (n.data ->> 'count')::integer, 1);
    perform pg_temp.eq('a replay does not reopen it', n.read_at is null, false);

    -- A second exit joins it: unread, on top and to be pushed again.
    perform public.check_out(pg_temp.stay('CCZ007', '5 hours'), now() - interval '130 minutes');
    perform pg_temp.eq('one notice per operator and day', (select count(*)::integer from pg_temp.notices()), 1);
    select * into n from pg_temp.notices();
    perform pg_temp.eq('unread again', n.read_at is null and n.pushed_at is null
        and n.push_attempts = 0 and n.created_at = now(), true);
    perform pg_temp.eq('the group', n.title || ' / ' || n.body,
        'Salidas con hora anterior: 2 / Cc-Ana registró 2 salidas con hora anterior al registro: '
        || 'CCZ006 ($5.000), CCZ007 ($15.000). Total: $20.000. Mayor diferencia: 2 h 10 min. '
        || 'Pueden ser salidas sin conexión.');
    perform pg_temp.eq('the group has no single plate', n.data ? 'plate', false);

    -- 30 more: none is lost, for any admin.
    for i in 10..39 loop
        perform public.check_out(pg_temp.stay('CCZ0' || i), now() - interval '20 minutes');
    end loop;
    for n in select * from pg_temp.notices() union all select * from pg_temp.notices('admin2') loop
        perform pg_temp.eq('count', (n.data ->> 'count')::integer, 32);
        perform pg_temp.eq('total', (n.data ->> 'total')::integer, 20000 + 30 * 10000);
        perform pg_temp.eq('largest', (n.data ->> 'max_minutes')::integer, 130);
        perform pg_temp.eq('every exit', jsonb_array_length(n.data -> 'exits'), 32);
        perform pg_temp.eq('every plate', n.body like '%CCZ010%' and n.body like '%CCZ039%', true);
    end loop;

    -- Another operator has another notice.
    perform pg_temp.act('beto');
    perform public.check_out(pg_temp.stay('CCZ040'), now() - interval '16 minutes');
    perform pg_temp.eq('per operator', (select count(*)::integer from pg_temp.notices()), 2);

    -- An operator reads none, not even about themselves.
    perform pg_temp.eq('operators get none', (select count(*)::integer from public.notifications
        where type = 'exit_backdated' and user_id in (pg_temp.uid('ana'), pg_temp.uid('beto'))), 0);
end $$;

-- The day is the lot's: these two zones are 25 hours apart, never the same day.
do $$
begin
    perform pg_temp.act('ana');
    delete from public.notifications where type = 'exit_backdated';
    update public.parking_settings set business_timezone = 'Pacific/Kiritimati' where lot_id = pg_temp.lot('CC1');
    perform public.check_out(pg_temp.stay('CCD001'), now() - interval '20 minutes');
    update public.parking_settings set business_timezone = 'Pacific/Pago_Pago' where lot_id = pg_temp.lot('CC1');
    perform public.check_out(pg_temp.stay('CCD002'), now() - interval '20 minutes');
    perform pg_temp.eq('one notice per local day', (select array_agg(data ->> 'day' order by id) from pg_temp.notices()),
        array[(now() at time zone 'Pacific/Kiritimati')::date::text,
              (now() at time zone 'Pacific/Pago_Pago')::date::text]);
end $$;

-- Failure: a notice that cannot be written never breaks the exit.
create function pg_temp.broken() returns trigger language plpgsql as $$
begin
    raise exception 'broken';
end $$;
create trigger cc_broken before insert or update on public.notifications
    for each row when (new.type = 'exit_backdated') execute function pg_temp.broken();
do $$
declare
    s integer := pg_temp.stay('CCF001');
begin
    perform pg_temp.act('ana');
    perform public.check_out(s, now() - interval '20 minutes', 'cc-late-f');
    perform pg_temp.eq('the exit is closed', pg_temp.is_open(s), false);
    perform pg_temp.eq('its receipt is stored',
        (select count(*)::integer from public.idempotency_keys where key = 'cc-late-f'), 1);
end $$;
drop trigger cc_broken on public.notifications;

-- Security: the helper is not callable through the API; the RPCs still are.
do $$
declare
    helper regprocedure := to_regprocedure(
        'public.notify_backdated_exit(public.parking_sessions,text,integer)');
    fn text;
begin
    perform pg_temp.eq('the helper exists', helper is not null, true);
    perform pg_temp.eq('the helper is private',
        has_function_privilege('authenticated', helper, 'execute')
        or has_function_privilege('anon', helper, 'execute'), false);
    foreach fn in array array[
        'public.add_cash_movement(text,integer,text,text)',
        'public.check_out(integer,timestamptz,text,text,integer,text,boolean,text,integer,text,integer)'
    ] loop
        perform pg_temp.eq(fn || ' for operators', has_function_privilege('authenticated', fn, 'execute'), true);
        perform pg_temp.eq(fn || ' for anon', has_function_privilege('anon', fn, 'execute'), false);
    end loop;
end $$;

rollback;
