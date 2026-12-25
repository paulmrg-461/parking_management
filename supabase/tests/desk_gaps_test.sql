-- Free exits by an operator's own validation and the stored answer of a key
-- (0194). Own transaction and fixtures. Independent of the hour: hourly tariff
-- only, and the day test chooses the lot's time zone instead of the time.
begin;

insert into auth.users (id, email, raw_app_meta_data) values
    ('00000000-0000-0000-0000-00000000dd01', 'dg-admin@parking.local', '{"role": "operator"}'),
    ('00000000-0000-0000-0000-00000000dd02', 'dg-ana@parking.local', '{"role": "operator"}'),
    ('00000000-0000-0000-0000-00000000dd03', 'dg-beto@parking.local', '{"role": "operator"}'),
    ('00000000-0000-0000-0000-00000000dd04', 'dg-owner@parking.local',
     '{"role": "admin", "platform_admin": "true"}'),
    ('00000000-0000-0000-0000-00000000dd05', 'dg-admin2@parking.local', '{"role": "operator"}');

create function pg_temp.uid(p_who text) returns integer language sql as $$
    select id from public.users where username = 'dg-' || p_who
$$;
create function pg_temp.lot(p_code text) returns integer language sql as $$
    select id from public.parking_lots where code = p_code
$$;
create function pg_temp.act(p_who text, p_lot text default 'DG1') returns void
language plpgsql as $$
begin
    perform set_config('request.jwt.claim.sub',
        (select auth_user_id::text from public.users where username = 'dg-' || p_who), true);
    perform set_config('request.headers',
        jsonb_build_object('x-lot-id', pg_temp.lot(p_lot))::text, true);
end $$;
create function pg_temp.eq(p_label text, p_actual anyelement, p_expected anyelement)
returns void language plpgsql as $$
begin
    if p_actual is distinct from p_expected then
        raise exception 'desk: %: expected %, got %', p_label, p_expected, p_actual;
    end if;
end $$;

do $$
declare
    lot integer;
    category integer;
begin
    insert into public.parking_lots (code, name) values ('DG1', 'Desk 1'), ('DG2', 'Desk 2');
    insert into public.parking_settings (lot_id, name)
    select id, name from public.parking_lots where code in ('DG1', 'DG2')
    on conflict (lot_id) do nothing;
    update public.parking_settings set merchant_max_per_session = 5
     where lot_id in (pg_temp.lot('DG1'), pg_temp.lot('DG2'));
    delete from public.lot_members where user_id in (
        select id from public.users where username like 'dg-%');
    -- Beto administers lot 2 and is an operator of lot 1.
    insert into public.lot_members (lot_id, user_id, role) values
        (pg_temp.lot('DG1'), pg_temp.uid('admin'), 'admin'),
        (pg_temp.lot('DG1'), pg_temp.uid('admin2'), 'admin'),
        (pg_temp.lot('DG1'), pg_temp.uid('ana'), 'operator'),
        (pg_temp.lot('DG1'), pg_temp.uid('beto'), 'operator'),
        (pg_temp.lot('DG2'), pg_temp.uid('ana'), 'operator'),
        (pg_temp.lot('DG2'), pg_temp.uid('beto'), 'admin');
    foreach lot in array array[pg_temp.lot('DG1'), pg_temp.lot('DG2')] loop
        insert into public.categories (name, lot_id) values ('dg-car', lot) returning id into category;
        insert into public.tariffs (category_id, lot_id, type, amount)
        values (category, lot, 'hourly', 5000);
    end loop;
    insert into public.merchants (lot_id, name, benefit_kind, benefit_value) values
        (pg_temp.lot('DG1'), 'DG full', 'percentage', 100),
        (pg_temp.lot('DG1'), 'DG half', 'percentage', 50),
        (pg_temp.lot('DG1'), 'DG rest', 'percentage', 100);
end $$;

-- An open stay of 90 minutes: 2 hours, 10000.
create function pg_temp.stay(p_plate text) returns integer language plpgsql as $$
declare
    result integer;
    category integer := (select id from public.categories
                          where name = 'dg-car' and lot_id = pg_temp.lot('DG1'));
begin
    insert into public.vehicles (plate, category_id) values (p_plate, category)
    on conflict (plate) do nothing;
    insert into public.parking_sessions (vehicle_id, operator_id, lot_id, status, entry_time, category_id)
    select v.id, pg_temp.uid('ana'), pg_temp.lot('DG1'), 'open', now() - interval '90 minutes', category
      from public.vehicles v where v.plate = p_plate
    returning id into result;
    return result;
