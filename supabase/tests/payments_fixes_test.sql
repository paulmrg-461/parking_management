-- Payments, invoicing, LPR, lot scope, public booking and AI ledger fixes
-- (0181-0183). Own transaction and own fixtures: independent of rpc_test.sql.
begin;
set local timezone = 'America/Bogota';
set local request.headers = '{"x-lot-id":"1"}';

insert into auth.users (id, email, raw_app_meta_data) values
    ('00000000-0000-0000-0000-00000000a001', 'pf-admin@parking.local', '{"role": "admin"}'),
    ('00000000-0000-0000-0000-00000000a002', 'pf-operator@parking.local', '{"role": "operator"}');

create or replace function pg_temp.actor(p_suffix text, p_lot integer default 1)
returns void language plpgsql as $$
begin
    perform set_config('request.jwt.claim.sub', case when p_suffix = '' then ''
        else '00000000-0000-0000-0000-00000000' || p_suffix end, true);
    perform set_config('request.headers',
        jsonb_build_object('x-lot-id', p_lot)::text, true);
end $$;

create or replace function pg_temp.fails_with(p_label text, p_sql text, p_error text)
returns void language plpgsql as $$
begin
    begin
        execute p_sql;
    exception when others then
        if sqlerrm like '%' || p_error || '%' then return; end if;
        raise exception '%: expected %, got %', p_label, p_error, sqlerrm;
    end;
    raise exception '%: expected %, but it succeeded', p_label, p_error;
end $$;

-- Lot 1 collects online; a second lot exists where nobody but A001 may act.
do $$
declare
    lot2 integer;
    category integer;
begin
    insert into public.parking_settings (lot_id) values (1) on conflict do nothing;
    update public.parking_settings
       set online_payments_enabled = true, online_payment_grace_minutes = 15,
           online_payment_min_amount = 0, business_timezone = 'America/Bogota'
     where lot_id = 1;
    insert into public.lot_members (lot_id, user_id, role)
    select 1, u.id, u.role from public.users u
     where u.auth_user_id::text like '%00000000a00_'
    on conflict do nothing;
    insert into public.categories (name, capacity, lot_id) values ('PF hourly', 0, 1)
    returning id into category;
    insert into public.tariffs (category_id, type, amount, active, lot_id)
    values (category, 'hourly', 5000, true, 1);
    insert into public.parking_lots (code, name) values ('PF2', 'Second lot')
    returning id into lot2;
    delete from public.lot_members where lot_id = lot2;
    insert into public.categories (name, capacity, lot_id) values ('PF hourly', 0, lot2);
    perform set_config('app.category', category::text, true);
    perform set_config('app.lot2', lot2::text, true);
end $$;

create or replace function pg_temp.new_session(
    p_plate text, p_entry interval, p_lot integer default 1)
returns integer language plpgsql as $$
declare
    vehicle integer;
    result integer;
begin
    insert into public.vehicles (plate, category_id)
    select p_plate, c.id from public.categories c
     where c.lot_id = p_lot and c.name = 'PF hourly'
    returning id into vehicle;
    insert into public.parking_sessions (vehicle_id, operator_id, lot_id, status, entry_time)
    select vehicle, u.id, p_lot, 'open', now() - p_entry
      from public.users u where u.auth_user_id = '00000000-0000-0000-0000-00000000a002'
    returning id into result;
    return result;
end $$;

create or replace function pg_temp.new_intent(
    p_session integer, p_ref text, p_amount integer, p_age interval)
returns bigint language sql as $$
    insert into public.payment_intents
        (lot_id, kind, session_id, reference, amount, created_at, expires_at)
    values (1, 'session', p_session, p_ref, p_amount,
            now() - p_age, now() - p_age + interval '30 minutes')
    returning id;
$$;

-- `p_ago` back-dates payment and approval: now() is constant inside the suite.
create or replace function pg_temp.event(
    p_ref text, p_status text, p_tx text, p_ago interval default '0')
returns jsonb language plpgsql as $$
declare
    result jsonb;
