-- Invoice requests, sweeper failures and pass payments without a document
-- (0186-0187). Own transaction and own fixtures: independent of rpc_test.sql.
begin;
set local timezone = 'America/Bogota';

insert into auth.users (id, email, raw_app_meta_data) values
    ('00000000-0000-0000-0000-00000000f001', 'fr-admin@parking.local', '{"role": "admin"}'),
    ('00000000-0000-0000-0000-00000000f002', 'fr-operator@parking.local', '{"role": "operator"}');

create or replace function pg_temp.actor(p_suffix text, p_lot integer default null)
returns void language plpgsql as $$
begin
    perform set_config('request.jwt.claim.sub',
        '00000000-0000-0000-0000-00000000' || p_suffix, true);
    perform set_config('request.headers', jsonb_build_object('x-lot-id',
        coalesce(p_lot::text, current_setting('app.fr_lot')))::text, true);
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

create or replace function pg_temp.customer(p_name text default 'Ana Cliente')
returns jsonb language sql as $$
    select jsonb_build_object('document_type', 'nit', 'document_number', '900 555 111',
                              'name', p_name, 'email', 'ana@example.com');
$$;

create or replace function pg_temp.new_session(
    p_plate text, p_closed_ago interval, p_amount integer default 9000)
returns integer language plpgsql as $$
declare
    vehicle integer;
    result integer;
begin
    insert into public.vehicles (plate, category_id)
    values (p_plate, current_setting('app.fr_category')::integer) returning id into vehicle;
    insert into public.parking_sessions (vehicle_id, operator_id, lot_id, status, entry_time)
    select vehicle, u.id, current_setting('app.fr_lot')::integer, 'open', now() - interval '5 hours'
      from public.users u where u.auth_user_id = '00000000-0000-0000-0000-00000000f002'
    returning id into result;
    if p_closed_ago is not null then
        perform pg_temp.close(result, p_closed_ago, p_amount);
    end if;
    return result;
end $$;

create or replace function pg_temp.close(
    p_session integer, p_ago interval, p_amount integer default 9000)
returns void language sql as $$
    update public.parking_sessions
       set status = 'closed', exit_time = now() - p_ago, amount_charged = p_amount,
           payment_method = 'cash', closed_recorded_at = now() - p_ago
     where id = p_session;
$$;

create or replace function pg_temp.resolution(p_kind text)
returns void language sql as $$
    select public.save_fiscal_resolution(jsonb_build_object(
        'doc_type', p_kind, 'resolution_number', 'FR-' || p_kind,
        'prefix', upper(left(p_kind, 3)), 'range_from', 1, 'range_to', 5000,
        'valid_from', current_date - 1, 'valid_to', current_date + 365));
$$;

-- Live document of a source as `type:customer`, null when there is none.
create or replace function pg_temp.doc(p_kind text, p_id bigint)
returns text language sql as $$
    select string_agg(d.doc_type || ':' || coalesce(d.customer_name, '-'), ',')
      from public.fiscal_documents d
     where d.source_kind = p_kind and d.source_id = p_id and d.voided_at is null
       and d.doc_type <> 'credit_note';
$$;

create or replace function pg_temp.notices()
returns integer language sql as $$
    select count(*)::integer from public.notifications n
     where n.type = 'fiscal_document_failed'
       and n.lot_id = current_setting('app.fr_lot')::integer;
$$;

do $$
declare
    lot integer;
    lot2 integer;
    lot3 integer;
    category integer;
