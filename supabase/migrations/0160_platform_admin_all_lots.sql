-- A platform admin can work in every lot, not only in the ones it belongs to.
--
-- Until now `my_lots()` listed lot_members rows only, so the lot switcher of a
-- platform admin hid every lot it was not a member of, and `current_lot_id()`
-- (0032) rejected an `x-lot-id` of a non-member lot with LotRequiredError.
--
--   * my_lots(): platform admins get every ACTIVE lot; the lots they belong to
--     keep their lot_members row (and role), the others are synthesized with
--     role 'admin' (is_admin()/is_lot_admin() already treat them as admin,
--     0153). Everyone else is unchanged: membership rows only.
--   * current_lot_id(): a platform admin may pick any existing lot; every
--     other caller still needs a lot_members row for the header's lot.
--
-- Grants are restated explicitly (0149 convention).

create or replace function public.my_lots()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    uid integer := public.require_app_user();
    platform boolean := public.is_platform_admin();
    result jsonb;
begin
    select coalesce(jsonb_agg(item order by item ->> 'name'), '[]'::jsonb)
      into result
      from (
        select jsonb_build_object(
                   'id', l.id,
                   'code', l.code,
                   'name', l.name,
                   'timezone', l.timezone,
                   'role', coalesce(lm.role, 'admin'),
                   'active', l.active
               ) as item
          from public.parking_lots l
          left join public.lot_members lm
                 on lm.lot_id = l.id and lm.user_id = uid
         where lm.user_id is not null or (platform and l.active)
      ) rows;
    return result;
end;
$$;

create or replace function public.current_lot_id()
returns integer
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    uid integer := public.current_app_user_id();
    candidate integer := public.lot_from_header();
begin
    if uid is null then
        raise exception 'InvalidTokenError';
    end if;
    if candidate is null then
        raise exception 'LotRequiredError';
    end if;
    if not (
        exists (
            select 1 from public.lot_members lm
             where lm.user_id = uid and lm.lot_id = candidate
        )
        or (
            public.is_platform_admin()
            and exists (select 1 from public.parking_lots l where l.id = candidate)
        )
    ) then
        raise exception 'LotRequiredError';
    end if;
    return candidate;
end;
$$;

revoke all on function public.my_lots() from public, anon;
grant execute on function public.my_lots() to authenticated, service_role;
-- current_lot_id stays on the anon allowlist (0149): RLS helpers call it.
revoke all on function public.current_lot_id() from public;
grant execute on function public.current_lot_id() to anon, authenticated, service_role;
