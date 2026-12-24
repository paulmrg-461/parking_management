-- Billing regression tests (0178-0180): the category, the price and the money
-- of a stay belong to that stay. Two lots of their own, one transaction,
-- rolled back. The races of the same change are in billing_races.sh.
begin;

set local timezone = 'America/Bogota';

insert into auth.users (id, email, raw_app_meta_data) values
    ('00000000-0000-0000-0000-0000000000a1', 'bil-admin-a@parking.local', '{"role": "operator"}'),
    ('00000000-0000-0000-0000-0000000000b1', 'bil-admin-b@parking.local', '{"role": "operator"}');

-- ---------------------------------------------------------------------------
-- Fixtures. Hourly tariffs: lot A car 5000 / moto 2000, lot B car 9000 /
-- moto 4000. No daily or nightly tariff, so a stay costs hours x tariff at any
-- time of the day the suite runs.
-- ---------------------------------------------------------------------------
create function pg_temp.as_admin(p_lot text) returns void language plpgsql as $$
begin
    perform set_config('request.jwt.claim.sub', case p_lot
        when 'A' then '00000000-0000-0000-0000-0000000000a1'
        else '00000000-0000-0000-0000-0000000000b1' end, true);
    perform set_config('request.headers', json_build_object(
        'x-lot-id', current_setting('bil.lot_' || lower(p_lot)))::text, true);
end $$;

create function pg_temp.id(p_name text) returns integer language sql as $$
    select current_setting('bil.' || p_name)::integer
$$;

create function pg_temp.expect(p_label text, p_actual anyelement, p_expected anyelement)
returns void language plpgsql as $$
begin
    if p_actual is distinct from p_expected then
        raise exception '%: expected %, got %', p_label, p_expected, p_actual;
    end if;
end $$;

create function pg_temp.expect_error(p_label text, p_error text, p_sql text)
returns void language plpgsql as $$
begin
    begin
        execute p_sql;
    exception when others then
        if sqlerrm = p_error then return; end if;
        raise exception '%: expected %, got %', p_label, p_error, sqlerrm;
    end;
    raise exception '%: expected %, but the call succeeded', p_label, p_error;
end $$;

-- An open car of lot A that entered `p_ago` ago (90 minutes = 2 h = 10000).
create function pg_temp.stay(
    p_plate text, p_ago interval default '90 minutes', p_lock jsonb default null
) returns integer language plpgsql as $$
declare
    vehicle integer;
    session integer;
begin
    insert into public.vehicles (plate, category_id) values (p_plate, pg_temp.id('car_a'))
    returning id into vehicle;
    insert into public.parking_sessions (
        vehicle_id, operator_id, status, lot_id, entry_time, pricing_lock
    ) values (
        vehicle, pg_temp.id('user_a'), 'open', pg_temp.id('lot_a'), now() - p_ago, p_lock
    ) returning id into session;
    return session;
end $$;

create function pg_temp.pay(p_session integer, p_amount integer, p_ago interval)
returns void language sql as $$
    update public.parking_sessions
       set online_paid_amount = p_amount, online_paid_at = now() - p_ago
     where id = p_session;
$$;

create function pg_temp.validate(p_session integer, p_percentage integer)
returns void language plpgsql as $$
declare
    merchant integer;
begin
    insert into public.merchants (lot_id, name, benefit_kind, benefit_value)
    values (pg_temp.id('lot_a'), 'Shop ' || p_session || '-' || p_percentage, 'percentage', p_percentage)
    returning id into merchant;
    perform public.add_merchant_validation(merchant, p_session);
end $$;

create function pg_temp.close(p_session integer, p_discount integer default 0)
returns jsonb language sql as $$
    select public.check_out(
        p_session, null, null, 'cash', p_discount,
        case when p_discount > 0 then 'courtesy' end
    )
$$;

do $$
declare
    lot_a integer;
    lot_b integer;
