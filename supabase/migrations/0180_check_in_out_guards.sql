-- Guards of check_in, check_out and revoke_merchant_validation.
--
-- * check_in: an entry time older than `max_client_entry_age()` raises
--   `InvalidEntryTimeError`. A device whose clock says 1970 opened a stay whose
--   fare overflows, so it could never be closed.
-- * check_out: a discount above what the desk still collects raises
--   `InvalidDiscountError`; it used to lower `amount_charged` below the money
--   already received online.
-- * check_in / check_out: the key is claimed under its lock
--   (`claim_idempotent`), like the shift RPCs. A retry sent while the first
--   call is running waits and gets the stored answer, instead of
--   `DuplicateOpenSessionError` / `SessionAlreadyClosedError`. What the hash
--   covers is unchanged (0176).
-- * revoke_merchant_validation: takes the session lock check_out takes, and
--   only turns a `pending` row into `revoked`. A revoke that waited for a
--   check-out used to overwrite the benefit it had just applied.
-- Signatures and grants of the three RPCs are unchanged.

-- How far in the past an entry may be registered. Deliberately generous: it
-- only has to stop broken clocks, and an offline check-in that waited for days
-- in the outbox is a real stay that must not be lost.
create or replace function public.max_client_entry_age()
returns interval
language sql
immutable
set search_path = public
as $$ select interval '7 days' $$;

revoke all on function public.max_client_entry_age() from public, anon, authenticated;
grant execute on function public.max_client_entry_age() to service_role;

