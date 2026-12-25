-- The customer of an invoice must not depend on the operator's screen.
--
--   1. `fiscal_invoice_requests` keeps the customer typed for a payment whose
--      invoice could not be issued yet, one row per source. The app sends it
--      with `request_fiscal_invoice`, also from its offline queue, before or
--      after the check-out reaches the server.
--   2. `fiscal_create_document` uses that customer when the call brings none,
--      and deletes the row once the source has a document.
--   3. `enqueue_pending_fiscal_documents` issues the requested invoices first,
--      in `on_request` and `always` mode, and never a POS document for a source
--      with a request. Unused rows are deleted after 30 days.
--   4. The sweeper no longer hides its errors: `fiscal_issue_failed` tells the
--      lot admins, without the customer or the raw database message.
--
-- Bodies: 0125 (fiscal_create_document), 0182 (sweeper).

create table if not exists public.fiscal_invoice_requests (
    source_kind text    not null check (source_kind in ('session', 'pass_payment')),
    source_id   bigint  not null,
    lot_id      integer not null references public.parking_lots(id) on delete cascade,
    customer    jsonb   not null,
    created_by  integer references public.users(id) on delete set null,
    created_at  timestamptz not null default now(),
    updated_at  timestamptz not null default now(),
    primary key (source_kind, source_id)
);
create index if not exists ix_fiscal_invoice_requests_lot
    on public.fiscal_invoice_requests(lot_id);
comment on table public.fiscal_invoice_requests is
    'Customer waiting for an invoice. Personal data: definer RPCs only, 30 days.';

-- No policy and no grant: not even an admin reads it through the API.
alter table public.fiscal_invoice_requests enable row level security;
revoke all on public.fiscal_invoice_requests from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- The rule of `issue_fiscal_document` (0125) for a source that is already paid.
-- ---------------------------------------------------------------------------
create or replace function public.fiscal_source_billable(
    p_source_kind text,
    p_source_id bigint
)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select case p_source_kind
        when 'session' then exists (
            select 1 from public.parking_sessions s
              join public.fiscal_settings fs on fs.lot_id = s.lot_id
             where s.id = p_source_id
               and s.status = 'closed'
               and coalesce(s.amount_charged, 0) > 0
               and coalesce(s.payment_method, '') <> 'exempt'
               and s.closed_recorded_at >= fs.started_at)
        when 'pass_payment' then exists (
            select 1 from public.monthly_pass_payments p
              join public.fiscal_settings fs on fs.lot_id = p.lot_id
             where p.id = p_source_id
               and p.status = 'paid'
               and coalesce(p.amount, 0) > 0
               and p.paid_at >= fs.started_at)
        else false
    end;
$$;

revoke all on function public.fiscal_source_billable(text, bigint)
    from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- One notice per source and day. A numbering problem stops every sale of the
-- lot for the same reason, so it is one notice per lot, document type and day.
-- It never raises: a failed notice must not stop the sweeper either.
-- ---------------------------------------------------------------------------
create or replace function public.fiscal_issue_failed(
    p_lot_id integer,
    p_source_kind text,
    p_source_id bigint,
    p_doc_type text,
    p_state text,
    p_message text
)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
    -- Only our own error names are repeated: a database message may carry data.
    code text := case when p_message ~ '^[A-Za-z]{1,60}Error$' then p_message
                      else 'DatabaseError ' || p_state end;
    is_numbering boolean := p_message like 'FiscalResolution%';
    reason text;
    today date;
begin
    select (now() at time zone coalesce(max(ps.business_timezone), 'America/Bogota'))::date
      into today
      from public.parking_settings ps where ps.lot_id = p_lot_id;
    reason := case p_message
        when 'FiscalResolutionMissingError' then 'no hay resolución de numeración activa'
        when 'FiscalResolutionExpiredError' then 'la resolución de numeración venció'
        when 'FiscalResolutionExhaustedError' then 'la resolución de numeración se agotó'
        else 'error interno (' || code || ')'
    end;
    perform public.fiscal_notify_admins(
        p_lot_id,
        'fiscal_document_failed',
        'Documento electrónico sin emitir',
        case when is_numbering
             then 'Hay cobros sin ' || case p_doc_type
                      when 'invoice' then 'factura' else 'documento POS' end
             else 'El cobro ' || case p_source_kind
                      when 'session' then 'de la sesión ' else 'de mensualidad ' end
                      || p_source_id || ' no tiene documento'
        end || ': ' || reason || '. El sistema lo intentará de nuevo.',
        jsonb_build_object('source_kind', p_source_kind, 'source_id', p_source_id,
                           'doc_type', p_doc_type, 'error', code),
        'fiscal_issue:' || case when is_numbering
             then 'lot:' || p_lot_id || ':' || p_doc_type || ':' || code
             else p_source_kind || ':' || p_source_id end || ':' || today
    );