begin
    insert into public.parking_lots (code, name) values ('FR1', 'Requests')
    returning id into lot;
    insert into public.parking_lots (code, name) values ('FR2', 'Other')
    returning id into lot2;
    insert into public.parking_lots (code, name) values ('FR3', 'No members')
    returning id into lot3;
    delete from public.lot_members where lot_id = lot3;
    insert into public.parking_settings (lot_id) values (lot), (lot2) on conflict do nothing;
    delete from public.lot_members where lot_id in (lot, lot2);
    insert into public.lot_members (lot_id, user_id, role)
    select l, u.id, u.role from public.users u, unnest(array[lot, lot2]) l
     where u.auth_user_id::text like '%00000000f00_'
       and (l = lot or u.role = 'operator');
    insert into public.categories (name, capacity, lot_id) values ('FR', 0, lot)
    returning id into category;
    insert into public.fiscal_settings (lot_id, mode, issuer_nit, issuer_legal_name,
                                        municipality_code, started_at)
    values (lot, 'always', '900123456', 'Parking SAS', '11001', now() - interval '60 days');
    perform set_config('app.fr_lot', lot::text, true);
    perform set_config('app.fr_lot2', lot2::text, true);
    perform set_config('app.fr_lot3', lot3::text, true);
    perform set_config('app.fr_category', category::text, true);
    perform pg_temp.actor('f001');
    perform pg_temp.resolution('pos');
    perform pg_temp.resolution('credit_note');
end $$;

-- ---------------------------------------------------------------------------
-- 1. A refused invoice keeps its customer, warns once and is issued later.
-- ---------------------------------------------------------------------------
do $$
declare
    s integer := pg_temp.new_session('FRQ001', '20 minutes');
    plain integer := pg_temp.new_session('FRQ002', '20 minutes');
    result jsonb;
    before integer := pg_temp.notices();
begin
    perform pg_temp.actor('f002');
    perform pg_temp.fails_with('no numbering',
        format('select public.issue_fiscal_document(''session'', %s, pg_temp.customer())', s),
        'FiscalResolutionMissingError');
    result := public.request_fiscal_invoice('session', s, pg_temp.customer('Old name'));
    result := public.request_fiscal_invoice('session', s, pg_temp.customer());
    if result <> '{"outcome": "stored"}'::jsonb then
        raise exception 'request: not stored: %', result;
    end if;

    perform public.enqueue_pending_fiscal_documents();
    perform public.enqueue_pending_fiscal_documents();
    if pg_temp.doc('session', s) is not null then
        raise exception 'request: the sweeper ignored the customer: %', pg_temp.doc('session', s);
    end if;
    if pg_temp.doc('session', plain) is distinct from 'pos:-' then
        raise exception 'request: a failure blocked another source';
    end if;
    if pg_temp.notices() <> before + 1 then
        raise exception 'request: expected one notice, got %', pg_temp.notices() - before;
    end if;
    if exists (select 1 from public.notifications n
                where n.type = 'fiscal_document_failed'
                  and (n.title || n.body || n.data::text) ~* '900555111|ana') then
        raise exception 'request: the notice carries the customer';
    end if;

    perform pg_temp.actor('f001');
    perform pg_temp.resolution('invoice');
    perform public.enqueue_pending_fiscal_documents();
    if pg_temp.doc('session', s) is distinct from 'invoice:Ana Cliente' then
        raise exception 'request: the invoice was not issued: %', pg_temp.doc('session', s);
    end if;
    if exists (select 1 from public.fiscal_invoice_requests where source_id = s) then
        raise exception 'request: the customer was kept after issuing';
    end if;
end $$;

-- ---------------------------------------------------------------------------
-- 2. Offline: the request may arrive before its check-out, from another lot
--    selection, and also works in `on_request` mode.
-- ---------------------------------------------------------------------------
do $$
declare
    s integer := pg_temp.new_session('FRQ003', null);
    lot integer := current_setting('app.fr_lot')::integer;
    result jsonb;