begin
    result := public.apply_payment_event('wompi', jsonb_build_object(
        'transaction_id', p_tx, 'reference', p_ref, 'status', p_status,
        'amount', (select amount from public.payment_intents where reference = p_ref),
        'currency', 'COP', 'method', 'CARD', 'occurred_at', now() - p_ago));
    if p_status = 'APPROVED' and (result ->> 'applied')::boolean then
        update public.payment_intents
           set approved_at = now() - p_ago, updated_at = now() - p_ago
         where reference = p_ref;
    end if;
    return result;
end $$;

create or replace function pg_temp.reviews(p_ref text, p_status text)
returns integer language sql as $$
    select count(*)::integer from public.notifications n
     where n.type = 'online_payment_review'
       and n.data ->> 'reference' = p_ref
       and n.data ->> 'payment_status' like p_status || '%';
$$;

-- ---------------------------------------------------------------------------
-- 1. reconcile: an expired intent is still asked for, and applied.
-- ---------------------------------------------------------------------------
do $$
declare
    s integer := pg_temp.new_session('PFR001', '50 minutes');
    expired bigint := pg_temp.new_intent(s, 'PF-REC-EXP', 5000, '40 minutes');
    fresh bigint := pg_temp.new_intent(s, 'PF-REC-NEW', 5000, '5 minutes');
    old bigint := pg_temp.new_intent(s, 'PF-REC-OLD', 5000, '25 hours');
    paid bigint := pg_temp.new_intent(s, 'PF-REC-PAID', 5000, '20 minutes');
    listed jsonb;
    result jsonb;
begin
    update public.payment_intents set status = 'approved' where id = paid;
    perform public.expire_payment_intents();
    if (select status from public.payment_intents where id = expired) <> 'expired' then
        raise exception 'reconcile: the fixture intent did not expire';
    end if;
    listed := public.list_reconcilable_payment_intents(10);
    if not listed @> jsonb_build_array(jsonb_build_object(
           'id', expired, 'reference', 'PF-REC-EXP', 'gateway', 'wompi', 'amount', 5000)) then
        raise exception 'reconcile: the expired intent was not listed: %', listed;
    end if;
    if listed @> jsonb_build_array(jsonb_build_object('id', fresh))
       or listed @> jsonb_build_array(jsonb_build_object('id', old))
       or listed @> jsonb_build_array(jsonb_build_object('id', paid)) then
        raise exception 'reconcile: a recent, old or settled intent was listed: %', listed;
    end if;
    result := pg_temp.event('PF-REC-EXP', 'APPROVED', 'TX-REC-1');
    if result ->> 'outcome' <> 'applied'
       or (select online_paid_amount from public.parking_sessions where id = s) <> 5000 then
        raise exception 'reconcile: the expired intent was not settled: %', result;
    end if;
    if public.list_reconcilable_payment_intents(10)
       @> jsonb_build_array(jsonb_build_object('id', expired)) then
        raise exception 'reconcile: a settled intent is still listed';
    end if;
end $$;

-- The checkout allows a second attempt on the same reference: a declined or
-- failed intent is still asked for, and its approved attempt settles.
do $$
declare
    s integer := pg_temp.new_session('PFR003', '50 minutes');
    declined bigint := pg_temp.new_intent(s, 'PF-REC-DEC', 5000, '20 minutes');
    failed bigint := pg_temp.new_intent(s, 'PF-REC-ERR', 5000, '20 minutes');
    listed jsonb;
    result jsonb;
begin
    perform pg_temp.event('PF-REC-DEC', 'DECLINED', 'TX-DEC-1');
    perform pg_temp.event('PF-REC-ERR', 'ERROR', 'TX-ERR-1');
    listed := public.list_reconcilable_payment_intents(10);
    if not listed @> jsonb_build_array(jsonb_build_object('id', declined))
       or not listed @> jsonb_build_array(jsonb_build_object('id', failed)) then
        raise exception 'reconcile: a declined or failed intent was not listed: %', listed;
    end if;
    result := pg_temp.event('PF-REC-DEC', 'APPROVED', 'TX-DEC-2');
    if result ->> 'outcome' <> 'applied' then
        raise exception 'reconcile: the second attempt did not settle: %', result;
    end if;
    perform pg_temp.event('PF-REC-DEC', 'ERROR', 'TX-DEC-1');
    if (select status from public.payment_intents where id = declined) <> 'approved'
       or (select online_paid_amount from public.parking_sessions where id = s) <> 5000 then
        raise exception 'reconcile: the first attempt downgraded the second';
    end if;
