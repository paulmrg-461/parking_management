-- The receipt of a monthly pass payment (0200). Own transaction and fixtures.
-- now() is constant here, so payments are back-dated to come before the edits.
begin;

insert into auth.users (id, email, raw_app_meta_data, raw_user_meta_data) values
    ('00000000-0000-0000-0000-00000000ee01', 'pr-admin@parking.local',
     '{"role": "operator"}', '{"display_name": "Luis Admin"}'),
    ('00000000-0000-0000-0000-00000000ee02', 'pr-ana@parking.local', '{"role": "operator"}', '{}'),
    ('00000000-0000-0000-0000-00000000ee03', 'pr-other@parking.local', '{"role": "operator"}', '{}');

create function pg_temp.lot(p_code text) returns integer language sql as $$
    select id from public.parking_lots where code = p_code
$$;
create function pg_temp.act(p_who text, p_lot text default 'PR1') returns void
language plpgsql as $$
begin
    perform set_config('request.jwt.claim.sub',
        (select auth_user_id::text from public.users where username = 'pr-' || p_who), true);
    perform set_config('request.headers',
        jsonb_build_object('x-lot-id', pg_temp.lot(p_lot))::text, true);
end $$;
create function pg_temp.eq(p_label text, p_actual anyelement, p_expected anyelement)
returns void language plpgsql as $$
begin
    if p_actual is distinct from p_expected then
        raise exception 'pass receipt: %: expected %, got %', p_label, p_expected, p_actual;
    end if;
end $$;
create function pg_temp.refused(p_label text, p_pass bigint, p_error text)
returns void language plpgsql as $$
begin
    begin
        perform public.pass_payment_receipt(p_pass);
    exception when others then
        perform pg_temp.eq(p_label, sqlerrm, p_error);
        return;
    end;
    raise exception 'pass receipt: %: it was answered', p_label;
end $$;

do $$
begin
    insert into public.parking_lots (code, name) values ('PR1', 'Pass 1'), ('PR2', 'Pass 2');
    insert into public.parking_settings (lot_id, name)
    select id, name from public.parking_lots where code in ('PR1', 'PR2')
    on conflict (lot_id) do nothing;
    update public.parking_settings set business_timezone = 'America/Sao_Paulo'
     where lot_id = pg_temp.lot('PR1');
    delete from public.lot_members where user_id in (
        select id from public.users where username like 'pr-%');
    insert into public.lot_members (lot_id, user_id, role)
    select pg_temp.lot(member.lot), u.id, member.role
      from (values ('PR1', 'admin', 'admin'), ('PR2', 'admin', 'operator'),
                   ('PR1', 'ana', 'operator'), ('PR2', 'other', 'admin'))
           as member (lot, who, role)
      join public.users u on u.username = 'pr-' || member.who;
    insert into public.categories (name, lot_id) values ('pr-car', pg_temp.lot('PR1'));
end $$;

-- A pass of January 2026 with its pending charge.
create function pg_temp.pass(p_plate text) returns bigint language plpgsql as $$
declare
    car integer;
    result bigint;
begin
    insert into public.vehicles (plate, category_id)
    select p_plate, c.id from public.categories c where c.name = 'pr-car'
    returning id into car;
    insert into public.monthly_passes (vehicle_id, start_date, end_date, amount, lot_id)
    values (car, '2026-01-01', '2026-01-31', 90000, pg_temp.lot('PR1'))
    returning id into result;
    return result;
end $$;
create function pg_temp.pay(p_pass bigint, p_method text, p_ago interval) returns void
language sql as $$
    update public.monthly_pass_payments
       set status = 'paid', payment_method = p_method, paid_at = now() - p_ago
     where monthly_pass_id = p_pass
$$;
create function pg_temp.period(p_pass bigint) returns text language sql as $$
    select concat_ws(' ', r ->> 'period_start', r ->> 'period_end')
      from public.pass_payment_receipt(p_pass) r
$$;

-- 1. A desk payment, with who registered it and the lot's own time.
do $$
declare
    pass bigint := pg_temp.pass('PRC001');
    charge bigint := (select id from public.monthly_pass_payments where monthly_pass_id = pass);
    receipt jsonb;
begin
    perform pg_temp.act('admin');
    perform pg_temp.eq('nothing before it is paid', public.pass_payment_receipt(pass), null::jsonb);
    perform public.register_pass_payment(charge, 'transfer');
    update public.monthly_pass_payments set paid_at = '2026-12-02T01:30:00Z' where id = charge;
    receipt := public.pass_payment_receipt(pass);
    perform pg_temp.eq('receipt', receipt, jsonb_build_object(
        'payment_id', charge, 'plate', 'PRC001', 'amount', 90000,
        'payment_method', 'transfer', 'paid_at_local', '2026-12-01T22:30:00',
        'due_date', '2026-01-01', 'period_start', '2026-01-01',
        'period_end', '2026-01-31', 'registered_by', 'Luis Admin', 'voided', false));
    update public.monthly_pass_payments set status = 'waived' where id = charge;
    perform pg_temp.eq('a waived charge was not paid', public.pass_payment_receipt(pass), null::jsonb);
end $$;

-- 2. The period is the one that was paid, also after the pass moved on.
do $$
declare
    pass bigint := pg_temp.pass('PRC002');
