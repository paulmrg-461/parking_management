-- Performance: vehicle registry search.
--
-- The app searched `vehicles` through PostgREST. `vehicles_read` is a function
-- call per row and ILIKE is not leakproof, so Postgres must run the policy on
-- every vehicle first and can never use the trigram index: the time grows with
-- the whole installation, not with the matches.
--
-- `search_vehicles` applies the same scope as `vehicle_in_current_lot` written
-- as plain subqueries, so the planner starts from the trigram matches (or from
-- the lot's own rows when there is no term). It is a tenancy surface: keep the
-- three EXISTS below equal to `vehicle_in_current_lot`. The parity test in
-- tests/vehicle_scope_test.sql compares both for every kind of caller.
--
-- The table and its policy do not change: older apps keep searching through
-- PostgREST as before.

create index if not exists ix_vehicles_owner_name_trgm
    on public.vehicles using gin (owner_name gin_trgm_ops);
create index if not exists ix_vehicles_owner_phone_trgm
    on public.vehicles using gin (owner_phone gin_trgm_ops);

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

analyze public.vehicles;