begin
    insert into public.parking_lots (code, name) values ('BILA', 'Billing A') returning id into lot_a;
    insert into public.parking_lots (code, name) values ('BILB', 'Billing B') returning id into lot_b;
    insert into public.parking_settings (lot_id, name)
    values (lot_a, 'Billing A'), (lot_b, 'Billing B') on conflict (lot_id) do nothing;
    update public.parking_settings
       set online_payments_enabled = true, merchant_max_per_session = 3
     where lot_id = lot_a;
    insert into public.categories (name, lot_id)
    values ('car', lot_a), ('moto', lot_a), ('car', lot_b), ('moto', lot_b), ('Bici', lot_b);
    perform set_config('bil.lot_a', lot_a::text, true),
            set_config('bil.lot_b', lot_b::text, true);
    perform set_config('bil.' || lower(c.name) || case c.lot_id when lot_a then '_a' else '_b' end,
                       c.id::text, true)
       from public.categories c where c.lot_id in (lot_a, lot_b);
    insert into public.tariffs (category_id, lot_id, type, amount) values
        (pg_temp.id('car_a'), lot_a, 'hourly', 5000),
        (pg_temp.id('moto_a'), lot_a, 'hourly', 2000),
        (pg_temp.id('car_b'), lot_b, 'hourly', 9000),
        (pg_temp.id('moto_b'), lot_b, 'hourly', 4000);
    perform set_config('bil.user_' || case u.auth_user_id
                           when '00000000-0000-0000-0000-0000000000a1' then 'a' else 'b' end,
                       u.id::text, true)
       from public.users u where u.auth_user_id in (
           '00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-0000000000b1');
    delete from public.lot_members where user_id in (pg_temp.id('user_a'), pg_temp.id('user_b'));
    insert into public.lot_members (lot_id, user_id, role)
    values (lot_a, pg_temp.id('user_a'), 'admin'), (lot_b, pg_temp.id('user_b'), 'admin');
end $$;
select pg_temp.as_admin('A');

-- ---------------------------------------------------------------------------
-- 1. A price rule over a large base does not overflow
-- ---------------------------------------------------------------------------
do $$
declare
    lock jsonb := '{"v": 1, "rule_id": null, "rule_name": "Peak", "kind": "multiplier",
        "multiplier_bps": 12000, "surcharge_amount": 0, "floor_bps": 10000,
        "ceiling_bps": 15000, "round_to": 1, "source": "checkin"}';
    s integer := pg_temp.stay('BILOVF', '36 hours', lock);
begin
    -- 36 h x 5000 = 180000, x 1.2 = 216000.
    perform pg_temp.expect('overflow: rule amount',
        (public.pricing_apply_detail(lock, 180000) ->> 'amount')::bigint, 216000::bigint);
    perform pg_temp.expect('overflow: ceiling still clamps',
        public.pricing_apply_detail(lock || '{"multiplier_bps": 20000}', 180000),
        '{"amount": 270000, "clamped": "ceiling"}'::jsonb);
    perform pg_temp.expect('overflow: the car leaves',
        (pg_temp.close(s) ->> 'amount_charged')::integer, 216000);
end $$;

-- ---------------------------------------------------------------------------
-- 2. The category belongs to the stay
-- ---------------------------------------------------------------------------
do $$
declare
    s integer;
    v integer;
    summary jsonb;