begin
    perform pg_temp.act('admin');
    -- Corrected before the payment: those are the dates that were paid.
    update public.monthly_passes set start_date = '2026-01-05', end_date = '2026-02-03' where id = pass;
    update public.audit_log set created_at = now() - interval '20 days'
     where table_name = 'monthly_passes' and entity_id = pass::text;
    perform pg_temp.pay(pass, 'cash', interval '10 days');
    perform pg_temp.eq('corrected before', pg_temp.period(pass), '2026-01-05 2026-02-03');
    -- Renewed by hand twice: the first change after the payment tells.
    update public.monthly_passes set start_date = '2026-02-04', end_date = '2026-03-05' where id = pass;
    update public.monthly_passes set start_date = '2026-03-06', end_date = '2026-04-04' where id = pass;
    perform pg_temp.eq('renewed after', pg_temp.period(pass), '2026-01-05 2026-02-03');
    -- Older than the audit trail: unknown beats wrong.
    perform pg_temp.pay(pass, 'cash', interval '400 days');
    delete from public.audit_log where table_name = 'monthly_passes' and entity_id = pass::text;
    perform pg_temp.eq('no trail left', pg_temp.period(pass), '');
    perform pg_temp.eq('the due date is still there',
        public.pass_payment_receipt(pass) ->> 'due_date', '2026-01-01');
    update public.monthly_passes set start_date = '2026-01-01' where id = pass;
    delete from public.audit_log where table_name = 'monthly_passes' and entity_id = pass::text;
    perform pg_temp.eq('old and never moved', pg_temp.period(pass), '2026-01-01 2026-04-04');
end $$;

-- 3. An online payment that the gateway voided says so.
do $$
declare
    old_pass bigint := pg_temp.pass('PRC003');
    pass bigint := pg_temp.pass('PRC004');
    offer bigint;
begin
    perform pg_temp.act('admin');
    perform pg_temp.pay(pass, 'online', interval '1 day');
    insert into public.pass_renewal_offers (
        lot_id, monthly_pass_id, token, period_start, period_end, amount,
        status, expires_at, renewal_pass_id)
    values (pg_temp.lot('PR1'), old_pass, 'pr-token', '2026-01-01', '2026-01-31', 90000,
            'paid', now(), pass)
    returning id into offer;
    insert into public.payment_intents (
        lot_id, kind, pass_renewal_offer_id, reference, amount, status, expires_at)
    values (pg_temp.lot('PR1'), 'pass', offer, 'pr-1', 90000, 'approved', now());
    perform pg_temp.eq('approved', public.pass_payment_receipt(pass) -> 'voided', 'false'::jsonb);
    perform pg_temp.eq('nobody at the desk',
        public.pass_payment_receipt(pass) -> 'registered_by', 'null'::jsonb);
    update public.payment_intents set status = 'voided' where reference = 'pr-1';
    perform pg_temp.eq('voided', public.pass_payment_receipt(pass) -> 'voided', 'true'::jsonb);
    insert into public.payment_intents (
        lot_id, kind, pass_renewal_offer_id, reference, amount, status, expires_at)
    values (pg_temp.lot('PR1'), 'pass', offer, 'pr-2', 90000, 'approved', now());
    perform pg_temp.eq('another payment covers it',
        public.pass_payment_receipt(pass) -> 'voided', 'false'::jsonb);
    -- The desk collected it: the void is about other money.
    update public.payment_intents set status = 'voided' where reference = 'pr-2';
    perform pg_temp.pay(pass, 'cash', interval '1 day');
    perform pg_temp.eq('paid at the desk',
        public.pass_payment_receipt(pass) -> 'voided', 'false'::jsonb);
end $$;

-- 4. Security: only an admin of the lot of the pass, and it writes nothing.
do $$
declare
    pass bigint := pg_temp.pass('PRC005');
    fn text := 'public.pass_payment_receipt(bigint)';
    helper text := 'public.paid_pass_period(public.monthly_pass_payments)';
begin
    perform pg_temp.pay(pass, 'cash', interval '1 day');
    perform pg_temp.act('ana');
    perform pg_temp.refused('an operator', pass, 'AdminRequiredError');
    perform pg_temp.act('admin', 'PR2');
    perform pg_temp.refused('an admin elsewhere', pass, 'AdminRequiredError');
    perform pg_temp.act('other', 'PR2');
    perform pg_temp.refused('the admin of another lot', pass, 'PaymentNotFoundError');
    perform pg_temp.act('other');
    perform pg_temp.refused('a lot that is not theirs', pass, 'AdminRequiredError');
    perform pg_temp.act('admin');
    perform pg_temp.refused('an unknown pass', 0, 'PaymentNotFoundError');
    perform pg_temp.eq('admins ask', has_function_privilege('authenticated', fn, 'execute'), true);
    perform pg_temp.eq('anon does not', has_function_privilege('anon', fn, 'execute'), false);
    perform pg_temp.eq('the helper is private',
        has_function_privilege('authenticated', helper, 'execute')
        or has_function_privilege('anon', helper, 'execute'), false);
    perform pg_temp.eq('read-only', (select provolatile from pg_proc
        where oid = fn::regprocedure), 's'::"char");
end $$;

rollback;