begin
    update public.fiscal_settings set mode = 'on_request' where lot_id = lot;
    perform pg_temp.actor('f002', current_setting('app.fr_lot2')::integer);
    result := public.request_fiscal_invoice('session', s, pg_temp.customer(), lot);
    if result ->> 'outcome' <> 'stored' then
        raise exception 'offline: an open session was refused: %', result;
    end if;
    perform public.enqueue_pending_fiscal_documents();
    if pg_temp.doc('session', s) is not null then
        raise exception 'offline: an open session was invoiced';
    end if;
    perform pg_temp.close(s, '0');
    perform public.enqueue_pending_fiscal_documents();
    if pg_temp.doc('session', s) is distinct from 'invoice:Ana Cliente' then
        raise exception 'offline: the invoice was not issued: %', pg_temp.doc('session', s);
    end if;
    -- The replay of an answered request changes nothing.
    result := public.request_fiscal_invoice('session', s, pg_temp.customer('Other'), lot);
    if result ->> 'outcome' <> 'documented' or result -> 'document' ->> 'doc_type' <> 'invoice'
       or pg_temp.doc('session', s) <> 'invoice:Ana Cliente'
       or exists (select 1 from public.fiscal_invoice_requests where source_id = s) then
        raise exception 'offline: the replay was not absorbed: %', result;
    end if;
end $$;

-- ---------------------------------------------------------------------------
-- 3. A live POS document stays the only one, and an admin is told once.
-- ---------------------------------------------------------------------------
do $$
declare
    s integer := pg_temp.new_session('FRQ004', '1 minute');
    before integer;
    result jsonb;
begin
    perform pg_temp.actor('f002');
    perform public.issue_fiscal_document('session', s, null);
    before := pg_temp.notices();
    result := public.request_fiscal_invoice('session', s, pg_temp.customer());
    result := public.request_fiscal_invoice('session', s, pg_temp.customer());
    perform public.enqueue_pending_fiscal_documents();
    if result ->> 'outcome' <> 'documented' or pg_temp.doc('session', s) <> 'pos:-'
       or pg_temp.notices() <> before + 1 then
        raise exception 'pos: % % %', result, pg_temp.doc('session', s), pg_temp.notices() - before;
    end if;
end $$;

-- An old app that issues without data, or a person in the history, uses it.
do $$
declare
    s integer := pg_temp.new_session('FRQ005', '1 minute');
begin
    perform pg_temp.actor('f002');
    perform public.request_fiscal_invoice('session', s, pg_temp.customer());
    perform public.issue_fiscal_document('session', s, null);
    if pg_temp.doc('session', s) is distinct from 'invoice:Ana Cliente' then
        raise exception 'old app: the stored customer was ignored: %', pg_temp.doc('session', s);
    end if;
end $$;

-- ---------------------------------------------------------------------------
-- 4. What is refused, what is not kept, and who can read it.
-- ---------------------------------------------------------------------------
do $$
declare
    s integer := pg_temp.new_session('FRQ006', '1 minute');
    free integer := pg_temp.new_session('FRQ007', '1 minute', 0);
    lot integer := current_setting('app.fr_lot')::integer;
    call text := 'select public.request_fiscal_invoice(%L, %s, %s)';
begin
    perform pg_temp.actor('f002');
    perform pg_temp.fails_with('invalid customer', format(call, 'session', s,
        '''{"document_type": "CC", "document_number": "1", "name": "A"}'''),
        'InvalidFiscalCustomerError');
    perform pg_temp.fails_with('no customer', format(call, 'session', s, 'null'),
        'InvalidFiscalCustomerError');
    perform pg_temp.fails_with('unknown source', format(call, 'session', 999999999,
        'pg_temp.customer()'), 'FiscalSourceNotFoundError');
    perform pg_temp.fails_with('unknown kind', format(call, 'other', s,
        'pg_temp.customer()'), 'FiscalSourceNotFoundError');
    if (select amount_charged from public.parking_sessions where id = s) <> 9000 then
        raise exception 'refused: the payment changed';
    end if;
    if public.request_fiscal_invoice('session', free, pg_temp.customer()) ->> 'outcome'
       <> 'not_billable' then
        raise exception 'refused: a free stay was stored';
    end if;
    perform pg_temp.actor('f002', current_setting('app.fr_lot2')::integer);
    perform pg_temp.fails_with('other lot', format(call, 'session', s, 'pg_temp.customer()'),
        'FiscalSourceNotFoundError');
    perform pg_temp.actor('f002');
    perform pg_temp.fails_with('not a member', format(
        'select public.request_fiscal_invoice(''session'', %s, pg_temp.customer(), %s)',
        s, current_setting('app.fr_lot3')), 'LotRequiredError');
    update public.fiscal_settings set mode = 'off' where lot_id = lot;
    if public.request_fiscal_invoice('session', s, pg_temp.customer()) ->> 'outcome'
       <> 'not_enabled' then
        raise exception 'refused: stored with invoicing off';
    end if;
    update public.fiscal_settings set mode = 'on_request' where lot_id = lot;
    if exists (select 1 from public.fiscal_invoice_requests) then
        raise exception 'refused: personal data was kept';
    end if;

    -- Retention.
    perform public.request_fiscal_invoice('session', pg_temp.new_session('FRQ008', null),
                                          pg_temp.customer());
    update public.fiscal_invoice_requests set updated_at = now() - interval '29 days';
    perform public.enqueue_pending_fiscal_documents();
    if (select count(*) from public.fiscal_invoice_requests) <> 1 then
        raise exception 'retention: deleted too early';
    end if;
    update public.fiscal_invoice_requests set updated_at = now() - interval '31 days';
    perform public.enqueue_pending_fiscal_documents();
    if exists (select 1 from public.fiscal_invoice_requests) then
        raise exception 'retention: kept for more than 30 days';
    end if;