begin
    s := (public.check_in('BILCAT', pg_temp.id('car_a'),
                          p_client_entry_time => now() - interval '90 minutes') ->> 'id')::integer;
    select vehicle_id into v from public.parking_sessions where id = s;
    -- Lot B served the plate before, so its admin may edit the vehicle.
    insert into public.parking_sessions (
        vehicle_id, operator_id, status, lot_id, entry_time, exit_time, amount_charged, payment_method
    ) values (
        v, pg_temp.id('user_a'), 'closed', pg_temp.id('lot_b'),
        now() - interval '3 days', now() - interval '3 days' + interval '1 hour', 9000, 'cash'
    );
    perform pg_temp.as_admin('B');
    perform public.update_vehicle_details(v, jsonb_build_object('category_id', pg_temp.id('moto_b')));
    perform pg_temp.as_admin('A');

    perform pg_temp.expect('category: preview',
        (public.check_out_preview(s) ->> 'amount')::integer, 10000);
    perform pg_temp.expect('category: preview hourly rate',
        (public.check_out_preview(s) ->> 'hourly_rate')::integer, 5000);
    perform pg_temp.expect('category: lost ticket',
        public.lost_ticket_amount(s, now()), 10000);
    perform pg_temp.expect('category: online settlement',
        (public.session_settlement(s) ->> 'due')::integer, 10000);
    summary := public.public_session_summary(s, 'BILCAT');
    perform pg_temp.expect('category: public page', (summary ->> 'amount_due')::integer, 10000);
    perform pg_temp.expect('category: public breakdown',
        (summary -> 'breakdown' ->> 'hourly_rate')::integer, 5000);
    perform pg_temp.expect('category: capacity',
        (public.capacity_snapshot() ->> 'moto_open')::integer, 0);
    perform pg_temp.expect('category: board', (
        select item ->> 'group' from jsonb_array_elements(public.slot_board() -> 'sessions') item
         where item ->> 'plate' = 'BILCAT'), 'car');
    perform pg_temp.expect('category: occupancy', (
        select sum((item ->> 'count')::integer)::integer
          from jsonb_array_elements(public.occupancy_snapshot() -> 'by_category') item
         where (item ->> 'category_id')::integer = pg_temp.id('car_a')), 1);

    -- The lot that hosts the stay may still correct it (moto: 2 h x 2000).
    perform public.update_vehicle_details(v, jsonb_build_object('category_id', pg_temp.id('moto_a')));
    perform pg_temp.expect('category: own correction',
        (public.check_out_preview(s) ->> 'amount')::integer, 4000);
    perform pg_temp.expect('category: the charge follows it',
        (pg_temp.close(s) ->> 'amount_charged')::integer, 4000);
    perform public.update_vehicle_details(v, jsonb_build_object('category_id', pg_temp.id('car_a')));
    perform pg_temp.expect('category: a closed stay is not rewritten',
        (select category_id from public.parking_sessions where id = s), pg_temp.id('moto_a'));
end $$;

-- A check-in at another lot leaves the past reports of the first one alone.
do $$
declare
    s integer := pg_temp.stay('BILREP');
    today date := (now() at time zone 'America/Bogota')::date;
    before jsonb;
begin
    perform pg_temp.close(s);
    before := public.report_revenue(today, today) -> 'by_category';
    perform pg_temp.as_admin('B');
    perform public.check_in('BILREP', pg_temp.id('car_b'));
    perform pg_temp.expect('report: the entry keeps its own category', (
        select category_id from public.parking_sessions
         where lot_id = pg_temp.id('lot_b') and status = 'open'), pg_temp.id('car_b'));
    perform pg_temp.as_admin('A');
    perform pg_temp.expect('report: unchanged',
        public.report_revenue(today, today) -> 'by_category', before);
    perform pg_temp.expect('report: history row', (
        select r ->> 'category' from jsonb_array_elements(
            public.session_records('BILREP') -> 'records') r), 'car');
end $$;

-- Lot B cannot free a place of lot A by changing the category.
do $$
declare
    s integer := pg_temp.stay('BILCAP');
begin
    update public.categories set capacity = (
        select count(*) from public.parking_sessions
         where lot_id = pg_temp.id('lot_a') and status = 'open' and category_id = pg_temp.id('car_a')
    ) where id = pg_temp.id('car_a');
    update public.vehicles set category_id = pg_temp.id('moto_b') where plate = 'BILCAP';
    perform pg_temp.expect_error('capacity: the lot stays full', 'CategoryFullError',
        format('select public.check_in(%L, %s)', 'BILCAQ', pg_temp.id('car_a')));
    update public.categories set capacity = 0 where id = pg_temp.id('car_a');
    delete from public.parking_sessions where id = s;
end $$;