end $$;

-- 120 abandoned intents older than the paid one: rotation reaches everybody.
do $$
declare
    s integer := pg_temp.new_session('PFR002', '23 hours');
    seen bigint[] := '{}';
    batch jsonb;
    target bigint;
begin
    perform pg_temp.new_intent(s, 'PF-ABN-' || n, 5000,
                               interval '20 hours' + n * interval '1 minute')
       from generate_series(1, 120) n;
    update public.payment_intents set status = 'expired' where reference like 'PF-ABN-%';
    target := pg_temp.new_intent(s, 'PF-ABN-TARGET', 5000, '35 minutes');
    update public.payment_intents set status = 'expired' where id = target;
    for i in 1 .. 3 loop
        batch := public.list_reconcilable_payment_intents(10);
        if jsonb_array_length(batch) > 50 then
            raise exception 'reconcile: the batch has % intents', jsonb_array_length(batch);
        end if;
        if i = 1 and not batch @> jsonb_build_array(jsonb_build_object('id', target)) then
            raise exception 'reconcile: abandoned intents starved a recent one';
        end if;
        seen := seen || array(select (e ->> 'id')::bigint from jsonb_array_elements(batch) e);
    end loop;
    if (select count(*) from public.payment_intents
         where reference like 'PF-ABN-%' and not id = any(seen)) <> 0 then
        raise exception 'reconcile: three batches did not reach every intent';
    end if;
end $$;

-- ---------------------------------------------------------------------------
-- 3. VOIDED before APPROVED for the same transaction never settles.
-- ---------------------------------------------------------------------------
do $$
declare
    s integer := pg_temp.new_session('PFV001', '50 minutes');
    i bigint := pg_temp.new_intent(s, 'PF-VOID-1', 5000, '20 minutes');
    result jsonb;
begin
    result := pg_temp.event('PF-VOID-1', 'VOIDED', 'TX-V1');
    if result ->> 'outcome' <> 'unknown_transaction' then
        raise exception 'void first: the early void was applied: %', result;
    end if;
    result := pg_temp.event('PF-VOID-1', 'APPROVED', 'TX-V1');
    if (result ->> 'applied')::boolean or result ->> 'outcome' <> 'voided_first'
       or result ->> 'status' <> 'voided'
       or (select online_paid_amount from public.parking_sessions where id = s) <> 0
       or (select status from public.payment_intents where id = i) <> 'voided' then
        raise exception 'void first: a voided payment was credited: %', result;
    end if;
    if pg_temp.reviews('PF-VOID-1', 'VOIDED_FIRST') < 1 then
        raise exception 'void first: nobody was asked to review it';
    end if;
    -- A replay changes nothing; another, genuine transaction still settles.
    result := pg_temp.event('PF-VOID-1', 'APPROVED', 'TX-V1');
    if (result ->> 'duplicate')::boolean is not true then
        raise exception 'void first: the replay was processed: %', result;
    end if;
    result := pg_temp.event('PF-VOID-1', 'APPROVED', 'TX-V2');
    if result ->> 'outcome' <> 'applied'
       or (select online_paid_amount from public.parking_sessions where id = s) <> 5000 then
        raise exception 'void first: the genuine payment did not settle: %', result;
    end if;
    -- On a settled intent the voided transaction is no duplicate to refund.
    perform pg_temp.event('PF-VOID-1', 'VOIDED', 'TX-V3');
    result := pg_temp.event('PF-VOID-1', 'APPROVED', 'TX-V3');
    if result ->> 'outcome' <> 'voided_first' or result ->> 'status' <> 'approved'
       or exists (select 1 from public.payment_duplicate_charges
                   where duplicate_transaction_id = 'TX-V3') then
        raise exception 'void first: a voided transaction counted as a charge: %', result;
    end if;
end $$;

-- ---------------------------------------------------------------------------
-- 4. Voiding one of two payments recomputes the grace window.
-- ---------------------------------------------------------------------------
create or replace function pg_temp.two_payments(p_plate text)
returns integer language plpgsql as $$
declare
    s integer := pg_temp.new_session(p_plate, '170 minutes');
    gross integer := (public.session_settlement(s, now()) ->> 'gross')::integer;