end $$;
create function pg_temp.validate(p_session integer, p_merchant text) returns void
language plpgsql as $$
begin
    perform public.add_merchant_validation(
        (select id from public.merchants where name = p_merchant), p_session);
end $$;
create function pg_temp.notices(p_admin text default 'admin')
returns setof public.notifications language sql as $$
    select * from public.notifications
     where type = 'exit_free_validation' and user_id = pg_temp.uid(p_admin) order by id
$$;
create function pg_temp.notice_count() returns integer language sql as $$
    select count(*)::integer from public.notifications where type = 'exit_free_validation'
$$;

-- ---------------------------------------------------------------------------
-- 1. What does not count
-- ---------------------------------------------------------------------------
do $$
declare
    s integer;
    category integer;
begin
    -- The operator collected something.
    perform pg_temp.act('ana');
    s := pg_temp.stay('DGN001');
    perform pg_temp.validate(s, 'DG half');
    perform pg_temp.eq('half is charged', (public.check_out(s) ->> 'amount_charged')::integer, 5000);

    -- An admin applied it, an admin closed it, or both.
    perform pg_temp.act('admin');
    s := pg_temp.stay('DGN002');
    perform pg_temp.validate(s, 'DG full');
    perform pg_temp.act('ana');
    perform pg_temp.eq('free by the admin', (public.check_out(s) ->> 'amount_charged')::integer, 0);
    s := pg_temp.stay('DGN003');
    perform pg_temp.validate(s, 'DG full');
    perform pg_temp.act('admin');
    perform public.check_out(s);
    perform pg_temp.act('owner');
    s := pg_temp.stay('DGN004');
    perform pg_temp.validate(s, 'DG full');
    perform public.check_out(s);

    -- Another operator applied it.
    perform pg_temp.act('beto');
    s := pg_temp.stay('DGN005');
    perform pg_temp.validate(s, 'DG full');
    perform pg_temp.act('ana');
    perform public.check_out(s);

    -- The merchant applied it on its own page, which left nothing for the
    -- operator's one to take off.
    s := pg_temp.stay('DGN006');
    perform public.create_merchant_validation(
        (select id from public.merchants where name = 'DG full'), s, 'public', null);
    perform pg_temp.validate(s, 'DG rest');
    perform public.check_out(s);

    -- Free for another reason: a pass, or a validation that was revoked.
    s := pg_temp.stay('DGN007');
    perform pg_temp.validate(s, 'DG full');
    insert into public.monthly_passes (vehicle_id, start_date, end_date, amount, lot_id)
    select id, current_date - 5, current_date + 5, 100000, pg_temp.lot('DG1')
      from public.vehicles where plate = 'DGN007';
    perform public.check_out(s);
    s := pg_temp.stay('DGN008');
    perform pg_temp.validate(s, 'DG full');
    perform pg_temp.act('admin');
    perform public.revoke_merchant_validation(
        (select id from public.merchant_validations where session_id = s), 'error');
    perform pg_temp.act('ana');
    perform pg_temp.eq('revoked is charged', (public.check_out(s) ->> 'amount_charged')::integer, 10000);

    perform pg_temp.eq('no notice', pg_temp.notice_count(), 0);
end $$;

-- ---------------------------------------------------------------------------
-- 2. The notice
-- ---------------------------------------------------------------------------
do $$
declare
    s integer;
    receipt jsonb;
    n public.notifications%rowtype;