end $$;

-- ---------------------------------------------------------------------------
-- 5. An unexpected database error: the rest goes on, the notice has no detail.
-- ---------------------------------------------------------------------------
create function pg_temp.break_one() returns trigger language plpgsql as $$
begin
    if new.source_id = current_setting('app.fr_broken')::bigint then
        raise exception 'secret-detail Ana 900555111';
    end if;
    return new;
end $$;
create trigger fr_break before insert on public.fiscal_documents
    for each row execute function pg_temp.break_one();

do $$
declare
    broken integer := pg_temp.new_session('FRQ009', '20 minutes');
    healthy integer := pg_temp.new_session('FRQ010', '20 minutes');
    before integer := pg_temp.notices();
    notice public.notifications%rowtype;
begin
    perform set_config('app.fr_broken', broken::text, true);
    update public.fiscal_settings set mode = 'always'
     where lot_id = current_setting('app.fr_lot')::integer;
    perform public.enqueue_pending_fiscal_documents();
    perform public.enqueue_pending_fiscal_documents();
    if pg_temp.doc('session', healthy) is distinct from 'pos:-' then
        raise exception 'failure: it blocked the next source';
    end if;
    if pg_temp.notices() <> before + 1 then
        raise exception 'failure: expected one notice, got %', pg_temp.notices() - before;
    end if;
    select * into notice from public.notifications n
     where n.type = 'fiscal_document_failed' and n.data ->> 'source_id' = broken::text;
    if notice.data ->> 'error' <> 'DatabaseError P0001'
       or (notice.title || notice.body || notice.data::text) ~* 'secret|900555111|ana' then
        raise exception 'failure: wrong notice: %', to_jsonb(notice);
    end if;
end $$;
drop trigger fr_break on public.fiscal_documents;

-- ---------------------------------------------------------------------------
-- 6. Pass payments without a document.
-- ---------------------------------------------------------------------------
do $$
declare
    vehicle integer;
    charge bigint;
    listed jsonb;