begin
    if gross <= 5000 then raise exception 'grace: the fixture fare is %', gross; end if;
    perform pg_temp.new_intent(s, p_plate || '-A', 5000, '125 minutes');
    perform pg_temp.new_intent(s, p_plate || '-B', gross - 5000, '8 minutes');
    perform pg_temp.event(p_plate || '-A', 'APPROVED', 'TX-' || p_plate || '-A', '120 minutes');
    perform pg_temp.event(p_plate || '-B', 'APPROVED', 'TX-' || p_plate || '-B', '5 minutes');
    if (public.session_settlement(s, now()) ->> 'due')::integer <> 0 then
        raise exception 'grace: the paid stay still owes money';
    end if;
    return s;
end $$;

do $$
declare
    s integer;
    state jsonb;
begin
    -- The last payment is voided: the window goes back to the first one.
    s := pg_temp.two_payments('PFG001');
    perform pg_temp.event('PFG001-B', 'VOIDED', 'TX-PFG001-B');
    state := public.session_settlement(s, now());
    if (state ->> 'paid')::integer <> 5000 or (state ->> 'grace_active')::boolean
       or (state ->> 'due')::integer <> (state ->> 'gross')::integer - 5000
       or (select online_paid_at from public.parking_sessions where id = s)
          is distinct from now() - interval '120 minutes' then
        raise exception 'grace: voiding the last payment kept the window: %', state;
    end if;

    -- The first payment is voided: the second alone does not cover the stay.
    s := pg_temp.two_payments('PFG002');
    perform pg_temp.event('PFG002-A', 'VOIDED', 'TX-PFG002-A');
    state := public.session_settlement(s, now());
    if (state ->> 'due')::integer <> 5000 or (state ->> 'grace_active')::boolean then
        raise exception 'grace: a partial payment kept the window: %', state;
    end if;

    -- The same debt paid twice: voiding one leaves the stay paid, in grace.
    s := pg_temp.new_session('PFG003', '50 minutes');
    perform pg_temp.new_intent(s, 'PFG003-A', 5000, '12 minutes');
    perform pg_temp.new_intent(s, 'PFG003-B', 5000, '11 minutes');
    perform pg_temp.event('PFG003-A', 'APPROVED', 'TX-PFG003-A', '6 minutes');
    perform pg_temp.event('PFG003-B', 'APPROVED', 'TX-PFG003-B', '5 minutes');
    perform pg_temp.event('PFG003-A', 'VOIDED', 'TX-PFG003-A');
    state := public.session_settlement(s, now());
    if (state ->> 'paid')::integer <> 5000 or not (state ->> 'grace_active')::boolean then
        raise exception 'grace: the remaining full payment lost its window: %', state;
    end if;
    perform pg_temp.event('PFG003-B', 'VOIDED', 'TX-PFG003-B');
    if (select online_paid_amount from public.parking_sessions where id = s) <> 0
       or (select online_paid_at from public.parking_sessions where id = s) is not null then
        raise exception 'grace: a stay without payments keeps a payment date';
    end if;
end $$;

-- The window starts when the customer paid, not when the payment was credited.
do $$
declare
    s integer := pg_temp.new_session('PFG004', '200 minutes');
    price integer := (public.session_settlement(s, now() - interval '185 minutes')
                      ->> 'gross')::integer;
    result jsonb;
    state jsonb;
    receipt jsonb;
    bad text;
