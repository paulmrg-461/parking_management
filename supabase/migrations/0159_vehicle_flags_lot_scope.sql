-- Security: update_vehicle_flags must respect the lot isolation of 0144.
--
-- Vehicles are global rows and the function is SECURITY DEFINER, so it skipped
-- the `vehicles_read` RLS policy: any signed-in user could call
-- update_vehicle_flags('PLATE') with every other argument null and get back
-- owner_phone / owner_name of a vehicle no session, pass or reservation of
-- their lot ever touched, learn which plates exist, and overwrite its notes or
-- owner data.
--
-- From here on the target vehicle must be visible to the caller's lot
-- (`vehicle_in_current_lot`, which already admits platform admins). A vehicle
-- out of scope raises VehicleNotFoundError, exactly like an unknown plate, so
-- the response does not reveal whether the plate exists elsewhere.
-- The platform-only blacklist rule of 0158 is unchanged.
--
-- check-in is not affected: it creates/reuses the vehicle and opens a session
-- in the same call, after which the vehicle is in the lot's scope.
-- Grants are restated explicitly (0149 convention).

create or replace function public.update_vehicle_flags(
    p_plate text,
    p_blacklisted boolean default null,
    p_notes text default null,
    p_owner_phone text default null,
    p_owner_name text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    normalized text := upper(regexp_replace(coalesce(p_plate, ''), '\s', '', 'g'));
    vehicle public.vehicles%rowtype;
    phone text;
    normalized_name text;
begin
    perform public.require_app_user();
    if normalized = '' then
        raise exception 'VehicleNotFoundError';
    end if;
    -- Global flag: platform admins only (raises AdminRequiredError).
    if p_blacklisted is not null then
        perform public.require_platform_admin();
    end if;

    if p_owner_phone is not null then
        phone := nullif(btrim(p_owner_phone), '');
        if phone is not null
           and length(regexp_replace(phone, '\D', '', 'g')) not between 7 and 15 then
            raise exception 'InvalidPhoneError';
        end if;
    end if;

    if p_owner_name is not null then
        normalized_name := nullif(btrim(p_owner_name), '');
        if normalized_name is not null and length(normalized_name) < 2 then
            raise exception 'InvalidOwnerNameError';
        end if;
    end if;

    select * into vehicle
      from public.vehicles v
     where v.plate = normalized
     for update;
    -- Unknown plate and out-of-lot vehicle are indistinguishable.
    if not found
       or not public.vehicle_in_current_lot(vehicle.id, vehicle.plate) then
        raise exception 'VehicleNotFoundError';
    end if;

    update public.vehicles
       set is_blacklisted = coalesce(p_blacklisted, is_blacklisted),
           notes = case
               when p_notes is null then notes
               else nullif(btrim(p_notes), '')
           end,
           owner_phone = case
               when p_owner_phone is null then owner_phone
               else phone
           end,
           owner_name = case
               when p_owner_name is null then owner_name
               else normalized_name
           end
     where id = vehicle.id
     returning * into vehicle;

    return jsonb_build_object(
        'plate', vehicle.plate,
        'is_blacklisted', vehicle.is_blacklisted,
        'notes', vehicle.notes,
        'owner_phone', vehicle.owner_phone,
        'owner_name', vehicle.owner_name
    );
end;
$$;

revoke all on function public.update_vehicle_flags(text, boolean, text, text, text) from public, anon;
grant execute on function public.update_vehicle_flags(text, boolean, text, text, text) to authenticated, service_role;
