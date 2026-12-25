-- SEC-05: platform-only checks raise their own code.
--
-- Lot admins calling a platform RPC got AdminRequiredError, the same code as
-- a lot-admin check, so the UI could not tell "ask a platform admin" from
-- "you are not a lot admin". Only platform-only checks change; lot-admin
-- checks keep AdminRequiredError.
-- Latest body of require_platform_admin: 0153. update_vehicle_flags (0159)
-- already delegates its blacklist check to this helper.

create or replace function public.require_platform_admin()
returns integer
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    uid integer := public.require_app_user();
begin
    if not public.is_platform_admin() then
        raise exception 'PlatformAdminRequiredError';
    end if;
    return uid;
end;
$$;

revoke all on function public.require_platform_admin() from public, anon;
grant execute on function public.require_platform_admin()
    to authenticated, service_role;