CREATE OR REPLACE FUNCTION public.check_in(p_plate text, p_category_id integer DEFAULT NULL::integer, p_color text DEFAULT NULL::text, p_brand text DEFAULT NULL::text, p_photos jsonb DEFAULT '[]'::jsonb, p_idempotency_key text DEFAULT NULL::text, p_client_entry_time timestamp with time zone DEFAULT NULL::timestamp with time zone, p_lot_id integer DEFAULT NULL::integer, p_left_keys boolean DEFAULT false, p_spot_id integer DEFAULT NULL::integer, p_videos jsonb DEFAULT '[]'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    operator_id integer := public.require_app_user();
    lot_value integer := public.resolve_lot(p_lot_id);
    normalized_plate text := upper(regexp_replace(coalesce(p_plate, ''), '\s', '', 'g'));
    vehicle public.vehicles%rowtype;
    session public.parking_sessions%rowtype;
    entry_at timestamptz;
    response jsonb;
    replay jsonb;
    photo jsonb;
    photo_count integer := 0;
    video jsonb;
    video_count integer := 0;
    category_name text;
    spot_group text;
    spot public.parking_spots%rowtype;
    chosen_spot integer;
    spots_total integer := 0;
    request_hash text := md5(jsonb_build_object(
        'plate', normalized_plate,
        'color', nullif(btrim(p_color), ''),
        'brand', nullif(btrim(p_brand), ''),
        'left_keys', coalesce(p_left_keys, false),
        'spot_id', p_spot_id
    )::text);
begin
    if normalized_plate = '' then
        raise exception 'VehicleNotFoundError';
    end if;

    if p_idempotency_key is not null then
        replay := public.claim_idempotent(p_idempotency_key, operator_id, 'rpc/check_in', request_hash);
        if replay is not null then
            return replay;
        end if;
    end if;

    if p_client_entry_time is not null and p_client_entry_time > now() + interval '5 minutes' then
        raise exception 'InvalidEntryTimeError';
    end if;
    if p_client_entry_time < now() - public.max_client_entry_age() then
        raise exception 'InvalidEntryTimeError';
    end if;
    entry_at := coalesce(p_client_entry_time, now());

    select * into vehicle from public.vehicles v where v.plate = normalized_plate;
    if not found then
        if p_category_id is null then
            raise exception 'VehicleNotRegisteredError';
        end if;
        if not exists (
            select 1 from public.categories c
             where c.id = p_category_id
               and c.lot_id = lot_value
        ) then
            raise exception 'CategoryNotFoundError';
        end if;
        insert into public.vehicles (plate, category_id, color, brand, created_by)
        values (normalized_plate, p_category_id, p_color, p_brand, operator_id)
        on conflict (plate) do update set plate = excluded.plate
        returning * into vehicle;
    end if;

    if not exists (
        select 1 from public.categories c
         where c.id = vehicle.category_id
           and c.lot_id = lot_value
    ) then
        if p_category_id is not null and exists (
            select 1 from public.categories c
             where c.id = p_category_id
               and c.lot_id = lot_value
        ) then
            vehicle.category_id := p_category_id;
        else
            select c2.id into vehicle.category_id
              from public.categories c2
              join public.categories c1 on c1.name = c2.name
             where c1.id = vehicle.category_id
               and c2.lot_id = lot_value
             limit 1;
            if vehicle.category_id is null then
                raise exception 'CategoryNotFoundError';
            end if;
        end if;
        update public.vehicles
           set category_id = vehicle.category_id
         where id = vehicle.id;
    end if;

    if vehicle.is_blacklisted then
        raise exception 'VehicleBlacklistedError';
    end if;

    if exists (
        select 1 from public.parking_sessions s
         where s.vehicle_id = vehicle.id and s.status = 'open'
    ) then
        raise exception 'DuplicateOpenSessionError';
    end if;

    select c.name into category_name
      from public.categories c
     where c.id = vehicle.category_id;
    spot_group := public.category_group(category_name);

    -- Serialize spot selection for the group (the capacity guard locks the
    -- same key later, so ordering is stable).
    perform pg_advisory_xact_lock(
        hashtext('group:' || lot_value || ':' || spot_group)
    );

    if p_spot_id is not null then
        select * into spot
          from public.parking_spots sp
         where sp.id = p_spot_id
           and sp.lot_id = lot_value
         for update;
        if not found then
            raise exception 'SpotNotFoundError';
        end if;
        if spot.group_name <> spot_group then
            raise exception 'SpotGroupMismatchError';
        end if;
        if spot.status <> 'active' then
            raise exception 'SpotOutOfServiceError';
        end if;
        if exists (
            select 1 from public.parking_sessions s
             where s.status = 'open' and s.spot_id = spot.id
        ) then
            raise exception 'SpotTakenError';
        end if;
        chosen_spot := spot.id;
    else
        select count(*) into spots_total
          from public.parking_spots sp
         where sp.lot_id = lot_value
           and sp.group_name = spot_group;

        if spots_total > 0 then
            select sp.* into spot
              from public.parking_spots sp
             where sp.lot_id = lot_value
               and sp.group_name = spot_group
               and sp.status = 'active'
               and not exists (
                   select 1 from public.parking_sessions s
                    where s.status = 'open' and s.spot_id = sp.id
               )
             order by sp.grid_row, sp.grid_col
             limit 1
             for update;
            if not found then
                raise exception 'ParkingFullError';
            end if;
            chosen_spot := spot.id;
        end if;
    end if;

    -- A reservation for this plate holds a slot: close it before the capacity
    -- trigger counts active reservations, so the car converts its hold into
    -- an occupied slot instead of being rejected.
    update public.category_reservations
       set status = 'used'
     where plate = vehicle.plate
       and lot_id = lot_value
       and status = 'active'
       and reserved_until + public.reservation_grace(lot_value) > now();

    begin
        insert into public.parking_sessions (
            vehicle_id, operator_id, entry_time, status, lot_id, left_keys, spot_id,
            category_id
        )
        values (
            vehicle.id, operator_id, entry_at, 'open', lot_value,
            coalesce(p_left_keys, false), chosen_spot, vehicle.category_id
        )
        returning * into session;
    exception when unique_violation then
        raise exception 'DuplicateOpenSessionError';
    end;

    for photo in select * from jsonb_array_elements(coalesce(p_photos, '[]'::jsonb)) loop
        perform public.require_evidence_object(photo ->> 'path');
        insert into public.evidence_photos (session_id, file_path, taken_at)
        values (
            session.id,
            photo ->> 'path',
            coalesce((photo ->> 'taken_at')::timestamptz, now())
        );
        photo_count := photo_count + 1;
    end loop;

    for video in select * from jsonb_array_elements(coalesce(p_videos, '[]'::jsonb)) loop
        perform public.require_evidence_object(video ->> 'path');
        insert into public.evidence_photos (
            session_id, file_path, taken_at, kind, duration_seconds
        )
        values (
            session.id,
            video ->> 'path',
            coalesce((video ->> 'taken_at')::timestamptz, now()),
            'video',
            nullif(video ->> 'duration_seconds', '')::integer
        );
        video_count := video_count + 1;
    end loop;

    response := jsonb_build_object(
        'id', session.id,
        'vehicle_id', vehicle.id,
        'plate', vehicle.plate,
        'status', session.status,
        'entry_time', session.entry_time,
        'lot_id', session.lot_id,
        'left_keys', session.left_keys,
        'photo_count', photo_count,
        'video_count', video_count,
        'spot_id', session.spot_id,
        'spot_code', (
            select ps.code from public.parking_spots ps where ps.id = session.spot_id
        )
    );

    if p_idempotency_key is not null then
        perform public.remember_idempotent(p_idempotency_key, operator_id, 'rpc/check_in', 201, response, request_hash);
    end if;

    return response;
end;
$function$;

CREATE OR REPLACE FUNCTION public.check_out(p_session_id integer, p_client_exit_time timestamp with time zone DEFAULT NULL::timestamp with time zone, p_idempotency_key text DEFAULT NULL::text, p_payment_method text DEFAULT 'cash'::text, p_discount_amount integer DEFAULT 0, p_discount_reason text DEFAULT NULL::text, p_lost_ticket boolean DEFAULT false, p_lost_ticket_reason text DEFAULT NULL::text, p_lot_id integer DEFAULT NULL::integer, p_card_type text DEFAULT NULL::text, p_cash_received integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    actor_id integer := public.require_app_user();
    lot_value integer := public.resolve_lot(p_lot_id);
    session public.parking_sessions%rowtype;
    vehicle public.vehicles%rowtype;
    exit_at timestamptz;
    quote jsonb;
    gross integer;
    discount integer := greatest(coalesce(p_discount_amount, 0), 0);
    amount integer;
    has_pass boolean;
    lost boolean := coalesce(p_lost_ticket, false);
    lost_reason text;
    tz text;
    response jsonb;
    replay jsonb;
    method text := coalesce(nullif(btrim(p_payment_method), ''), 'cash');
    card_kind text := nullif(lower(btrim(coalesce(p_card_type, ''))), '');
    cash_in integer := nullif(p_cash_received, 0);
    cash_back integer;
    shift integer;
    paid integer;
    paid_at timestamptz;
    grace integer;
    desk_due integer;
    settle jsonb;
    request_hash text;
begin
    if method not in ('cash', 'card', 'transfer', 'monthly_pass', 'exempt') then
        raise exception 'InvalidPaymentMethod';
    end if;
    if method = 'card' then
        if card_kind is null or card_kind not in ('debit', 'credit') then
            raise exception 'InvalidCardTypeError';
        end if;
    else
        card_kind := null;
    end if;
    if coalesce(p_discount_amount, 0) < 0 then
        raise exception 'InvalidDiscountError';
    end if;
    if lost then
        lost_reason := nullif(btrim(coalesce(p_lost_ticket_reason, '')), '');
        if lost_reason is null then
            raise exception 'LostTicketReasonRequired';
        end if;
        if method = 'monthly_pass' then
            raise exception 'LostTicketPassMethodError';
        end if;
    end if;

    -- Hashed before the server settles: `method`, `discount` and `cash_in` may
    -- change below (pass, online payment).
    request_hash := md5(jsonb_build_object(
        'session_id', p_session_id,
        'payment_method', method,
        'card_type', card_kind,
        'cash_received', case when method = 'cash' then cash_in end,
        'discount_amount', discount,
        'discount_reason', case when discount > 0
                                then nullif(btrim(p_discount_reason), '') end,
        'lost_ticket', lost,
        'lost_ticket_reason', lost_reason
    )::text);

    if p_idempotency_key is not null then
        replay := public.claim_idempotent(p_idempotency_key, actor_id, 'rpc/check_out', request_hash);
        if replay is not null then
            return replay;
        end if;
    end if;

    select * into session
      from public.parking_sessions s
     where s.id = p_session_id
     for update;
    if not found then
        raise exception 'SessionNotFoundError';
    end if;
    if session.status = 'closed' then
        raise exception 'SessionAlreadyClosedError';
    end if;
    if session.lot_id <> lot_value then
        raise exception 'LotRequiredError';
    end if;

    select * into vehicle from public.vehicles v where v.id = session.vehicle_id;
    if not found then
        raise exception 'VehicleNotFoundError';
    end if;

    if p_client_exit_time is not null
       and now() - p_client_exit_time > interval '12 hours' then
        raise exception 'StaleExitTimeError';
    end if;
    exit_at := coalesce(p_client_exit_time, now());
    if exit_at <= session.entry_time or exit_at > now() + interval '5 minutes' then
        raise exception 'InvalidExitTimeError';
    end if;

    select coalesce(business_timezone, 'America/Bogota'),
           coalesce(online_payment_grace_minutes, 15)
      into tz, grace
      from public.parking_settings
     where lot_id = session.lot_id;
    tz := coalesce(tz, 'America/Bogota');
    grace := coalesce(grace, 15);

    select exists (
        select 1 from public.monthly_passes mp
         where mp.vehicle_id = vehicle.id
           and mp.lot_id = session.lot_id
           and mp.active
           and mp.start_date <= (exit_at at time zone tz)::date
           and mp.end_date >= (exit_at at time zone tz)::date
    ) into has_pass;
    if lost then
        has_pass := false;
    end if;

    if has_pass then
        method := 'monthly_pass';
        discount := 0;
    end if;

    if discount > 0 then
        if not public.is_lot_admin(lot_value) then
            raise exception 'AdminRequiredError';
        end if;
        if p_discount_reason is null or length(btrim(p_discount_reason)) = 0 then
            raise exception 'DiscountReasonRequiredError';
        end if;
    end if;

    quote := public.fare_quote(session.id, exit_at, discount, lost);
    has_pass := (quote ->> 'has_pass')::boolean;
    gross := (quote ->> 'gross')::integer - (quote ->> 'adjustments_total')::integer;

    paid := session.online_paid_amount;
    paid_at := session.online_paid_at;
    settle := public.online_settlement_amounts(gross, paid, paid_at, exit_at, grace);
    gross := (settle ->> 'charged')::integer;
    desk_due := (settle ->> 'desk_due')::integer;

    -- A discount only lowers what the desk collects, never money already paid
    -- online, so amount_charged = online_paid_amount + desk_due.
    if discount > desk_due then
        raise exception 'InvalidDiscountError';
    end if;
    amount := gross - discount;
    desk_due := desk_due - discount;

    if paid > 0 and desk_due = 0 then
        method := 'online';
        cash_in := null;
        card_kind := null;
        cash_back := null;
    end if;

    if method = 'cash' then
        if cash_in is not null and cash_in < desk_due then
            raise exception 'InvalidCashReceivedError';
        end if;
        cash_back := case when cash_in is null then null else cash_in - desk_due end;
    else
        cash_in := null;
        cash_back := null;
    end if;

    select s.id into shift
      from public.shifts s
     where s.operator_id = actor_id
       and s.lot_id = session.lot_id
       and s.closed_at is null
     order by s.opened_at desc
     limit 1
     for share;

    update public.parking_sessions
       set status = 'closed',
           exit_time = exit_at,
           closed_recorded_at = now(),
           amount_charged = amount,
           gross_amount = (quote ->> 'gross')::integer,
           fare_adjustments = quote -> 'adjustments',
           payment_method = method,
           card_type = card_kind,
           cash_received = cash_in,
           cash_change = cash_back,
           discount_amount = discount,
           discount_reason = case when discount > 0 then btrim(p_discount_reason) end,
           discount_by = case when discount > 0 then actor_id end,
           discount_at = case when discount > 0 then now() end,
           lost_ticket = lost,
           lost_ticket_reason = lost_reason,
           shift_id = shift,
           ticket_number = 'TCK-' ||
               (select code from public.parking_lots where id = session.lot_id) ||
               '-' || lpad(session.id::text, 6, '0')
     where id = session.id
     returning * into session;

    -- Register what the quote actually applied and forfeit the rest.
    update public.merchant_validations v
       set status = 'applied',
           amount = (line ->> 'amount')::integer,
           applied_at = now()
      from jsonb_array_elements(quote -> 'adjustments') line
     where v.session_id = session.id
       and v.status = 'pending'
       and (line ->> 'type') = 'merchant'
       and v.id = (line ->> 'ref_id')::bigint;
    update public.merchant_validations
       set status = 'forfeited',
           amount = 0,
           applied_at = now()
     where session_id = session.id
       and status = 'pending';

    if paid > 0 and has_pass then
        insert into public.notifications (user_id, type, title, body, data, dedupe_key, lot_id)
        select u.id,
               'online_payment_review',
               'Pago en línea por revisar',
               'La sesión de ' || vehicle.plate || ' tenía mensualidad y un pago en línea.',
               jsonb_build_object(
                   'session_id', session.id,
                   'plate', vehicle.plate,
                   'amount', paid
               ),
               'online_pass:' || session.id || ':user:' || u.id,
               session.lot_id
          from public.lot_members lm
          join public.users u on u.id = lm.user_id
         where lm.lot_id = session.lot_id
           and lm.role = 'admin'
           and u.is_active
        on conflict (dedupe_key) do nothing;
    end if;

    response := jsonb_build_object(
        'id', session.id,
        'plate', vehicle.plate,
        'entry_time', session.entry_time,
        'exit_time', session.exit_time,
        'amount_charged', session.amount_charged,
        'gross_amount', session.gross_amount,
        'fare_adjustments', session.fare_adjustments,
        'pricing', quote -> 'pricing',
        'ticket_number', session.ticket_number,
        'payment_method', session.payment_method,
        'card_type', session.card_type,
        'cash_received', session.cash_received,
        'cash_change', session.cash_change,
        'lot_id', session.lot_id,
        'discount_amount', session.discount_amount,
        'discount_reason', session.discount_reason,
        'lost_ticket', session.lost_ticket,
        'lost_ticket_reason', session.lost_ticket_reason,
        'online_paid_amount', session.online_paid_amount
    );

    if p_idempotency_key is not null then
        perform public.remember_idempotent(p_idempotency_key, actor_id, 'rpc/check_out', 200, response, request_hash);
    end if;

    return response;
end;
$function$;

CREATE OR REPLACE FUNCTION public.revoke_merchant_validation(p_id bigint, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    lot integer := public.require_lot_admin();
    validation public.merchant_validations%rowtype;
    reason text := btrim(coalesce(p_reason, ''));
    session public.parking_sessions%rowtype;
begin
    select * into validation
      from public.merchant_validations v
     where v.id = p_id and v.lot_id = lot;
    if not found then
        raise exception 'ValidationNotFoundError';
    end if;
    if length(reason) < 3 or length(reason) > 200 then
        raise exception 'RevokeReasonRequiredError';
    end if;
    -- Waits for a check-out in progress, which reads the pending validations.
    select * into session
      from public.parking_sessions s
     where s.id = validation.session_id
     for share;
    if validation.status <> 'pending' or session.status <> 'open' then
        raise exception 'ValidationNotRevocableError';
    end if;

    update public.merchant_validations
       set status = 'revoked',
           revoked_by = public.current_app_user_id(),
           revoked_at = now(),
           revoke_reason = reason
     where id = validation.id
       and status = 'pending';
    if not found then
        raise exception 'ValidationNotRevocableError';
    end if;

    return jsonb_build_object('id', validation.id, 'status', 'revoked');
end;
$function$;