begin
    perform pg_temp.new_intent(s, 'PFG004-A', price, '185 minutes');
    result := public.apply_payment_event('wompi', jsonb_build_object(
        'transaction_id', 'TX-PFG004-A', 'reference', 'PFG004-A', 'status', 'APPROVED',
        'amount', price, 'currency', 'COP', 'occurred_at', now() - interval '3 hours'));
    state := public.session_settlement(s, now());
    if result ->> 'outcome' <> 'applied' or (state ->> 'paid')::integer <> price
       or (state ->> 'grace_active')::boolean
       or (state ->> 'due')::integer <> (state ->> 'gross')::integer - price
       or (state ->> 'due')::integer <= 0 then
        raise exception 'late credit: it opened a fresh window: % %', result, state;
    end if;
    -- Reports keep the moment of crediting; a void recomputes the same start.
    if (select approved_at from public.payment_intents where reference = 'PFG004-A') <> now()
       or public.session_online_paid_at(s) <> now() - interval '3 hours'
       or (select online_paid_at from public.parking_sessions where id = s)
          <> now() - interval '3 hours' then
        raise exception 'late credit: the payment and credit times are mixed up';
    end if;
    perform pg_temp.actor('a001');
    receipt := public.check_out(s, now(), null, 'cash', p_cash_received =>
                                (state ->> 'due')::integer);
    perform pg_temp.actor('');
    if (receipt ->> 'amount_charged')::integer <> (state ->> 'gross')::integer
       or (receipt ->> 'cash_change')::integer <> 0 then
        raise exception 'late credit: the desk did not collect the difference: %', receipt;
    end if;

    -- A payment time that cannot be true falls back to the moment of crediting.
    foreach bad in array array['', 'not a date', 'infinity',
                               (now() + interval '1 minute')::text,
                               (now() - interval '21 minutes')::text] loop
        if public.payment_event_time(bad, now() - interval '20 minutes') <> now() then
            raise exception 'late credit: the payment time "%" was trusted', bad;
        end if;
    end loop;
    if public.payment_event_time(null, now()) <> now() then
        raise exception 'late credit: a missing payment time did not fall back';
    end if;
end $$;

-- ---------------------------------------------------------------------------
-- 5. A second payment beyond the fare is reviewed; a legitimate one is not.
-- ---------------------------------------------------------------------------
do $$
begin
    if pg_temp.reviews('PFG003-B', 'OVERPAID') < 1 then
        raise exception 'overpaid: two payments of one debt were credited silently';
    end if;
    if pg_temp.reviews('PFG003-A', 'OVERPAID') <> 0
       or pg_temp.reviews('PFG001-A', 'OVERPAID') <> 0
       or pg_temp.reviews('PFG001-B', 'OVERPAID') <> 0 then
        raise exception 'overpaid: a payment that was due asked for a review';
    end if;
    if exists (select 1 from public.notifications n
                 join public.lot_members lm on lm.user_id = n.user_id and lm.lot_id = 1
                where n.data ->> 'payment_status' = 'OVERPAID' and lm.role <> 'admin') then
        raise exception 'overpaid: a non-admin was notified';
    end if;
end $$;

-- ---------------------------------------------------------------------------
-- 6. The sweeper never replaces a credited document; a person still can.
-- ---------------------------------------------------------------------------
do $$
declare
    credited integer := pg_temp.new_session('PFF001', '3 hours');
    never integer := pg_temp.new_session('PFF002', '3 hours');
    pass_vehicle integer;
    charge bigint;
    doc bigint;
    kind text;
begin
    perform pg_temp.actor('a001');
    insert into public.fiscal_settings (lot_id, mode, issuer_nit, issuer_legal_name,
                                        municipality_code, started_at)
    values (1, 'always', '900123456', 'Parking SAS', '11001', now() - interval '2 days')
    on conflict (lot_id) do update set mode = 'always', issuer_nit = '900123456',
        issuer_legal_name = 'Parking SAS', municipality_code = '11001',
        started_at = now() - interval '2 days';
    foreach kind in array array['pos', 'invoice', 'credit_note'] loop
        perform public.save_fiscal_resolution(jsonb_build_object(
            'doc_type', kind, 'resolution_number', 'PF-' || kind,
            'prefix', upper(left(kind, 2)), 'range_from', 1, 'range_to', 5000,
            'valid_from', current_date - 1, 'valid_to', current_date + 365));
    end loop;
    update public.parking_sessions
       set status = 'closed', exit_time = now() - interval '20 minutes',
           amount_charged = 9000, payment_method = 'cash',
           closed_recorded_at = now() - interval '20 minutes'
     where id in (credited, never);
    select vehicle_id into pass_vehicle from public.parking_sessions where id = never;
    insert into public.monthly_passes (vehicle_id, start_date, end_date, amount, lot_id)
    values (pass_vehicle, current_date, current_date + 30, 80000, 1);
    update public.monthly_pass_payments p
       set status = 'paid', payment_method = 'cash', paid_at = now() - interval '20 minutes'
      from public.monthly_passes mp
     where mp.id = p.monthly_pass_id and mp.vehicle_id = pass_vehicle
    returning p.id into charge;

    perform public.enqueue_pending_fiscal_documents();
    if (select count(*) from public.fiscal_documents
         where (source_kind, source_id) in (('session', credited), ('session', never),
                                            ('pass_payment', charge))) <> 3 then
        raise exception 'sweeper: a source without a document was not invoiced';
    end if;

    for doc in select id from public.fiscal_documents
                where (source_kind, source_id) in (('session', credited), ('pass_payment', charge))
    loop
        update public.fiscal_documents set status = 'accepted', accepted_at = now() where id = doc;
        perform public.request_credit_note(doc, 'Anulada por el cliente');
        update public.fiscal_documents set status = 'accepted', accepted_at = now()
         where related_document_id = doc;
        update public.fiscal_documents set voided_at = now() where id = doc;
    end loop;
    if public.enqueue_pending_fiscal_documents() <> 0 then
        raise exception 'sweeper: a credited source was invoiced again';
    end if;
    if (public.issue_fiscal_document('session', credited, null) ->> 'created')::boolean
       is not true then
        raise exception 'sweeper: the manual reissue was refused';
    end if;