-- An insert that names no category takes the vehicle's, as the lot calls it.
do $$
declare
    v integer;
begin
    insert into public.vehicles (plate, category_id) values ('BILDEF', pg_temp.id('car_b'))
    returning id into v;
    perform pg_temp.expect('default: same name in the lot', (
        select public.category_in_lot(pg_temp.id('car_b'), pg_temp.id('lot_a'))), pg_temp.id('car_a'));
    perform pg_temp.expect('default: no such name keeps the original', (
        select public.category_in_lot(pg_temp.id('bici_b'), pg_temp.id('lot_a'))), pg_temp.id('bici_b'));
    insert into public.parking_sessions (vehicle_id, operator_id, status, lot_id)
    values (v, pg_temp.id('user_a'), 'open', pg_temp.id('lot_a'));
    perform pg_temp.expect('default: stored', (
        select category_id from public.parking_sessions where vehicle_id = v), pg_temp.id('car_a'));
    delete from public.parking_sessions where vehicle_id = v;
end $$;

-- ---------------------------------------------------------------------------
-- 3. The online amount is the desk amount
-- ---------------------------------------------------------------------------
do $$
declare
    s integer := pg_temp.stay('BILFREE');
begin
    perform pg_temp.validate(s, 100);
    perform pg_temp.expect('online: a fully validated stay owes nothing',
        (public.session_settlement(s) ->> 'due')::integer, 0);
    perform pg_temp.expect_error('online: and cannot be charged', 'NothingToPayError',
        format('select public.create_session_payment_intent(%s, %L)', s, 'BILFREE'));
end $$;

-- 10000 x 1.2 = 12000, less 50 % = 6000, less a 2000 reward = 4000.
do $$
declare
    s integer := pg_temp.stay('BILALL', '90 minutes', '{"v": 1, "rule_name": "Peak",
        "kind": "multiplier", "multiplier_bps": 12000, "surcharge_amount": 0,
        "floor_bps": 10000, "ceiling_bps": 15000, "round_to": 1, "source": "checkin"}');
begin
    update public.parking_settings set loyalty_enabled = true where lot_id = pg_temp.id('lot_a');
    insert into public.loyalty_rewards (lot_id, plate, kind, fixed_amount, visits_required, expires_at)
    values (pg_temp.id('lot_a'), 'BILALL', 'fixed_amount', 2000, 5, now() + interval '10 days');
    perform pg_temp.validate(s, 50);
    perform pg_temp.expect('online: intent',
        (public.create_session_payment_intent(s, 'BILALL') ->> 'amount')::integer, 4000);
    perform pg_temp.expect('online: preview',
        (public.check_out_preview(s) ->> 'amount_due')::integer, 4000);
    perform pg_temp.expect('online: public page',
        (public.public_session_summary(s, 'BILALL') ->> 'amount_due')::integer, 4000);
    update public.parking_settings set loyalty_enabled = false where lot_id = pg_temp.id('lot_a');
end $$;

-- An intent frozen at the old price settles; the merchant that validates
-- afterwards is not billed for money the customer already paid.
do $$
declare
    s integer := pg_temp.stay('BILOLD');
    receipt jsonb;
begin
    insert into public.payment_intents (lot_id, kind, session_id, reference, amount, expires_at)
    values (pg_temp.id('lot_a'), 'session', s, 'PM-BILOLD', 10000, now() + interval '30 minutes');
    perform pg_temp.validate(s, 100);
    perform pg_temp.expect('old intent: applied', public.apply_payment_event('wompi', jsonb_build_object(
        'transaction_id', 'bil-old', 'reference', 'PM-BILOLD', 'status', 'APPROVED',
        'amount', 10000, 'currency', 'COP')) ->> 'outcome', 'applied');
    receipt := pg_temp.close(s);
    perform pg_temp.expect('old intent: charge', (receipt ->> 'amount_charged')::integer, 10000);
    perform pg_temp.expect('old intent: no benefit line', receipt -> 'fare_adjustments', '[]'::jsonb);
    perform pg_temp.expect('old intent: merchant owes nothing', (
        select status || ' ' || amount from public.merchant_validations where session_id = s),
        'forfeited 0');