exception when others then
    raise warning 'fiscal_issue_failed: %', sqlstate;
end;
$$;

revoke all on function public.fiscal_issue_failed(integer, text, bigint, text, text, text)
    from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Keeps the customer of a payment. Safe to repeat: the last data wins until
-- there is a document. The source may still be open, because the offline queue
-- can deliver this before its check-out. Outcomes:
--   stored        the sweeper will issue the invoice;
--   documented    there is a live document already, returned in `document`;
--   not_billable  the sale takes no document, nothing is kept;
--   not_enabled   the lot does not invoice, nothing is kept.
-- ---------------------------------------------------------------------------
create or replace function public.request_fiscal_invoice(
    p_source_kind text,
    p_source_id bigint,
    p_customer jsonb,
    p_lot_id integer default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    uid integer := public.require_app_user();
    lot integer := public.resolve_lot(p_lot_id);
    customer jsonb := public.fiscal_customer(p_customer);
    source_lot integer;
    is_settled boolean;
    document public.fiscal_documents%rowtype;
begin
    if p_source_kind = 'session' then
        select s.lot_id, s.status <> 'open' into source_lot, is_settled
          from public.parking_sessions s where s.id = p_source_id;
    elsif p_source_kind = 'pass_payment' then
        select p.lot_id, p.status <> 'pending' into source_lot, is_settled
          from public.monthly_pass_payments p where p.id = p_source_id;
    end if;
    if source_lot is null or lot is null or source_lot <> lot then
        raise exception 'FiscalSourceNotFoundError';
    end if;
    if not (customer ->> 'present')::boolean then
        raise exception 'InvalidFiscalCustomerError';
    end if;

    -- Same lock as `fiscal_create_document`: a document cannot appear between
    -- this check and the insert.
    perform pg_advisory_xact_lock(hashtext('fiscal_source'), p_source_id::integer);
    select * into document
      from public.fiscal_documents d
     where d.source_kind = p_source_kind
       and d.source_id = p_source_id
       and d.doc_type in ('pos', 'invoice')
       and d.voided_at is null;
    if found then
        if document.doc_type = 'pos' then
            -- The operator may be gone by now, so an admin has to know.
            perform public.fiscal_notify_admins(
                lot,
                'fiscal_document_failed',
                'Un cliente pidió factura',
                'El documento ' || document.full_number || ' ya había salido sin los datos'
                    || ' del cliente. Para facturarle hace falta una nota crédito.',
                jsonb_build_object('document_id', document.id,
                                   'source_kind', p_source_kind, 'source_id', p_source_id),
                'fiscal_request:' || document.id);
        end if;
        return jsonb_build_object('outcome', 'documented',
            'document', public.fiscal_document_summary(document.id));
    end if;
    if not exists (select 1 from public.fiscal_settings fs
                    where fs.lot_id = lot and fs.mode <> 'off') then
        return jsonb_build_object('outcome', 'not_enabled');
    end if;
    if is_settled and not public.fiscal_source_billable(p_source_kind, p_source_id) then
        return jsonb_build_object('outcome', 'not_billable');
    end if;

    insert into public.fiscal_invoice_requests
        (source_kind, source_id, lot_id, customer, created_by)
    values (p_source_kind, p_source_id, lot, customer - 'present', uid)
    on conflict (source_kind, source_id) do update
       set customer = excluded.customer,
           created_by = excluded.created_by,
           updated_at = now();
    return jsonb_build_object('outcome', 'stored');
end;
$$;

revoke all on function public.request_fiscal_invoice(text, bigint, jsonb, integer)
    from public, anon;
grant execute on function public.request_fiscal_invoice(text, bigint, jsonb, integer)
    to authenticated;

create or replace function public.fiscal_create_document(
    p_lot_id integer,
    p_source_kind text,
    p_source_id bigint,
    p_customer jsonb,
    p_actor integer
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    settings public.fiscal_settings%rowtype;
    existing public.fiscal_documents%rowtype;
    customer jsonb;
    doc_type text;
    total integer;
    discount integer;
    resolution jsonb;
    amounts jsonb;
    new_id bigint;
    summary jsonb;
begin
    select * into settings from public.fiscal_settings fs where fs.lot_id = p_lot_id;
    if not found then
        return null;
    end if;

    perform pg_advisory_xact_lock(hashtext('fiscal_source'), p_source_id::integer);

    select * into existing
      from public.fiscal_documents d
     where d.source_kind = p_source_kind
       and d.source_id = p_source_id
       and d.doc_type in ('pos', 'invoice')
       and d.voided_at is null
     order by d.id desc
     limit 1;
    if found then
        -- Nothing left to wait for: the customer data is not kept twice.
        delete from public.fiscal_invoice_requests r
         where r.source_kind = p_source_kind and r.source_id = p_source_id;
        return public.fiscal_document_summary(existing.id)
            || jsonb_build_object('created', false);
    end if;

    if p_source_kind = 'session' then
        select s.amount_charged, s.discount_amount
          into total, discount
          from public.parking_sessions s
         where s.id = p_source_id and s.lot_id = p_lot_id;
    elsif p_source_kind = 'pass_payment' then
        select p.amount, 0 into total, discount
          from public.monthly_pass_payments p
         where p.id = p_source_id and p.lot_id = p_lot_id;
    else
        return null;
    end if;

    customer := public.fiscal_customer(p_customer);
    if not (customer ->> 'present')::boolean then
        select public.fiscal_customer(r.customer) into customer
          from public.fiscal_invoice_requests r
         where r.source_kind = p_source_kind and r.source_id = p_source_id;
        customer := coalesce(customer, jsonb_build_object('present', false));
    end if;
    doc_type := case when (customer ->> 'present')::boolean then 'invoice' else 'pos' end;

    resolution := public.next_fiscal_number(p_lot_id, doc_type);
    amounts := public.fiscal_amounts(total, discount, settings.tax_rate_bps);

    insert into public.fiscal_documents (
        lot_id, doc_type, resolution_id, prefix, number, full_number,
        source_kind, source_id, currency,
        gross_amount, discount_amount, tax_rate_bps, tax_base, tax_amount, total,
        customer_doc_type, customer_doc_number, customer_name, customer_email,
        created_by
    )
    values (
        p_lot_id, doc_type, (resolution ->> 'resolution_id')::bigint,
        resolution ->> 'prefix', (resolution ->> 'number')::bigint,
        (resolution ->> 'prefix') || (resolution ->> 'number'),
        p_source_kind, p_source_id, 'COP',
        (amounts ->> 'gross')::integer,
        (amounts ->> 'discount')::integer,
        settings.tax_rate_bps,
        (amounts ->> 'tax_base')::integer,
        (amounts ->> 'tax_amount')::integer,
        (amounts ->> 'total')::integer,
        case when (customer ->> 'present')::boolean
             then customer ->> 'document_type' end,
        case when (customer ->> 'present')::boolean
             then customer ->> 'document_number' end,
        case when (customer ->> 'present')::boolean
             then customer ->> 'name' end,
        case when (customer ->> 'present')::boolean
             then customer ->> 'email' end,
        p_actor
    )
    returning id into new_id;
    delete from public.fiscal_invoice_requests r
     where r.source_kind = p_source_kind and r.source_id = p_source_id;

    summary := public.fiscal_document_summary(new_id);
    return summary || jsonb_build_object('created', true);
end;
$$;

revoke all on function public.fiscal_create_document(integer, text, bigint, jsonb, integer)
    from public, anon, authenticated;

create or replace function public.enqueue_pending_fiscal_documents()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
    settings public.fiscal_settings%rowtype;
    created integer := 0;
    row_id bigint;
    resolution public.fiscal_resolutions%rowtype;
    tz text;
    today date;
    remaining bigint;
    request public.fiscal_invoice_requests%rowtype;
begin
    -- Customer data nobody could use does not stay: a request lives 30 days.
    delete from public.fiscal_invoice_requests r
     where r.updated_at < now() - interval '30 days';

    -- What a person asked for, in any mode and without the 10-minute wait. It
    -- may reissue after a credit note, like `issue_fiscal_document`.
    for request in
        select r.* from public.fiscal_invoice_requests r
          join public.fiscal_settings fs on fs.lot_id = r.lot_id and fs.mode <> 'off'
         where public.fiscal_source_billable(r.source_kind, r.source_id)
         order by r.created_at, r.source_kind, r.source_id
    loop
        begin
            perform public.fiscal_create_document(
                request.lot_id, request.source_kind, request.source_id,
                null, request.created_by);
            created := created + 1;
        exception when others then
            perform public.fiscal_issue_failed(
                request.lot_id, request.source_kind, request.source_id,
                'invoice', sqlstate, sqlerrm);
        end;
    end loop;

    for settings in
        select * from public.fiscal_settings fs
         where fs.mode = 'always' and fs.started_at is not null
    loop
        if not exists (
            select 1 from public.fiscal_resolutions r
             where r.lot_id = settings.lot_id
               and r.doc_type = 'pos'
               and r.active
        ) then
            continue;
        end if;

        for row_id in
            select s.id from public.parking_sessions s
             where s.lot_id = settings.lot_id
               and s.status = 'closed'
               and coalesce(s.amount_charged, 0) > 0
               and coalesce(s.payment_method, '') <> 'exempt'
               and s.closed_recorded_at is not null
               and s.closed_recorded_at >= settings.started_at
               and s.closed_recorded_at <= now() - interval '10 minutes'
               and not exists (
                   select 1 from public.fiscal_documents d
                    where d.source_kind = 'session' and d.source_id = s.id
                      and d.doc_type in ('pos', 'invoice'))
               and not exists (
                   select 1 from public.fiscal_invoice_requests r
                    where r.source_kind = 'session' and r.source_id = s.id)
             order by s.id
        loop
            begin
                perform public.fiscal_create_document(
                    settings.lot_id, 'session', row_id, null, null);
                created := created + 1;
            exception when others then
                perform public.fiscal_issue_failed(
                    settings.lot_id, 'session', row_id, 'pos', sqlstate, sqlerrm);
            end;
        end loop;

        for row_id in
            select p.id from public.monthly_pass_payments p
             where p.lot_id = settings.lot_id
               and p.status = 'paid'
               and coalesce(p.amount, 0) > 0
               and p.paid_at is not null
               and p.paid_at >= settings.started_at
               and p.paid_at <= now() - interval '10 minutes'
               and not exists (
                   select 1 from public.fiscal_documents d
                    where d.source_kind = 'pass_payment' and d.source_id = p.id
                      and d.doc_type in ('pos', 'invoice'))
               and not exists (
                   select 1 from public.fiscal_invoice_requests r
                    where r.source_kind = 'pass_payment' and r.source_id = p.id)
             order by p.id
        loop
            begin
                perform public.fiscal_create_document(
                    settings.lot_id, 'pass_payment', row_id, null, null);
                created := created + 1;
            exception when others then
                perform public.fiscal_issue_failed(
                    settings.lot_id, 'pass_payment', row_id, 'pos', sqlstate, sqlerrm);
            end;
        end loop;
    end loop;

    -- Warn before the authorization runs out (once per resolution, day and admin).
    for settings in
        select * from public.fiscal_settings fs where fs.mode <> 'off'
    loop
        select coalesce(business_timezone, 'America/Bogota') into tz
          from public.parking_settings where lot_id = settings.lot_id;
        tz := coalesce(tz, 'America/Bogota');
        today := (now() at time zone tz)::date;
        for resolution in
            select * from public.fiscal_resolutions r
             where r.lot_id = settings.lot_id and r.active
        loop
            remaining := resolution.range_to - resolution.next_number + 1;
            if remaining < 50 or resolution.valid_to - today <= 30 then
                perform public.fiscal_notify_admins(
                    settings.lot_id,
                    'fiscal_resolution_low',
                    'Resolución de numeración por agotarse',
                    'La resolución ' || resolution.resolution_number
                        || ' de ' || resolution.doc_type
                        || ' tiene ' || greatest(remaining, 0) || ' números.',
                    jsonb_build_object(
                        'resolution_id', resolution.id,
                        'doc_type', resolution.doc_type,
                        'remaining', greatest(remaining, 0),
                        'valid_to', resolution.valid_to
                    ),
                    'fiscal_res:' || resolution.id || ':' || today
                );
            end if;
        end loop;
    end loop;

    return created;
end;
$$;

revoke all on function public.enqueue_pending_fiscal_documents()
    from public, anon, authenticated;
grant execute on function public.enqueue_pending_fiscal_documents() to service_role;