end $$;

-- ---------------------------------------------------------------------------
-- 7. LPR reads the pass on the lot's own calendar day.
-- ---------------------------------------------------------------------------
do $$
declare
    -- One of the two always sits on another date than Bogota.
    zone text := case
        when (now() at time zone 'Pacific/Kiritimati')::date
             <> (now() at time zone 'America/Bogota')::date
        then 'Pacific/Kiritimati' else 'Pacific/Pago_Pago' end;
    lot_day date := (now() at time zone zone)::date;
    bogota_day date := (now() at time zone 'America/Bogota')::date;
    ahead boolean := lot_day > bogota_day;
    camera integer;
    valid_vehicle integer;
    other_vehicle integer;
    response jsonb;
begin
    perform pg_temp.actor('a001');
    update public.parking_settings set business_timezone = zone where lot_id = 1;
    camera := (public.register_lot_device('camera', 'PF camera') ->> 'id')::integer;
    perform public.set_lpr_camera_direction(camera, 'entry');
    perform public.set_lpr_settings(p_mode => 'assist');
    update public.lpr_settings set min_votes = 1 where lot_id = 1;
    insert into public.vehicles (plate, category_id)
    values ('PFL001', current_setting('app.category')::integer) returning id into valid_vehicle;
    insert into public.vehicles (plate, category_id)
    values ('PFL002', current_setting('app.category')::integer) returning id into other_vehicle;
    -- PFL001 is valid on the lot's day only; PFL002 on Bogota's day only.
    insert into public.monthly_passes (vehicle_id, start_date, end_date, amount, lot_id) values
        (valid_vehicle, case when ahead then lot_day else lot_day - 5 end,
                        case when ahead then lot_day + 5 else lot_day end, 80000, 1),
        (other_vehicle, case when ahead then bogota_day - 5 else bogota_day end,
                        case when ahead then bogota_day else bogota_day + 5 end, 80000, 1);
    perform pg_temp.actor('');
    response := public.device_ingest_lpr_read(camera, gen_random_uuid(), 'PFL001', 0.95, now());
    if (select has_pass from public.lpr_events where plate = 'PFL001') is not true then
        raise exception 'lpr: the pass valid on the lot day was missed (%): %', zone, response;
    end if;
    perform public.device_ingest_lpr_read(camera, gen_random_uuid(), 'PFL002', 0.95, now());
    if (select has_pass from public.lpr_events where plate = 'PFL002') is not false then
        raise exception 'lpr: a pass valid on the Bogota day only was accepted (%)', zone;
    end if;
    update public.parking_settings set business_timezone = 'America/Bogota' where lot_id = 1;
end $$;

-- ---------------------------------------------------------------------------
-- 8. resolve_lot follows current_lot_id for an explicit lot, never wider.
-- ---------------------------------------------------------------------------
do $$
declare
    lot2 integer := current_setting('app.lot2')::integer;
    category integer;
    camera integer;
    event_id bigint;
    replay jsonb;