end $$;

-- 6000 paid of 10000: a 100 % validation is worth the 4000 that remain.
do $$
declare
    s integer := pg_temp.stay('BILPART');
    receipt jsonb;
begin
    perform pg_temp.pay(s, 6000, '40 minutes');
    perform pg_temp.validate(s, 100);
    perform pg_temp.expect('part paid: nothing due',
        (public.session_settlement(s) ->> 'due')::integer, 0);
    receipt := pg_temp.close(s);
    perform pg_temp.expect('part paid: charge', (receipt ->> 'amount_charged')::integer, 6000);
    perform pg_temp.expect('part paid: merchant', (
        select status || ' ' || amount from public.merchant_validations where session_id = s),
        'applied 4000');
end $$;

-- A benefit already discounted from the online payment is still billed whole.
do $$
declare
    s integer := pg_temp.stay('BILPRE');
begin
    perform pg_temp.validate(s, 30);
    perform pg_temp.pay(s, 7000, '1 minute');
    perform pg_temp.expect('validated first: charge',
        (pg_temp.close(s) ->> 'amount_charged')::integer, 7000);
    perform pg_temp.expect('validated first: merchant', (
        select status || ' ' || amount from public.merchant_validations where session_id = s),
        'applied 3000');
end $$;

-- ---------------------------------------------------------------------------
-- 4. How old an entry time may be
-- ---------------------------------------------------------------------------
do $$
declare
    s integer;
    call text := 'select public.check_in(%L, %s, p_client_entry_time => %L)';
begin
    perform pg_temp.expect('entry: the limit', public.max_client_entry_age(), interval '7 days');
    perform pg_temp.expect_error('entry: 1970', 'InvalidEntryTimeError',
        format(call, 'BILOLD1', pg_temp.id('car_a'), '1970-01-01T00:00:00Z'));
    perform pg_temp.expect_error('entry: over the limit', 'InvalidEntryTimeError',
        format(call, 'BILOLD1', pg_temp.id('car_a'), now() - interval '7 days 1 second'));
    s := (public.check_in('BILOLD2', pg_temp.id('car_a'),
                          p_client_entry_time => now() - interval '7 days') ->> 'id')::integer;
    -- 168 h x 5000.
    perform pg_temp.expect('entry: a late offline entry is kept and closes',
        (pg_temp.close(s) ->> 'amount_charged')::integer, 840000);
end $$;

-- ---------------------------------------------------------------------------
-- 5. A discount never exceeds what the desk collects
-- ---------------------------------------------------------------------------
do $$
declare
    s integer := pg_temp.stay('BILDIS');
    receipt jsonb;
begin
    perform pg_temp.pay(s, 6000, '40 minutes');
    perform pg_temp.expect_error('discount: above the desk due', 'InvalidDiscountError',
        format('select pg_temp.close(%s, 5000)', s));
    perform pg_temp.pay(s, 6000, '1 minute');
    perform pg_temp.expect_error('discount: nothing due inside the grace', 'InvalidDiscountError',
        format('select pg_temp.close(%s, 1)', s));
    perform pg_temp.pay(s, 6000, '40 minutes');
    receipt := pg_temp.close(s, 4000);
    perform pg_temp.expect('discount: the whole desk due',
        (receipt ->> 'amount_charged')::integer, 6000);
    perform pg_temp.expect('discount: nothing left to collect',
        receipt ->> 'payment_method', 'online');

    s := pg_temp.stay('BILDIT');
    perform pg_temp.pay(s, 6000, '40 minutes');
    receipt := pg_temp.close(s, 1000);
    perform pg_temp.expect('discount: online paid + desk due',
        (receipt ->> 'amount_charged')::integer, 9000);
end $$;

-- The preview says what the desk collects if the ticket is lost: the fee less
-- the online payment, and nothing inside the grace window, as check_out does.
do $$
declare
    s integer;
    due integer;
    c record;