begin
    update public.fiscal_settings set mode = 'on_request'
     where lot_id = current_setting('app.fr_lot')::integer;
    perform pg_temp.actor('f002');
    insert into public.vehicles (plate, category_id)
    values ('FRP001', current_setting('app.fr_category')::integer) returning id into vehicle;
    insert into public.monthly_passes (vehicle_id, start_date, end_date, amount, lot_id)
    values (vehicle, current_date, current_date + 30, 80000,
            current_setting('app.fr_lot')::integer);
    select p.id into charge from public.monthly_pass_payments p
      join public.monthly_passes mp on mp.id = p.monthly_pass_id
     where mp.vehicle_id = vehicle;
    if public.list_uninvoiced_pass_payments() <> '[]'::jsonb then
        raise exception 'list: an unpaid charge was listed';
    end if;
    update public.monthly_pass_payments
       set status = 'paid', payment_method = 'cash', paid_at = now() where id = charge;
    listed := public.list_uninvoiced_pass_payments();
    if jsonb_array_length(listed) <> 1 or (listed -> 0 ->> 'payment_id')::bigint <> charge
       or listed -> 0 ->> 'plate' <> 'FRP001' or (listed -> 0 ->> 'amount')::integer <> 80000
       or (listed -> 0 ->> 'invoice_requested')::boolean then
        raise exception 'list: wrong row: %', listed;
    end if;
    perform public.request_fiscal_invoice('pass_payment', charge, pg_temp.customer());
    listed := public.list_uninvoiced_pass_payments();
    if not (listed -> 0 ->> 'invoice_requested')::boolean or listed::text ~* 'ana' then
        raise exception 'list: wrong request mark: %', listed;
    end if;
    perform pg_temp.actor('f002', current_setting('app.fr_lot2')::integer);
    if public.list_uninvoiced_pass_payments() <> '[]'::jsonb then
        raise exception 'list: another lot was shown';
    end if;
    perform pg_temp.actor('f002');
    perform public.enqueue_pending_fiscal_documents();
    if pg_temp.doc('pass_payment', charge) is distinct from 'invoice:Ana Cliente'
       or public.list_uninvoiced_pass_payments() <> '[]'::jsonb then
        raise exception 'list: the pass payment was not invoiced';
    end if;

    -- Voided by a credit note: listed again, issued only if a person asks.
    update public.fiscal_documents set status = 'accepted', voided_at = now()
     where source_kind = 'pass_payment' and source_id = charge;
    if jsonb_array_length(public.list_uninvoiced_pass_payments()) <> 1 then
        raise exception 'list: a credited payment is not listed';
    end if;
    update public.fiscal_settings set mode = 'off'
     where lot_id = current_setting('app.fr_lot')::integer;
    if public.list_uninvoiced_pass_payments() <> '[]'::jsonb then
        raise exception 'list: shown with invoicing off';
    end if;
    update public.fiscal_settings set mode = 'always'
     where lot_id = current_setting('app.fr_lot')::integer;
    update public.monthly_pass_payments set paid_at = now() - interval '20 minutes'
     where id = charge;
    perform public.enqueue_pending_fiscal_documents();
    if pg_temp.doc('pass_payment', charge) is not null then
        raise exception 'list: the sweeper reissued a credited payment';
    end if;
    perform public.request_fiscal_invoice('pass_payment', charge, pg_temp.customer('Eva'));
    perform public.enqueue_pending_fiscal_documents();
    if pg_temp.doc('pass_payment', charge) is distinct from 'invoice:Eva' then
        raise exception 'list: the requested reissue failed: %',
            pg_temp.doc('pass_payment', charge);
    end if;
end $$;

-- ---------------------------------------------------------------------------
-- 7. Grants.
-- ---------------------------------------------------------------------------
do $$
declare
    fn text;
    role_name text;
begin
    foreach fn in array array[
        'public.request_fiscal_invoice(text, bigint, jsonb, integer)',
        'public.list_uninvoiced_pass_payments(integer)'
    ] loop
        if has_function_privilege('anon', fn, 'execute')
           or not has_function_privilege('authenticated', fn, 'execute') then
            raise exception 'grants: % is for signed-in users', fn;
        end if;
    end loop;
    foreach role_name in array array['anon', 'authenticated'] loop
        foreach fn in array array[
            'public.fiscal_source_billable(text, bigint)',
            'public.fiscal_issue_failed(integer, text, bigint, text, text, text)',
            'public.fiscal_create_document(integer, text, bigint, jsonb, integer)',
            'public.enqueue_pending_fiscal_documents()'
        ] loop
            if has_function_privilege(role_name, fn, 'execute') then
                raise exception 'grants: % may run %', role_name, fn;
            end if;
        end loop;
        if has_table_privilege(role_name, 'public.fiscal_invoice_requests',
                               'select, insert, update, delete') then
            raise exception 'grants: % reaches the customers', role_name;
        end if;
    end loop;
end $$;
rollback;