begin
    perform pg_temp.actor('a001', lot2);
    if exists (select 1 from public.lot_members lm where lm.lot_id = lot2) then
        raise exception 'resolve_lot: the second lot has members';
    end if;
    if public.resolve_lot(lot2) <> lot2 or public.current_lot_id() <> lot2 then
        raise exception 'resolve_lot: the platform admin got another lot';
    end if;
    perform pg_temp.fails_with('resolve_lot: a lot that does not exist',
        'select public.resolve_lot(999999)', 'LotRequiredError');

    -- An offline replay names its lot while the header has moved on.
    select id into category from public.categories where lot_id = lot2;
    perform pg_temp.actor('a001', 1);
    replay := public.check_in(p_plate => 'PFS001', p_category_id => category,
        p_client_entry_time => now(), p_lot_id => lot2, p_idempotency_key => 'pf-replay-1');
    if (replay ->> 'lot_id')::integer <> lot2 then
        raise exception 'resolve_lot: the replay landed in another lot: %', replay;
    end if;

    -- The gate confirmation of a lot the platform admin does not belong to.
    perform pg_temp.actor('a001', lot2);
    camera := (public.register_lot_device('camera', 'PF gate') ->> 'id')::integer;
    insert into public.lpr_events (lot_id, device_id, direction, plate, confidence, votes, status, reason)
    values (lot2, camera, 'entry', 'PFS002', 0.9, 3, 'pending', 'assist_mode')
    returning id into event_id;
    perform public.confirm_lpr_entry(event_id, null, category);

    -- An operator of lot 1 stays out; without a session nobody gets a lot.
    perform pg_temp.actor('a002', 1);
    if public.resolve_lot(1) <> 1 then
        raise exception 'resolve_lot: a member lost its lot';
    end if;
    perform pg_temp.fails_with('resolve_lot: a non-member',
        format('select public.resolve_lot(%s)', lot2), 'LotRequiredError');
    perform pg_temp.actor('');
    perform pg_temp.fails_with('resolve_lot: no session',
        format('select public.resolve_lot(%s)', lot2), 'InvalidTokenError');
end $$;

-- ---------------------------------------------------------------------------
-- 9. The public surface answers the same for a parked plate and any other.
-- ---------------------------------------------------------------------------
do $$
begin
    perform pg_temp.new_session('PFB001', '10 minutes', current_setting('app.lot2')::integer);
    perform pg_temp.new_session('PFB002', '10 minutes', 1);
    perform pg_temp.new_session('PFB003', '10 minutes', current_setting('app.lot2')::integer);
    update public.parking_settings
       set waitlist_enabled = true, public_booking_captcha = false,
           public_booking_hourly_limit = 100, waitlist_max_entries = 100
     where lot_id = 1;
end $$;

set local role anon;
do $$
declare
    category integer := current_setting('app.category')::integer;
    plate text;
    booking jsonb;
    phone bigint := 3001234560;
begin
    perform set_config('request.jwt.claim.sub', '', true);
    -- In another lot, in this lot, nowhere: the same answer.
    foreach plate in array array['PFB001', 'PFB002', 'PFB009'] loop
        phone := phone + 1;
        booking := public.public_create_reservation(1, plate, category,
            now() + interval '2 hours', 'Cliente', phone::text);
        if booking ->> 'status' <> 'active' or booking ->> 'plate' <> plate then
            raise exception 'public booking: % answered %', plate, booking;
        end if;
        -- With space left the waitlist says so, whatever the plate.
        perform pg_temp.fails_with('waitlist with space: ' || plate, format(
            'select public.public_join_waitlist(1, %L, %s, now() + interval ''3 hours'', 60, %L, %L)',
            plate, category, 'Cliente', phone::text), 'WaitlistNotNeededError');
    end loop;
end $$;
reset role;

update public.categories set capacity = 1 where id = current_setting('app.category')::integer;
set local role anon;
do $$
declare
    category integer := current_setting('app.category')::integer;
    plate text;
    phone bigint := 3001234570;
