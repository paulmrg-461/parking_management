-- Online payments: lost webhooks, events out of order and payments left over.
--
--   1. `list_reconcilable_payment_intents` also returns `expired`, `declined`
--      and `error` intents of the last 24 hours. `jobs.sh` expires intents right
--      before it calls the reconciler, so an intent older than its 30 minutes
--      was never asked for. The Wompi checkout lets the customer try again after
--      a failure with the same reference, so a declined intent can be paid too:
--      https://docs.wompi.co/docs/colombia/reintento-de-pago/
--      The list rotates (never asked first, then the least recently asked), so
--      abandoned intents cannot starve the others under the limit of 50.
--   2. `apply_payment_event`: an APPROVED that arrives after the VOIDED of the
--      same transaction does not settle; it is recorded as `voided_first`.
--   3. `apply_payment_event`: voiding one of several payments recomputes
--      `online_paid_at` from the approved intents that remain.
--   4. `settle_payment_intent`: a second payment that exceeds the fare raises
--      the existing `online_payment_review` notification.
--   5. The grace window starts when the customer paid (`payment_intents.paid_at`,
--      the gateway's own time) and not when the payment was credited: a webhook
--      recovered hours later no longer opens a fresh window at the old price.
--      `approved_at` stays the moment of crediting; the reports group by it.
--
-- Bodies: 0113 (list), 0150 (apply), 0116 (settle).

alter table public.payment_intents
    add column if not exists reconciled_at timestamptz;
comment on column public.payment_intents.reconciled_at is
    'Last time the reconcile job took this intent (rotation, not a result).';

alter table public.payment_intents
    add column if not exists paid_at timestamptz;
comment on column public.payment_intents.paid_at is
    'When the customer paid, by the gateway clock. approved_at is when it was credited.';

-- ix_payment_intents_pending stays: expire_payment_intents still scans it.
create index if not exists ix_payment_intents_reconcilable
    on public.payment_intents (created_at)
    where status in ('pending', 'expired', 'declined', 'error');

alter table public.payment_events drop constraint if exists payment_events_outcome_check;
alter table public.payment_events add constraint payment_events_outcome_check
    check (outcome in (
        'applied', 'ignored', 'unknown_reference', 'mismatch', 'late_closed',
        'duplicate_charge', 'unknown_transaction', 'voided_first'
    ));

-- ---------------------------------------------------------------------------
-- list_reconcilable_payment_intents: volatile now, it stamps what it hands out.
-- ---------------------------------------------------------------------------
create or replace function public.list_reconcilable_payment_intents(
    p_older_than_minutes integer default 10
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $$
declare
    items jsonb;
begin
    with picked as (
        select i.id
          from public.payment_intents i
         where i.status in ('pending', 'expired', 'declined', 'error')
           and i.created_at <= now() - make_interval(mins => greatest(coalesce(p_older_than_minutes, 10), 0))
           and i.created_at >= now() - interval '24 hours'
         order by i.reconciled_at nulls first, i.created_at desc, i.id desc
         limit 50
           for update skip locked
    ), taken as (
        update public.payment_intents i
           set reconciled_at = now()
          from picked p
         where i.id = p.id
        returning i.id, i.reference, i.gateway, i.amount
    )
    select coalesce(jsonb_agg(jsonb_build_object(
               'id', t.id,
               'reference', t.reference,
               'gateway', t.gateway,
               'amount', t.amount
           ) order by t.id), '[]'::jsonb)
      into items
      from taken t;
    return items;
end;
$$;

revoke all on function public.list_reconcilable_payment_intents(integer)
    from public, anon, authenticated;
grant execute on function public.list_reconcilable_payment_intents(integer)
    to service_role;

-- ---------------------------------------------------------------------------
-- session_online_paid_at: start of the grace window after a void.
--
-- The latest approved payment that still leaves the stay fully paid. Each
-- intent froze its price as "fare minus what was already paid", so the fare it
-- closed is its amount plus the payments approved before it was created. If one
-- of those was voided, the later payment alone does not cover the stay and must
-- not open a grace window. Null = no window: the desk collects the difference.
-- Windows run on `paid_at`; prices were frozen on what was credited by then,
-- which is `approved_at`.
-- ---------------------------------------------------------------------------
create or replace function public.session_online_paid_at(p_session_id integer)
returns timestamptz
language sql
stable
security definer
set search_path = public
as $$
    select max(coalesce(i.paid_at, i.approved_at))
      from public.payment_intents i
     where i.session_id = p_session_id
       and i.kind = 'session'
       and i.status = 'approved'
       and (
           select coalesce(sum(kept.amount), 0)
             from public.payment_intents kept
            where kept.session_id = i.session_id
              and kept.kind = 'session'
              and kept.status = 'approved'
              and coalesce(kept.paid_at, kept.approved_at)
                  <= coalesce(i.paid_at, i.approved_at)
       ) >= i.amount + (
           select coalesce(sum(earlier.amount), 0)
             from public.payment_intents earlier
            where earlier.session_id = i.session_id
              and earlier.kind = 'session'
              and earlier.id <> i.id
              and earlier.approved_at <= i.created_at
              -- `updated_at` of a voided intent is the moment of its void.
              and (earlier.status = 'approved'
                   or (earlier.status = 'voided' and earlier.updated_at > i.created_at))
       );
$$;

revoke all on function public.session_online_paid_at(integer)
    from public, anon, authenticated;
grant execute on function public.session_online_paid_at(integer) to service_role;

-- ---------------------------------------------------------------------------
-- payment_event_time: the gateway's payment time, or now() when it is missing,
-- unreadable, in the future or older than the intent it pays.
-- ---------------------------------------------------------------------------
create or replace function public.payment_event_time(
    p_occurred_at text,
    p_created_at timestamptz
)
returns timestamptz
language plpgsql
stable
set search_path = public
as $$
declare
    result timestamptz;
begin
    begin
        result := nullif(btrim(coalesce(p_occurred_at, '')), '')::timestamptz;
    exception when others then
        result := null;
    end;
    if result is null or result > now() or result < p_created_at then
        return now();
    end if;
    return result;
end;
$$;

revoke all on function public.payment_event_time(text, timestamptz)
    from public, anon, authenticated;
grant execute on function public.payment_event_time(text, timestamptz) to service_role;

-- ---------------------------------------------------------------------------
-- settle_payment_intent
-- ---------------------------------------------------------------------------
create or replace function public.settle_payment_intent(p_intent_id bigint)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    intent public.payment_intents%rowtype;
    session public.parking_sessions%rowtype;
    plate_value text;
    settled jsonb;
    settlement jsonb;
    excess integer := 0;
begin
    select * into intent from public.payment_intents i where i.id = p_intent_id;
    if not found then
        raise exception 'PaymentIntentNotFoundError';
    end if;

    if intent.kind = 'pass' then
        settled := public.settle_pass_renewal(intent.id);
        return jsonb_build_object(
            'kind', settled ->> 'outcome',
            'applied', coalesce((settled ->> 'applied')::boolean, false),
            'session_id', null,
            'renewal_pass_id', (settled ->> 'renewal_pass_id')::bigint
        );
    end if;

    if intent.kind <> 'session' or intent.session_id is null then
        return jsonb_build_object('kind', 'ignored', 'applied', false, 'session_id', null);
    end if;

    select * into session from public.parking_sessions s where s.id = intent.session_id;
    select v.plate into plate_value
      from public.vehicles v where v.id = session.vehicle_id;

    if session.status <> 'open' then
        -- The customer paid after the desk closed the session: the money is
        -- real, so record it and let a human decide the refund.
        perform public.notify_payment(
            intent.id,
            'LATE_CLOSED',
            'online_payment_review',
            'Pago en línea por revisar',
            'Pago de {amount} para ' || coalesce(plate_value, 'un vehículo') ||
                ' llegó después de la salida.',
            true
        );
        return jsonb_build_object(
            'kind', 'late_closed',
            'applied', false,
            'session_id', session.id
        );
    end if;

    -- A second payment that takes the stay past its fare: the money is real and
    -- stays credited, but a human must refund the excess.
    if session.online_paid_amount > 0 then
        settlement := public.session_settlement(session.id, now());
        excess := session.online_paid_amount + intent.amount
                  - (settlement ->> 'gross')::integer;
        if excess > 0 then
            perform public.notify_payment(
                intent.id,
                'OVERPAID',
                'online_payment_review',
                'Pago en línea por revisar',
                'El segundo pago de {amount} de ' || coalesce(plate_value, 'un vehículo') ||
                    ' supera lo adeudado por ' ||
                    public.format_money(least(excess, intent.amount), intent.currency) ||
                    '. Revise y reembolse.',
                true
            );
        end if;
    end if;

    update public.parking_sessions
       set online_paid_amount = online_paid_amount + intent.amount,
           -- An older payment recovered late never shortens a newer window.
           online_paid_at = greatest(online_paid_at, coalesce(intent.paid_at, now()))
     where id = session.id;

    perform public.notify_payment(
        intent.id,
        'APPROVED',
        'online_payment',
        'Pago en línea',
        coalesce(plate_value, 'Un vehículo') || ' pagó {amount} en línea.',
        false
    );

    return jsonb_build_object(
        'kind', 'applied',
        'applied', true,
        'session_id', session.id
    );
end;
$$;

revoke all on function public.settle_payment_intent(bigint)
    from public, anon, authenticated;
grant execute on function public.settle_payment_intent(bigint) to service_role;

-- ---------------------------------------------------------------------------
-- apply_payment_event
-- ---------------------------------------------------------------------------
create or replace function public.apply_payment_event(
    p_gateway text,
    p_event jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    event_tx text := nullif(btrim(coalesce(p_event ->> 'transaction_id', '')), '');
    event_reference text := nullif(btrim(coalesce(p_event ->> 'reference', '')), '');
    event_status text := upper(coalesce(p_event ->> 'status', ''));
    event_amount integer := nullif(p_event ->> 'amount', '')::integer;
    event_currency text := upper(coalesce(p_event ->> 'currency', ''));
    event_method text := nullif(btrim(coalesce(p_event ->> 'method', '')), '');
    raw jsonb := coalesce(p_event -> 'raw', '{}'::jsonb);
    event_id bigint;
    intent public.payment_intents%rowtype;
    session public.parking_sessions%rowtype;
    settle jsonb;
    event_outcome text := 'ignored';
    applied boolean := false;
    plate_value text;
    duplicate_id bigint;
begin
    if event_tx is null or event_status = '' then
        raise exception 'InvalidPaymentEventError';
    end if;

    -- (1) Idempotency: the unique event key, not a pre-check.
    insert into public.payment_events (
        gateway, gateway_transaction_id, gateway_status, reference, amount, outcome, payload
    )
    values (p_gateway, event_tx, event_status, event_reference, event_amount, 'ignored', raw)
    on conflict (gateway, gateway_transaction_id, gateway_status) do nothing
    returning id into event_id;
    if event_id is null then
        return jsonb_build_object(
            'applied', false, 'duplicate', true, 'outcome', 'ignored',
            'intent_id', null, 'status', null, 'session_id', null
        );
    end if;

    if event_status not in ('APPROVED', 'DECLINED', 'VOIDED', 'ERROR') then
        return jsonb_build_object(
            'applied', false, 'duplicate', false, 'outcome', 'ignored',
            'intent_id', null, 'status', null, 'session_id', null
        );
    end if;

    -- (2) The intent, locked before the session (check_out locks only the
    -- session, so the order never inverts).
    select * into intent
      from public.payment_intents i
     where i.reference = event_reference
     for update;
    if not found then
        update public.payment_events set outcome = 'unknown_reference' where id = event_id;
        return jsonb_build_object(
            'applied', false, 'duplicate', false, 'outcome', 'unknown_reference',
            'intent_id', null, 'status', null, 'session_id', null
        );
    end if;
    update public.payment_events set intent_id = intent.id where id = event_id;

    -- (3) The gateway must confirm exactly the frozen amount and currency.
    if event_amount is distinct from intent.amount
       or event_currency is distinct from upper(intent.currency) then
        update public.payment_events set outcome = 'mismatch' where id = event_id;
        perform public.notify_payment(
            intent.id,
            event_status,
            'online_payment_review',
            'Pago en línea por revisar',
            'El pago de ' || coalesce(public.payment_intent_plate(intent.id), 'un vehículo') ||
                ' no coincide con el valor del recibo.',
            true
        );
        return jsonb_build_object(
            'applied', false, 'duplicate', false, 'outcome', 'mismatch',
            'intent_id', intent.id, 'status', intent.status, 'session_id', intent.session_id
        );
    end if;

    -- (3b) The gateway already voided this very transaction and the events
    -- arrived out of order: the money is not there, so the approval neither
    -- settles nor counts as a duplicate charge. The intent keeps
    -- gateway_transaction_id null: a later genuine transaction still settles.
    -- Both events serialize on the intent lock, so this read cannot miss a void
    -- that got the lock first.
    if event_status = 'APPROVED' and exists (
        select 1 from public.payment_events e
         where e.gateway = p_gateway
           and e.gateway_transaction_id = event_tx
           and e.gateway_status = 'VOIDED'
    ) then
        update public.payment_intents
           set status = 'voided', updated_at = now()
         where id = intent.id
           and status <> 'approved'
           and gateway_transaction_id is null;
        update public.payment_events set outcome = 'voided_first' where id = event_id;
        perform public.notify_payment(
            intent.id,
            'VOIDED_FIRST:' || event_tx,
            'online_payment_review',
            'Pago en línea por revisar',
            'El pago de {amount} de ' ||
                coalesce(public.payment_intent_plate(intent.id), 'un vehículo') ||
                ' fue anulado por la pasarela y no se acreditó (transacción ' ||
                event_tx || ').',
            true
        );
        return jsonb_build_object(
            'applied', false, 'duplicate', false, 'outcome', 'voided_first',
            'intent_id', intent.id,
            'status', (select i.status from public.payment_intents i where i.id = intent.id),
            'session_id', intent.session_id
        );
    end if;

    -- (4) A second transaction on a settled intent: record, never settle.
    if event_status = 'APPROVED'
       and intent.gateway_transaction_id is not null
       and intent.gateway_transaction_id <> event_tx then
        duplicate_id := public.record_duplicate_charge(
            intent,
            jsonb_build_object(
                'transaction_id', event_tx, 'event_id', event_id,
                'gateway', p_gateway, 'amount', event_amount,
                'currency', event_currency
            )
        );
        update public.payment_events set outcome = 'duplicate_charge' where id = event_id;
        return jsonb_build_object(
            'applied', false, 'duplicate', false, 'outcome', 'duplicate_charge',
            'intent_id', intent.id, 'status', intent.status,
            'session_id', intent.session_id, 'duplicate_charge_id', duplicate_id
        );
    end if;

    -- (5) A void acts only on the transaction that approved the intent.
    if event_status = 'VOIDED'
       and (intent.gateway_transaction_id is distinct from event_tx
            or intent.status <> 'approved') then
        update public.payment_duplicate_charges
           set status = 'voided', resolved_at = now()
         where gateway = p_gateway
           and duplicate_transaction_id = event_tx
           and status = 'open';
        update public.payment_events set outcome = 'unknown_transaction' where id = event_id;
        return jsonb_build_object(
            'applied', false, 'duplicate', false, 'outcome', 'unknown_transaction',
            'intent_id', intent.id, 'status', intent.status, 'session_id', intent.session_id
        );
    end if;

    -- (6) Lock the session for session intents before any side effect.
    if intent.kind = 'session' and intent.session_id is not null then
        select * into session
          from public.parking_sessions s
         where s.id = intent.session_id
         for update;
    end if;

    if event_status = 'APPROVED' then
        if intent.status = 'approved' then
            update public.payment_events set outcome = 'ignored' where id = event_id;
            return jsonb_build_object(
                'applied', false, 'duplicate', false, 'outcome', 'ignored',
                'intent_id', intent.id, 'status', intent.status, 'session_id', intent.session_id
            );
        end if;
        -- Claim: only the transaction that finds the slot empty settles.
        update public.payment_intents
           set status = 'approved',
               gateway_transaction_id = event_tx,
               gateway_method = event_method,
               approved_at = now(),
               paid_at = public.payment_event_time(p_event ->> 'occurred_at', intent.created_at),
               updated_at = now()
         where id = intent.id
           and gateway_transaction_id is null
         returning * into intent;
        if not found then
            -- Unreachable under the row lock; roll back so the gateway retries
            -- and the retry takes the duplicate-charge branch.
            raise exception 'PaymentIntentClaimedError';
        end if;
        settle := public.settle_payment_intent(intent.id);
        event_outcome := coalesce(settle ->> 'kind', 'applied');
        applied := coalesce((settle ->> 'applied')::boolean, false);
    elsif event_status = 'VOIDED' then
        update public.payment_intents
           set status = 'voided', updated_at = now()
         where id = intent.id
         returning * into intent;
        if session.id is not null and session.status = 'open' then
            update public.parking_sessions
               set online_paid_amount = greatest(online_paid_amount - intent.amount, 0),
                   online_paid_at = public.session_online_paid_at(session.id)
             where id = session.id;
        end if;
        plate_value := public.payment_intent_plate(intent.id);
        perform public.notify_payment(
            intent.id,
            event_status,
            'online_payment_review',
            'Pago en línea por revisar',
            'Se anuló el pago de {amount} de ' || coalesce(plate_value, 'un vehículo') || '.',
            true
        );
        event_outcome := 'applied';
        applied := true;
    else
        -- DECLINED / ERROR never downgrade an approved payment.
        if intent.status in ('pending', 'expired') then
            update public.payment_intents
               set status = case when event_status = 'DECLINED' then 'declined' else 'error' end,
                   updated_at = now()
             where id = intent.id
             returning * into intent;
            event_outcome := 'applied';
            applied := true;
        end if;
    end if;

    update public.payment_events set outcome = event_outcome where id = event_id;

    return jsonb_build_object(
        'applied', applied,
        'duplicate', false,
        'outcome', event_outcome,
        'intent_id', intent.id,
        'status', intent.status,
        'session_id', intent.session_id
    );
end;
$$;

revoke all on function public.apply_payment_event(text, jsonb)
    from public, anon, authenticated;
grant execute on function public.apply_payment_event(text, jsonb) to service_role;