begin
    perform pg_temp.act('ana');
    s := pg_temp.stay('DGV001');
    perform pg_temp.validate(s, 'DG full');
    receipt := public.check_out(s, p_idempotency_key => 'dg-free-1');
    perform pg_temp.eq('nothing is blocked', (receipt ->> 'amount_charged')::integer, 0);
    select * into n from pg_temp.notices();
    perform pg_temp.eq('the notice', n.title || ' / ' || n.body,
        'Salida sin cobro por convenio / Dg-Ana registró sin cobro la salida de '
        || 'DGV001 (DG full, $10.000) con un convenio que aplicó en caja.');
    perform pg_temp.eq('the data', n.data - 'exits' - 'day', jsonb_build_object(
        'operator_id', pg_temp.uid('ana'), 'operator', 'Dg-Ana', 'count', 1,
        'total', 10000, 'plate', 'DGV001'));
    perform pg_temp.eq('the lot', n.lot_id, pg_temp.lot('DG1'));
    -- Security: the lot's admins only.
    perform pg_temp.eq('who is told', (select array_agg(user_id order by user_id)
        from public.notifications where type = 'exit_free_validation'),
        (select array_agg(id order by id) from public.users where username in ('dg-admin', 'dg-admin2')));

    -- The same key again counts once and leaves a read notice read.
    update public.notifications set read_at = now(), pushed_at = now(), push_attempts = 2,
                                    created_at = now() - interval '1 hour'
     where type = 'exit_free_validation';
    perform pg_temp.eq('the replay', public.check_out(s, p_idempotency_key => 'dg-free-1'), receipt);
    select * into n from pg_temp.notices();
    perform pg_temp.eq('a replay does not count', (n.data ->> 'count')::integer, 1);
    perform pg_temp.eq('a replay does not reopen it', n.read_at is null, false);

    -- The merchant gave half and the operator the rest: only the operator's
    -- part is named. It joins the notice, unread and to be pushed again.
    s := pg_temp.stay('DGV002');
    perform public.create_merchant_validation(
        (select id from public.merchants where name = 'DG half'), s, 'public', null);
    perform pg_temp.validate(s, 'DG rest');
    perform pg_temp.eq('free together', (public.check_out(s) ->> 'amount_charged')::integer, 0);
    perform pg_temp.eq('one notice per operator and day',
        (select count(*)::integer from pg_temp.notices()), 1);
    select * into n from pg_temp.notices('admin2');
    perform pg_temp.eq('unread again', n.read_at is null and n.pushed_at is null
        and n.push_attempts = 0 and n.created_at = now(), true);
    perform pg_temp.eq('the group', n.title || ' / ' || n.body,
        'Salidas sin cobro por convenio: 2 / Dg-Ana registró 2 salidas sin cobro con convenios que '
        || 'aplicó en caja: DGV001 (DG full, $10.000), DGV002 (DG rest, $5.000). '
        || 'Total descontado: $15.000.');
    perform pg_temp.eq('the group has no single plate', n.data ? 'plate', false);

    -- Another operator has another notice, also one who is admin elsewhere.
    perform pg_temp.act('beto');
    s := pg_temp.stay('DGV003');
    perform pg_temp.validate(s, 'DG full');
    perform public.check_out(s);
    perform pg_temp.eq('per operator', (select count(*)::integer from pg_temp.notices()), 2);

    -- An exit can be both free and back-dated: one notice of each kind.
    s := pg_temp.stay('DGV004');
    perform pg_temp.validate(s, 'DG full');
    perform public.check_out(s, now() - interval '20 minutes');
    perform pg_temp.eq('back-dated too', (select count(*)::integer from public.notifications
        where type = 'exit_backdated' and user_id = pg_temp.uid('admin')), 1);
    perform pg_temp.eq('and free', (select (data ->> 'count')::integer from pg_temp.notices()
        where data ->> 'operator' = 'Dg-Beto'), 2);
end $$;

-- The day is the lot's: these two zones are 25 hours apart, never the same day.
do $$
declare
    s integer;
    zone text;
begin
    perform pg_temp.act('ana');
    delete from public.notifications where type = 'exit_free_validation';
    foreach zone in array array['Pacific/Kiritimati', 'Pacific/Pago_Pago'] loop
        update public.parking_settings set business_timezone = zone where lot_id = pg_temp.lot('DG1');
        s := pg_temp.stay('DGD' || length(zone));
        perform pg_temp.validate(s, 'DG full');
        perform public.check_out(s);
    end loop;
    perform pg_temp.eq('one notice per local day', (select count(*)::integer from pg_temp.notices()), 2);
end $$;

-- Failure: a notice that cannot be written never breaks the exit.
create function pg_temp.broken() returns trigger language plpgsql as $$
begin
    raise exception 'broken';
end $$;
create trigger dg_broken before insert or update on public.notifications
    for each row when (new.type = 'exit_free_validation') execute function pg_temp.broken();
do $$
declare
    s integer := pg_temp.stay('DGF001');
