-- A lot admin registers a vehicle from the registry page.
--
-- `vehicles_read` shows a vehicle only when the lot has a visit, a pass or a
-- reservation of it. A car typed in the registry has none yet, so the read back
-- of the insert failed (42501) for everybody but the platform admin, and
-- without it the car could not be sold a pass (0184).
--
-- `registered_lot_id` records the lot whose admin created the row, and that lot
-- reads it. Only a NEW row gets it: a plate that already exists still fails on
-- `vehicles_plate_key`, so registering never pulls a vehicle of another lot,
-- its owner or its notes into scope, and never overwrites them. The lot reaches
-- that vehicle the usual way, with a check-in or a reservation.
--
-- The default fills the column for the installed apps too. A check-in creates
-- vehicles as SECURITY DEFINER, so it leaves it null (`client_lot_id`, 0188).
--
-- Lock: ACCESS EXCLUSIVE on vehicles and SHARE ROW EXCLUSIVE on parking_lots
-- until the commit. The column is added without a default (no rewrite); the
-- foreign key and the partial index read vehicles once and find only nulls.

alter table public.vehicles
    add column if not exists registered_lot_id integer
    references public.parking_lots(id) on delete set null;
alter table public.vehicles
    alter column registered_lot_id set default public.client_lot_id();

create index if not exists ix_vehicles_registered_lot
    on public.vehicles (registered_lot_id) where registered_lot_id is not null;

-- The scope rule. The policy passes the column of the row it checks: the row an
-- insert is about to return is not in the table yet, so it cannot be looked up.
create or replace function public.vehicle_in_current_lot(
    p_vehicle_id integer,
    p_plate text,
    p_registered_lot_id integer
)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    lot integer;
begin
    -- Platform admins first: they may read any lot, without a header.
    if public.is_platform_admin() then
        return true;
    end if;
    lot := public.current_lot_id();
    return p_registered_lot_id is not distinct from lot
        or exists (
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

revoke all on function public.vehicle_in_current_lot(integer, text, integer) from public, anon;
grant execute on function public.vehicle_in_current_lot(integer, text, integer)
    to authenticated, service_role;

-- Same rule for the callers that only have the id and the plate.
create or replace function public.vehicle_in_current_lot(p_vehicle_id integer, p_plate text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
    select public.vehicle_in_current_lot(
        p_vehicle_id,
        p_plate,
        (select v.registered_lot_id from public.vehicles v where v.id = p_vehicle_id)
    )
$$;

revoke all on function public.vehicle_in_current_lot(integer, text) from public, anon;
grant execute on function public.vehicle_in_current_lot(integer, text) to authenticated, service_role;

drop policy if exists vehicles_read on public.vehicles;
create policy vehicles_read on public.vehicles
    for select to authenticated
    using (public.vehicle_in_current_lot(id, plate, registered_lot_id));

-- A client registers for the lot of its request and for no other.
drop policy if exists vehicles_admin_insert on public.vehicles;
create policy vehicles_admin_insert on public.vehicles
    for insert to authenticated
    with check (
        public.is_admin()
        and registered_lot_id is not distinct from public.lot_from_header()
    );

-- Latest body: 0185. Only the registered lot is new; keep the scope equal to
-- `vehicle_in_current_lot` (parity test in tests/vehicle_scope_test.sql).
create or replace function public.search_vehicles(
    p_query text default null,
    p_limit integer default 50,
    p_offset integer default 0
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
-- The term, the lot and the role decide the plan: never reuse a generic one.
set plan_cache_mode = force_custom_plan
as $$
declare
    term text := btrim(coalesce(p_query, ''));
    pattern text;
    page_size integer := least(greatest(coalesce(p_limit, 50), 1), 1000);
    skipped integer := greatest(coalesce(p_offset, 0), 0);
    everything boolean;
    lot integer;
    result jsonb;
begin
    perform public.require_app_user();
    -- Platform admins read every lot, with or without a header.
    everything := public.is_platform_admin();
    if not everything then
        lot := public.current_lot_id();
    end if;
    -- The term is literal text: escape the LIKE wildcards.
    pattern := '%' || replace(replace(replace(term,
        '\', '\\'), '%', '\%'), '_', '\_') || '%';

    with matches as materialized (
        select v.id
          from public.vehicles v
         where (term = ''
                or v.plate ilike pattern
                or v.owner_name ilike pattern
                or v.owner_phone ilike pattern)
           and (everything
                or v.registered_lot_id = lot
                or exists (
                    select 1 from public.parking_sessions s
                     where s.vehicle_id = v.id and s.lot_id = lot
                )
                or exists (
                    select 1 from public.monthly_passes mp
                     where mp.vehicle_id = v.id and mp.lot_id = lot
                )
                or exists (
                    select 1 from public.category_reservations r
                     where r.plate = v.plate and r.lot_id = lot
                ))
    ),
    page as (
        select m.id from matches m order by m.id limit page_size offset skipped
    )
    select jsonb_build_object(
        'total', (select count(*) from matches),
        'items', coalesce((
            select jsonb_agg(jsonb_build_object(
                       'id', v.id,
                       'plate', v.plate,
                       'category_id', v.category_id,
                       'color', v.color,
                       'brand', v.brand,
                       'owner_phone', v.owner_phone,
                       'owner_name', v.owner_name,
                       'version', v.version
                   ) order by v.id)
              from page p
              join public.vehicles v on v.id = p.id
        ), '[]'::jsonb)
    ) into result;
    return result;
end;
$$;

revoke all on function public.search_vehicles(text, integer, integer) from public, anon;
grant execute on function public.search_vehicles(text, integer, integer)
    to authenticated, service_role;

-- Latest body: 0178. Only the registered lot is new: a car just typed in the
-- registry can be corrected before its first visit.
CREATE OR REPLACE FUNCTION public.update_vehicle_details(p_id integer, p_patch jsonb, p_base_version integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
            vehicle.registered_lot_id is not distinct from lot
            or exists (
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

    if p_patch ? 'category_id' then
        update public.parking_sessions s
           set category_id = category
          from public.categories c
         where s.vehicle_id = p_id
           and s.status = 'open'
           and c.id = category
           and c.lot_id = s.lot_id;
    end if;

    return to_jsonb(vehicle);
end;
$function$;

revoke all on function public.update_vehicle_details(integer, jsonb, integer) from public, anon;
grant execute on function public.update_vehicle_details(integer, jsonb, integer)
    to authenticated, service_role;
