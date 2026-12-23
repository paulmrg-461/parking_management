-- Every queued WhatsApp message carries the lot country's dial code (I18N-01).
--
-- Meta needs the full international number. Reservation confirmations,
-- reminders, cancellations and waitlist offers copied `customer_phone`, which
-- is stored in national form (`3001112233`), so those messages could never be
-- delivered; only pass renewal called `lot_phone_e164` (0162).
--
-- A `before insert` trigger covers every producer, present and future. Digits
-- only, no `+`, as the queue already stores staff and renewal numbers.
-- `lot_phone_e164` leaves international or foreign numbers as given, so nothing
-- is prefixed twice. Rows already queued are not rewritten.

create or replace function public.trg_whatsapp_messages_dial_code()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    new.to_phone := public.lot_phone_e164(new.lot_id, new.to_phone);
    return new;
end;
$$;

revoke all on function public.trg_whatsapp_messages_dial_code()
    from public, anon, authenticated;

drop trigger if exists trg_whatsapp_messages_dial_code on public.whatsapp_messages;
create trigger trg_whatsapp_messages_dial_code
    before insert on public.whatsapp_messages
    for each row
    when (new.lot_id is not null)
    execute function public.trg_whatsapp_messages_dial_code();

-- The per-recipient ceiling compares `to_phone`, so it must look for the
-- number as the trigger stores it; otherwise a national number would never
-- match its own previous messages. Latest body: 0146, only `digits` changes.
create or replace function public.enqueue_whatsapp_message(
    p_to_phone text,
    p_template text,
    p_params jsonb default '[]'::jsonb,
    p_language text default 'es'
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    actor integer := public.require_app_user();
    lot integer := public.current_lot_id();
    digits text := public.lot_phone_e164(
        lot, regexp_replace(coalesce(p_to_phone, ''), '\D', '', 'g'));
    template_name text := lower(btrim(coalesce(p_template, '')));
    per_user_hourly constant integer := 30;
    per_recipient_hourly constant integer := 5;
    enabled boolean;
    inserted public.whatsapp_messages%rowtype;
begin
    select coalesce(whatsapp_auto, false) into enabled
      from public.parking_settings where lot_id = lot;
    if not coalesce(enabled, false) then
        raise exception 'WhatsappDisabledError';
    end if;
    if length(digits) not between 7 and 15 then
        raise exception 'InvalidPhoneError';
    end if;
    if template_name = '' then
        raise exception 'InvalidDataError';
    end if;
    if template_name <> all (array['receipt', 'vehicle_ready', 'pass_expiry']) then
        raise exception 'InvalidTemplateError';
    end if;
    if jsonb_typeof(coalesce(p_params, '[]'::jsonb)) <> 'array' then
        raise exception 'InvalidDataError';
    end if;
    if jsonb_array_length(coalesce(p_params, '[]'::jsonb)) > 10 then
        raise exception 'InvalidDataError';
    end if;

    -- Serialize per user so two concurrent calls cannot both pass the count.
    perform pg_advisory_xact_lock(hashtext('whatsapp_enqueue'), actor);
    if (
        select count(*) from public.whatsapp_messages m
         where m.user_id = actor
           and m.created_at > now() - interval '1 hour'
    ) >= per_user_hourly
    or (
        select count(*) from public.whatsapp_messages m
         where m.lot_id = lot
           and m.to_phone = digits
           and m.user_id is not null
           and m.created_at > now() - interval '1 hour'
    ) >= per_recipient_hourly then
        raise exception 'WhatsappRateLimitError';
    end if;

    insert into public.whatsapp_messages (
        user_id, lot_id, to_phone, template, language, params
    )
    values (
        actor, lot, digits, template_name,
        left(coalesce(nullif(btrim(p_language), ''), 'es'), 10),
        coalesce(p_params, '[]'::jsonb)
    )
    returning * into inserted;

    return jsonb_build_object(
        'id', inserted.id,
        'status', inserted.status,
        'to_phone', inserted.to_phone
    );
end;
$$;

revoke all on function public.enqueue_whatsapp_message(text, text, jsonb, text) from public, anon;
grant execute on function public.enqueue_whatsapp_message(text, text, jsonb, text)
    to authenticated, service_role;