begin
    update public.parking_settings set lost_ticket_fee = 20000 where lot_id = pg_temp.id('lot_a');
    for c in select * from (values
        ('BILLOA', 0, '1 minute', 20000), ('BILLOB', 6000, '40 minutes', 14000),
        ('BILLOC', 6000, '1 minute', 0), ('BILLOD', 25000, '40 minutes', 0)
    ) as t(plate, paid, ago, expected) loop
        s := pg_temp.stay(c.plate);
        perform pg_temp.pay(s, c.paid, c.ago::interval);
        due := (public.check_out_preview(s) ->> 'lost_ticket_due')::integer;
        perform pg_temp.expect('lost ticket: preview ' || c.plate, due, c.expected);
        perform pg_temp.expect('lost ticket: check-out ' || c.plate, (public.check_out(
            s, p_lost_ticket => true, p_lost_ticket_reason => 'lost'
        ) ->> 'amount_charged')::integer - c.paid, due);
    end loop;
    update public.parking_settings set lost_ticket_fee = null where lot_id = pg_temp.id('lot_a');
end $$;

-- ---------------------------------------------------------------------------
-- 6. A hold in its grace window keeps its place
-- ---------------------------------------------------------------------------
do $$
declare
    lot integer := pg_temp.id('lot_a');
    walk_in text := format('select public.check_in(%L, %s)', 'BILWALK', pg_temp.id('moto_a'));
begin
    insert into public.category_reservations (plate, category_id, lot_id, reserved_from, reserved_until)
    values ('BILHOLD', pg_temp.id('moto_a'), lot, now() - interval '1 hour', now() - interval '5 minutes');

    update public.categories set capacity = 1 where id = pg_temp.id('moto_a');
    perform pg_temp.expect_error('grace: category', 'CategoryFullError', walk_in);
    update public.categories set capacity = 0 where id = pg_temp.id('moto_a');
    update public.parking_settings set moto_capacity = 1 where lot_id = lot;
    perform pg_temp.expect_error('grace: group', 'ParkingFullError', walk_in);
    perform pg_temp.expect('grace: price occupancy',
        public.pricing_group_occupancy(lot, 'moto'), 100);

    -- Every screen counts that hold too: none offers the place.
    perform pg_temp.expect('grace: capacity', (
        select format('%s %s %s', c ->> 'moto_reserved', c ->> 'reservations_active',
                      c ->> 'reservations_expiring')
          from public.capacity_snapshot() c), '1 1 0');
    perform pg_temp.expect('grace: board', (
        select string_agg(h ->> 'plate', ',')
          from jsonb_array_elements(public.slot_board() -> 'holds') h), 'BILHOLD');
    perform pg_temp.expect('grace: public page', (
        select (c ->> 'available')::integer
          from jsonb_array_elements(public.public_availability(lot) -> 'categories') c
         where (c ->> 'id')::integer = pg_temp.id('moto_a')), 0);
    update public.categories set capacity = 1 where id = pg_temp.id('moto_a');
    perform pg_temp.expect('grace: occupancy', (
        select format('%s %s %s %s', o ->> 'total_reserved', c ->> 'reserved',
                      c ->> 'available', c ->> 'is_full')
          from public.occupancy_snapshot() o, jsonb_array_elements(o -> 'by_category') c
         where (c ->> 'category_id')::integer = pg_temp.id('moto_a')), '1 1 0 true');
    update public.categories set capacity = 0 where id = pg_temp.id('moto_a');

    -- The holder converts the hold, then the place is really taken.
    perform public.check_in('BILHOLD', pg_temp.id('moto_a'));
    perform pg_temp.expect_error('grace: holder inside', 'ParkingFullError', walk_in);
    delete from public.parking_sessions s using public.vehicles v
     where v.id = s.vehicle_id and v.plate = 'BILHOLD';

    -- Without a grace window the late hold no longer counts.
    update public.category_reservations set status = 'active' where plate = 'BILHOLD';
    update public.parking_settings set reservation_grace_minutes = 0 where lot_id = lot;
    perform pg_temp.expect('grace: off', public.pricing_group_occupancy(lot, 'moto'), 0);
    perform pg_temp.expect('grace: off, screens',
        public.capacity_snapshot() ->> 'moto_reserved', '0');
    execute walk_in;
