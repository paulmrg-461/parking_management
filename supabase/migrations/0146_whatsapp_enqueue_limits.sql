-- Security: the staff WhatsApp queue sends only the app's templates, at a
-- bounded rate.
--
-- `enqueue_whatsapp_message` (0042) accepted any template name and any number
-- of messages: a stolen operator session could queue thousands of messages
-- (each one billed by Meta) or probe arbitrary approved templates. Now:
--   * the template must be one the app sends from the staff UI
--     (`receipt`, `vehicle_ready`, `pass_expiry`) -> `InvalidTemplateError`;
--     server-side flows (reservations, waitlist, pass renewal) insert their
--     rows directly and are not affected;
--   * at most 30 messages per user per rolling hour, and 5 per recipient
--     per lot per hour -> `WhatsappRateLimitError`.

create index if not exists ix_whatsapp_user_created
    on public.whatsapp_messages (user_id, created_at desc)
    where user_id is not null;
create index if not exists ix_whatsapp_lot_phone_created
    on public.whatsapp_messages (lot_id, to_phone, created_at desc);

-- Latest body: 0042.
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
    digits text := regexp_replace(coalesce(p_to_phone, ''), '\D', '', 'g');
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
