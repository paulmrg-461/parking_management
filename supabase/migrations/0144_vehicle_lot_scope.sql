-- Security: vehicles are global rows, but a lot only reads the ones it served.
--
-- `vehicles_read` was `using (true)`: any signed-in member of any lot could
-- list every plate with its owner name and phone, and `vehicle_history`
-- returned every lot's visits. Now a non-admin reads a vehicle only when it
-- has a session, a monthly pass or a reservation in `current_lot_id()`; the
-- global admin (`is_admin()`) still reads everything.
--
-- Check-in is unaffected: an unknown-to-this-lot plate looks "new" to the
-- by-plate lookup and `check_in` (SECURITY DEFINER) reuses the existing global
-- row by plate, so the vehicle becomes visible to the lot from that visit on.

create or replace function public.vehicle_in_current_lot(p_vehicle_id integer, p_plate text)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    lot integer;
begin
    -- Admins first: they may read without a lot header.
    if public.is_admin() then
        return true;
    end if;
    lot := public.current_lot_id();
    return exists (
            select 1 from public.parking_sessions s
             where s.vehicle_id = p_vehicle_id and s.lot_id = lot
        )
        or exists (
            select 1 from public.monthly_passes mp
             where mp.vehicle_id = p_vehicle_id and mp.lot_id = lot
        )
        or exists (
            select 1 from public.category_reservations r
             where r.plate = p_plate and r.lot_id = lot
        );
end;
$$;

revoke all on function public.vehicle_in_current_lot(integer, text) from public, anon;
grant execute on function public.vehicle_in_current_lot(integer, text) to authenticated, service_role;

create index if not exists ix_sessions_vehicle_lot
    on public.parking_sessions (vehicle_id, lot_id);
create index if not exists ix_reservations_lot_plate
    on public.category_reservations (lot_id, plate);

drop policy if exists vehicles_read on public.vehicles;
create policy vehicles_read on public.vehicles
    for select to authenticated
    using (public.vehicle_in_current_lot(id, plate));

-- Latest body: 0119. Non-admins get only the current lot's visits and cannot
-- read a vehicle their lot never served.
create or replace function public.vehicle_history(p_plate text)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    normalized text := upper(regexp_replace(coalesce(p_plate, ''), '\s', '', 'g'));
    vehicle public.vehicles%rowtype;
    category_name text;
    result jsonb;
    all_lots boolean;
    lot integer;
begin
    perform public.require_app_user();
    if normalized = '' then
        raise exception 'VehicleNotFoundError';
    end if;
    all_lots := public.is_admin();
    lot := public.current_lot_id();

    select * into vehicle from public.vehicles v where v.plate = normalized;
    if not found then
        raise exception 'VehicleNotFoundError';
    end if;
    if not all_lots and not public.vehicle_in_current_lot(vehicle.id, vehicle.plate) then
        raise exception 'VehicleNotFoundError';
    end if;
    select c.name into category_name
      from public.categories c where c.id = vehicle.category_id;

    select jsonb_build_object(
        'plate', vehicle.plate,
        'vehicle_id', vehicle.id,
        'category_id', vehicle.category_id,
        'category_name', category_name,
        'color', vehicle.color,
        'brand', vehicle.brand,
        'is_blacklisted', vehicle.is_blacklisted,
        'notes', vehicle.notes,
        'owner_phone', vehicle.owner_phone,
        'owner_name', vehicle.owner_name,
        'visits', count(*),
        'current_lot_visits', count(*) filter (where s.lot_id = lot),
        'total_spent', coalesce(sum(s.amount_charged) filter (where s.status = 'closed'), 0),
        'open_sessions', count(*) filter (where s.status = 'open'),
        'sessions', coalesce(
            jsonb_agg(
                jsonb_build_object(
                    'id', s.id,
                    'entry_time', s.entry_time,
                    'exit_time', s.exit_time,
                    'status', s.status,
                    'amount_charged', s.amount_charged,
                    'gross_amount', s.gross_amount,
                    'fare_adjustments', s.fare_adjustments,
                    'ticket_number', s.ticket_number,
                    'payment_method', s.payment_method,
                    'lost_ticket', s.lost_ticket,
                    'discount_amount', s.discount_amount,
                    'discount_reason', s.discount_reason,
                    'lot_id', s.lot_id,
                    'lot_name', (select l.name from public.parking_lots l where l.id = s.lot_id),
                    'photo_count', (
                        select count(*)
                          from public.evidence_photos e
                         where e.session_id = s.id
                           and s.lot_id = lot
                    ),
                    'duration_seconds', case
                        when s.exit_time is not null
                            then extract(epoch from s.exit_time - s.entry_time)::bigint
                        else extract(epoch from now() - s.entry_time)::bigint
                    end
                )
                order by s.entry_time desc
            ) filter (where s.id is not null),
            '[]'::jsonb
        )
    ) into result
      from public.parking_sessions s
     where s.vehicle_id = vehicle.id
       and (all_lots or s.lot_id = lot);

    return result;
end;
$$;

revoke all on function public.vehicle_history(text) from public, anon;
grant execute on function public.vehicle_history(text) to authenticated, service_role;