begin
    perform pg_temp.act('ana');
    perform pg_temp.validate(s, 'DG full');
    perform public.check_out(s, p_idempotency_key => 'dg-free-f');
    perform pg_temp.eq('the exit is closed',
        (select status::text from public.parking_sessions where id = s), 'closed');
    perform pg_temp.eq('its receipt is stored',
        (select count(*)::integer from public.idempotency_keys where key = 'dg-free-f'), 1);
end $$;
drop trigger dg_broken on public.notifications;

-- ---------------------------------------------------------------------------
-- 3. What a key stored
-- ---------------------------------------------------------------------------
do $$
declare
    category integer := (select id from public.categories
                          where name = 'dg-car' and lot_id = pg_temp.lot('DG1'));
    entry jsonb;
    paid jsonb;
    pass integer;
    payment bigint;
    rows_before integer;
begin
    perform pg_temp.act('ana');
    entry := public.check_in('DGK001', p_category_id => category, p_idempotency_key => 'dg-in',
                             p_client_entry_time => now() - interval '1 hour');
    rows_before := (select count(*)::integer from public.parking_sessions);
    perform pg_temp.eq('the stored entry', public.stored_write_result('dg-in'), entry);
    perform pg_temp.eq('an unknown key', public.stored_write_result('dg-none'), null::jsonb);
    perform pg_temp.eq('no key', public.stored_write_result(null), null::jsonb);
    perform pg_temp.eq('it writes nothing',
        (select count(*)::integer from public.parking_sessions), rows_before);

    -- Security: another user, also an admin; another lot; another kind of write.
    perform pg_temp.act('beto');
    perform pg_temp.eq('another operator', public.stored_write_result('dg-in'), null::jsonb);
    perform pg_temp.act('admin');
    perform pg_temp.eq('an admin', public.stored_write_result('dg-in'), null::jsonb);
    perform pg_temp.act('ana', 'DG2');
    perform pg_temp.eq('another lot', public.stored_write_result('dg-in'), null::jsonb);
    perform pg_temp.act('ana');
    perform pg_temp.eq('a charge is not told', public.stored_write_result('dg-free-1'), null::jsonb);

    -- The car left: whoever is inside now is another visit.
    perform public.check_out((entry ->> 'id')::integer, p_payment_method => 'card', p_card_type => 'debit');
    perform pg_temp.eq('a closed stay', public.stored_write_result('dg-in'), null::jsonb);

    insert into public.monthly_passes (vehicle_id, start_date, end_date, amount, lot_id)
    select id, current_date, current_date + 29, 90000, pg_temp.lot('DG1')
      from public.vehicles where plate = 'DGK001'
    returning id into pass;
    select id into payment from public.monthly_pass_payments where monthly_pass_id = pass;
    if payment is null then
        raise exception 'desk: the pass has no payment';
    end if;
    update public.monthly_pass_payments set status = 'pending' where id = payment;
    perform pg_temp.act('admin');
    paid := public.register_pass_payment(payment, 'transfer', 'dg-pay');
    perform pg_temp.eq('the stored payment', public.stored_write_result('dg-pay'), paid);
    perform pg_temp.act('admin2');
    perform pg_temp.eq('another admin', public.stored_write_result('dg-pay'), null::jsonb);
    -- No longer an admin: the payments are not theirs to read.
    update public.lot_members set role = 'operator'
     where user_id = pg_temp.uid('admin') and lot_id = pg_temp.lot('DG1');
    perform pg_temp.act('admin');
    perform pg_temp.eq('a former admin', public.stored_write_result('dg-pay'), null::jsonb);
end $$;

-- Security: the helpers are not callable through the API.
do $$
declare
    fn text;
begin
    foreach fn in array array[
        'public.notify_exit_group(text,public.parking_sessions,integer,jsonb)',
        'public.notify_backdated_exit(public.parking_sessions,text,integer)',
        'public.notify_free_validated_exit(public.parking_sessions,text,integer)',
        'public.exit_group_notice(text,jsonb,jsonb,text)',
        'public.free_validated_exits_notice(jsonb,jsonb,text)'
    ] loop
        perform pg_temp.eq(fn || ' is private', has_function_privilege('authenticated', fn, 'execute')
            or has_function_privilege('anon', fn, 'execute'), false);
    end loop;
    fn := 'public.stored_write_result(text)';
    perform pg_temp.eq('operators ask', has_function_privilege('authenticated', fn, 'execute'), true);
    perform pg_temp.eq('anon does not', has_function_privilege('anon', fn, 'execute'), false);
end $$;

rollback;