end $$;

-- ---------------------------------------------------------------------------
-- 7 and 8. Single-session half (the races are in billing_races.sh)
-- ---------------------------------------------------------------------------
do $$
declare
    s integer := pg_temp.stay('BILREV');
begin
    perform pg_temp.validate(s, 50);
    perform pg_temp.close(s);
    perform pg_temp.expect_error('revoke: applied', 'ValidationNotRevocableError', format(
        'select public.revoke_merchant_validation(%s, %L)',
        (select id from public.merchant_validations where session_id = s), 'mistake'));
end $$;

do $$
declare
    first jsonb;
begin
    first := public.check_in('BILKEY', pg_temp.id('car_a'), p_idempotency_key => 'bil-in');
    perform pg_temp.expect('key: entry replay',
        public.check_in('BILKEY', pg_temp.id('car_a'), p_idempotency_key => 'bil-in'), first);
    perform pg_temp.expect_error('key: another plate', 'IdempotencyKeyReusedError',
        format('select public.check_in(%L, %s, p_idempotency_key => %L)',
               'BILKEZ', pg_temp.id('car_a'), 'bil-in'));
end $$;

-- ---------------------------------------------------------------------------
-- Privileges: the new helpers are internal, the client RPCs keep their grants
-- ---------------------------------------------------------------------------
do $$
declare
    fn text;
begin
    foreach fn in array array[
        'public.category_in_lot(integer, integer)', 'public.set_session_category()',
        'public.max_client_entry_age()', 'public.session_settlement(integer, timestamptz)'
    ] loop
        if has_function_privilege('anon', fn, 'execute')
           or has_function_privilege('authenticated', fn, 'execute') then
            raise exception 'privileges: % is exposed', fn;
        end if;
    end loop;
    if has_table_privilege('authenticated', 'public.parking_sessions', 'UPDATE') then
        raise exception 'privileges: a client can rewrite a session';
    end if;
end $$;

-- ---------------------------------------------------------------------------
-- A charge whose answer was lost. The desk repeats it with the same key only
-- after the server said "closed": it must get the stored receipt, or a refusal.
-- ---------------------------------------------------------------------------
do $$
declare
    stay integer;
    receipt jsonb;
    movements integer;
begin
    perform pg_temp.as_admin('A');
    stay := pg_temp.stay('BLOST1');
    receipt := public.check_out(p_session_id => stay, p_payment_method => 'cash',
        p_cash_received => 20000, p_idempotency_key => 'lost-charge-1');
    select count(*) into movements from public.idempotency_keys;

    perform pg_temp.expect_error('lost charge: preview', 'SessionAlreadyClosedError',
        format('select public.check_out_preview(%s)', stay));
    perform pg_temp.expect('lost charge: stored receipt',
        public.check_out(p_session_id => stay, p_payment_method => 'cash',
            p_cash_received => 20000, p_idempotency_key => 'lost-charge-1'),
        receipt);
    perform pg_temp.expect_error('lost charge: other choice, new key',
        'SessionAlreadyClosedError',
        format('select public.check_out(p_session_id => %s, p_payment_method => ''cash'','
            || ' p_idempotency_key => ''lost-charge-2'')', stay));
    perform pg_temp.expect_error('lost charge: other choice, same key',
        'IdempotencyKeyReusedError',
        format('select public.check_out(p_session_id => %s, p_payment_method => ''cash'','
            || ' p_idempotency_key => ''lost-charge-1'')', stay));
    perform pg_temp.expect('lost charge: nothing else stored',
        (select count(*)::integer from public.idempotency_keys), movements);
end $$;

rollback;
