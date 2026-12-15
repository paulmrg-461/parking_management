-- Security: the vehicle blacklist is installation-wide, so only a PLATFORM
-- admin may change it.
--
-- Vehicles are global (one row per plate, shared by every lot) and a
-- blacklisted plate is refused at check-in, reservation and LPR in EVERY lot.
-- Until now `update_vehicle_flags` accepted `p_blacklisted` from any
-- `is_admin()`, i.e. the admin of the request's lot (0154), so a lot admin
-- could block or clear a plate for all the other sites.
--
-- From here on:
--   * update_vehicle_flags: a non-null `p_blacklisted` needs
--     `require_platform_admin()`. Notes and owner phone/name stay open to the
--     lot staff (unchanged); there is no blacklist reason column (the reason
--     lives in the notes).
--   * Direct writes: `authenticated` holds a table-level UPDATE grant (0075,
--     the admin vehicle editor PATCHes color/brand/category) and
--     `vehicles_admin_write` / `vehicles_admin_insert` admit lot admins, so
--     PostgREST could flip the flag around the RPC. A column REVOKE does not
--     override a table-level grant, so a guard trigger (same pattern as the
--     `is_platform_admin` guard in 0153) refuses any change of
--     `is_blacklisted` made as `authenticated`/`anon`, including an INSERT of
--     an already blacklisted vehicle. Definer RPCs and the service role run as
--     their owner and pass. Even a platform admin goes through the RPC: one
--     audited path.
--
-- The existing `trg_audit_row` on vehicles (0031) records every change.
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
    if not found then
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

-- ---------------------------------------------------------------------------
-- Guard: PostgREST can never change the flag (see header).
-- ---------------------------------------------------------------------------
create or replace function public.guard_vehicle_blacklist()
returns trigger
language plpgsql
set search_path = public
as $$
begin
    if current_user in ('authenticated', 'anon')
       and new.is_blacklisted is distinct from
           (case when tg_op = 'INSERT' then false else old.is_blacklisted end)
    then
        raise exception 'AdminRequiredError';
    end if;
    return new;
end;
$$;

revoke all on function public.guard_vehicle_blacklist() from public, anon, authenticated;

drop trigger if exists trg_guard_vehicle_blacklist on public.vehicles;
create trigger trg_guard_vehicle_blacklist
    before insert or update of is_blacklisted on public.vehicles
    for each row execute function public.guard_vehicle_blacklist();
