-- Online payments (Wompi): money guards on the webhook application.
--
-- The edge layer no longer requires `transaction.reference` to be part of
-- the signed payload, so the database is the last line of defence:
--   1. A VOIDED event acts only on the transaction that approved the intent;
--      any other transaction id is recorded as `unknown_transaction` and the
--      intent and the session are left untouched (a void of transaction B
--      must never refund the paid amount of transaction A).
--   2. A second APPROVED transaction on an intent that already has one is
--      a duplicate charge: the intent is not touched, the money is recorded
--      in `payment_duplicate_charges` (lot admins read it, nobody else) and
--      the lot admins are notified so a human refunds it.
--   3. The first approval claims the intent with
--      `UPDATE ... WHERE gateway_transaction_id IS NULL` on top of the row
--      lock, so two concurrent webhooks for different transactions can never
--      both settle the intent.
--   4. The amount/currency check stays in front of every state change
--      (unchanged from 0113): an event whose amount differs from the frozen
--      intent amount is a `mismatch` and changes nothing.
-- Pass renewals share this RPC (settle_payment_intent dispatches on
-- payment_intents.kind), so the same guards cover them.

alter table public.payment_events drop constraint if exists payment_events_outcome_check;
alter table public.payment_events add constraint payment_events_outcome_check
    check (outcome in (
        'applied', 'ignored', 'unknown_reference', 'mismatch', 'late_closed',
        'duplicate_charge', 'unknown_transaction'
    ));

create table if not exists public.payment_duplicate_charges (
    id                       bigserial   primary key,
    lot_id                   integer     not null references public.parking_lots(id),
    intent_id                bigint      not null references public.payment_intents(id),
    event_id                 bigint      references public.payment_events(id) on delete set null,
    gateway                  text        not null,
    original_transaction_id  text        not null,
    duplicate_transaction_id text        not null,
    amount                   integer     not null check (amount > 0),
    currency                 text        not null,
    status                   text        not null default 'open'
        check (status in ('open', 'voided', 'refunded', 'dismissed')),
    resolved_at              timestamptz,
    created_at               timestamptz not null default now(),
    unique (gateway, duplicate_transaction_id),
    check (original_transaction_id <> duplicate_transaction_id)
);
create index if not exists ix_payment_duplicate_charges_lot
    on public.payment_duplicate_charges(lot_id, created_at desc);
create index if not exists ix_payment_duplicate_charges_intent
    on public.payment_duplicate_charges(intent_id);

alter table public.payment_duplicate_charges enable row level security;
revoke all on public.payment_duplicate_charges from public, anon, authenticated;
grant select on public.payment_duplicate_charges to authenticated;
drop policy if exists payment_duplicate_charges_admin_read on public.payment_duplicate_charges;
create policy payment_duplicate_charges_admin_read on public.payment_duplicate_charges
    for select to authenticated
    using (lot_id = public.current_lot_id() and public.is_lot_admin(lot_id));
revoke all on sequence public.payment_duplicate_charges_id_seq from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Plate of an intent's vehicle (session or pass renewal) for admin texts.
-- ---------------------------------------------------------------------------
create or replace function public.payment_intent_plate(p_intent_id bigint)
returns text
language sql
stable
security definer
set search_path = public
as $$
    select coalesce(
        (select v.plate
           from public.payment_intents i
           join public.parking_sessions s on s.id = i.session_id
           join public.vehicles v on v.id = s.vehicle_id
          where i.id = p_intent_id),
        (select v.plate
           from public.payment_intents i
           join public.pass_renewal_offers o on o.id = i.pass_renewal_offer_id
           join public.monthly_passes mp on mp.id = o.monthly_pass_id
           join public.vehicles v on v.id = mp.vehicle_id
          where i.id = p_intent_id)
    );
$$;

revoke all on function public.payment_intent_plate(bigint) from public, anon, authenticated;
grant execute on function public.payment_intent_plate(bigint) to service_role;

-- ---------------------------------------------------------------------------
-- Duplicate charge: record + admin notification; the intent is not touched.
-- ---------------------------------------------------------------------------
create or replace function public.record_duplicate_charge(
    p_intent public.payment_intents,
    p_event jsonb
)
returns bigint
language plpgsql
security definer
set search_path = public
as $$
declare
    duplicate_id bigint;
    event_tx text := p_event ->> 'transaction_id';
begin
    insert into public.payment_duplicate_charges (
        lot_id, intent_id, event_id, gateway,
        original_transaction_id, duplicate_transaction_id, amount, currency
    )
    values (
        p_intent.lot_id, p_intent.id, (p_event ->> 'event_id')::bigint,
        p_event ->> 'gateway', p_intent.gateway_transaction_id, event_tx,
        (p_event ->> 'amount')::integer, upper(p_event ->> 'currency')
    )
    on conflict (gateway, duplicate_transaction_id) do nothing
    returning id into duplicate_id;

    perform public.notify_payment(
        p_intent.id,
        'DUPLICATE:' || event_tx,
        'online_payment_review',
        'Cobro duplicado en línea',
        'Se recibió un segundo pago de {amount} para ' ||
            coalesce(public.payment_intent_plate(p_intent.id), 'un vehículo') ||
            ' (transacción ' || event_tx || '). Revise y reembolse.',
        true
    );
    return duplicate_id;
end;
$$;

revoke all on function public.record_duplicate_charge(public.payment_intents, jsonb)
    from public, anon, authenticated;
grant execute on function public.record_duplicate_charge(public.payment_intents, jsonb)
    to service_role;

-- ---------------------------------------------------------------------------
-- apply_payment_event: same contract as 0113 plus the guards above.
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
               set online_paid_amount = greatest(online_paid_amount - intent.amount, 0)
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
