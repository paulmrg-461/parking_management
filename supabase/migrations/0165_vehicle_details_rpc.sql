-- Vehicle details: a lot admin edits only vehicles their lot served.
--
-- `vehicles` rows are global (one row per plate) and `vehicles_admin_write`
-- let any lot admin UPDATE them through PostgREST, changing what every other
-- lot sees. Reads were already lot-scoped in 0144; this closes the write side
-- the same way:
--
--   * the direct UPDATE grant and policy are removed;
--   * `update_vehicle_details` requires an admin, requires the vehicle to have
--     a session, pass or reservation in the caller's lot (platform admins
--     pass), keeps the optimistic-concurrency check inside the RPC and bumps
--     `version` through the existing `trg_row_version` trigger.
--
-- The patch is a JSON object so "absent" (keep) and "null" (clear) stay
-- distinct, exactly like the PostgREST patch the app sent before. `notes` is
-- not here: `update_vehicle_flags` owns it, with the same lot scope.

create or replace function public.update_vehicle_details(
    p_id integer,
    p_patch jsonb,
    p_base_version integer default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
    vehicle public.vehicles%rowtype;
    lot integer;
    allowed constant text[] := array[
        'category_id', 'color', 'brand', 'owner_phone', 'owner_name'
    ];
    unknown_keys text[];
    category integer;
begin
    perform public.require_admin();
    if p_id is null or jsonb_typeof(coalesce(p_patch, 'null'::jsonb)) <> 'object' then
        raise exception 'InvalidDataError';
    end if;

    select coalesce(array_agg(k), '{}')
      into unknown_keys
      from jsonb_object_keys(p_patch) as k
     where k <> all (allowed);
    if array_length(unknown_keys, 1) is not null then
        raise exception 'InvalidDataError';
    end if;

    select * into vehicle from public.vehicles where id = p_id for update;
    if not found then
        raise exception 'VehicleNotFoundError';
    end if;

    -- Scope. `vehicle_in_current_lot` admits every admin, which is what let a
    -- lot admin edit a vehicle another lot served, so the check is explicit.
    if not public.is_platform_admin() then
        lot := public.current_lot_id();
        if not (
            exists (
                select 1 from public.parking_sessions s
                 where s.vehicle_id = p_id and s.lot_id = lot
            )
            or exists (
                select 1 from public.monthly_passes mp
                 where mp.vehicle_id = p_id and mp.lot_id = lot
            )
            or exists (
                select 1 from public.category_reservations r
                 where r.plate = vehicle.plate
                   and r.lot_id = lot
                   and r.status in ('active', 'used')
            )
        ) then
            -- Same error as an unknown plate: never reveal that it exists
            -- elsewhere.
            raise exception 'VehicleNotFoundError';
        end if;
    end if;

    if p_base_version is not null and p_base_version <> vehicle.version then
        raise exception 'VersionConflictError';
    end if;

    if p_patch ? 'category_id' then
        category := (p_patch ->> 'category_id')::integer;
        if category is null then
            raise exception 'InvalidDataError';
        end if;
        if not exists (select 1 from public.categories c where c.id = category) then
            raise exception 'CategoryNotFoundError';
        end if;
        if not public.is_platform_admin()
           and not exists (
               select 1 from public.categories c
                where c.id = category and c.lot_id = lot
           ) then
            raise exception 'CategoryNotFoundError';
        end if;
    end if;

    update public.vehicles
       set category_id = case when p_patch ? 'category_id'
                              then category else category_id end,
           color = case when p_patch ? 'color'
                        then nullif(btrim(coalesce(p_patch ->> 'color', '')), '')
                        else color end,
           brand = case when p_patch ? 'brand'
                        then nullif(btrim(coalesce(p_patch ->> 'brand', '')), '')
                        else brand end,
           owner_phone = case when p_patch ? 'owner_phone'
                              then nullif(btrim(coalesce(p_patch ->> 'owner_phone', '')), '')
                              else owner_phone end,
           owner_name = case when p_patch ? 'owner_name'
                             then nullif(btrim(coalesce(p_patch ->> 'owner_name', '')), '')
                             else owner_name end
     where id = p_id
     returning * into vehicle;

    return to_jsonb(vehicle);
end;
$$;

revoke all on function public.update_vehicle_details(integer, jsonb, integer)
    from public, anon;
grant execute on function public.update_vehicle_details(integer, jsonb, integer)
    to authenticated;

-- No direct write path left: the RPC is the only way an admin edits details.
revoke update on public.vehicles from authenticated;
drop policy if exists vehicles_admin_write on public.vehicles;