begin
    foreach plate in array array['PFB003', 'PFB008'] loop
        phone := phone + 1;
        perform pg_temp.fails_with('full booking: ' || plate, format(
            'select public.public_create_reservation(1, %L, %s, now() + interval ''2 hours'', %L, %L)',
            plate, category, 'Cliente', phone::text), 'CategoryFullError');
        if public.public_join_waitlist(1, plate, category, now() + interval '3 hours', 60,
                                       'Cliente', phone::text) ->> 'status' <> 'waiting' then
            raise exception 'waitlist: % could not join', plate;
        end if;
    end loop;
    perform pg_temp.fails_with('anon calls the capacity check',
        format('select public.public_capacity_check(1, %s)', category), 'permission denied');
end $$;
reset role;

-- Staff keep the precise error.
update public.categories set capacity = 0 where id = current_setting('app.category')::integer;
do $$
begin
    perform pg_temp.actor('a002');
    perform pg_temp.fails_with('staff hold for a parked plate', format(
        'select public.create_reservation(%L, %s, now() + interval ''2 hours'')',
        'PFB003', current_setting('app.category')), 'VehicleAlreadyInsideError');
end $$;

-- ---------------------------------------------------------------------------
-- 10. AI ledger: the service role closes the reservation without the user.
-- ---------------------------------------------------------------------------
do $$
declare
    request bigint;
    usage jsonb := '{"status": "ok", "model": "m", "input_tokens": 120, "output_tokens": 30}';
    used integer;
    before_close jsonb;
begin
    perform pg_temp.actor('a001');
    request := (public.ai_budget_reserve('report_assistant', 60000) ->> 'request_id')::bigint;
    -- The token expired: no user behind the call.
    perform pg_temp.actor('');
    if public.ai_usage_close(request, current_setting('app.lot2')::integer, 'report_assistant', usage)
       or public.ai_usage_close(request, 1, 'damage_compare', usage)
       or public.ai_usage_close(request + 1000, 1, 'report_assistant', usage) then
        raise exception 'ai close: a reservation of somebody else was closed';
    end if;
    perform pg_temp.fails_with('ai close: a status that is not final', format(
        'select public.ai_usage_close(%s, 1, %L, %L)', request, 'report_assistant',
        '{"status": "reserved"}'), 'InvalidDataError');
    if not public.ai_usage_close(request, 1, 'report_assistant', usage) then
        raise exception 'ai close: the reservation was not closed';
    end if;
    perform pg_temp.actor('a001');
    used := (public.ai_budget_status('report_assistant') ->> 'used_tokens')::integer;
    if used <> 150 then
        raise exception 'ai close: the lot is charged % tokens instead of 150', used;
    end if;
    select to_jsonb(r) into before_close from public.ai_requests r where r.id = request;
    if public.ai_usage_close(request, 1, 'report_assistant', '{"status": "error"}')
       or (select to_jsonb(r) from public.ai_requests r where r.id = request) <> before_close then
        raise exception 'ai close: a closed reservation was reopened';
    end if;
    -- Functions deployed before 0183 keep using the caller's RPC.
    request := (public.ai_budget_reserve('report_assistant', 60000) ->> 'request_id')::bigint;
    perform public.ai_usage_record(request, usage);
end $$;

-- ---------------------------------------------------------------------------
-- Grants of what these migrations created or replaced.
-- ---------------------------------------------------------------------------
do $$
declare
    fn text;
begin
    foreach fn in array array[
        'public.ai_usage_close(bigint, integer, text, jsonb)',
        'public.public_capacity_check(integer, integer)',
        'public.session_online_paid_at(integer)',
        'public.payment_event_time(text, timestamptz)',
        'public.list_reconcilable_payment_intents(integer)',
        'public.settle_payment_intent(bigint)',
        'public.apply_payment_event(text, jsonb)',
        'public.enqueue_pending_fiscal_documents()',
        'public.device_ingest_lpr_read(integer, uuid, text, numeric, timestamptz, text)'
    ] loop
        if has_function_privilege('anon', fn, 'execute')
           or has_function_privilege('authenticated', fn, 'execute')
           or not has_function_privilege('service_role', fn, 'execute') then
            raise exception 'grants: % must be service_role only', fn;
        end if;
    end loop;
    if has_function_privilege('anon', 'public.resolve_lot(integer)', 'execute')
       or not has_function_privilege('authenticated', 'public.resolve_lot(integer)', 'execute') then
        raise exception 'grants: resolve_lot is for signed-in users only';
    end if;
end $$;
rollback;
