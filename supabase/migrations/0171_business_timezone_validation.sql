-- `business_timezone` is editable from Ajustes, so it must be a real zone.
--
-- Until now only migrations wrote it. An unknown name would make every
-- `at time zone` of the lot fail: billing, reports and the scheduled jobs.
-- Only an IANA region name or UTC is accepted: abbreviations (`EST`) and
-- `posix/` or `Etc/` aliases ignore daylight saving or invert the sign.
-- The view is read only when the value changes.

create or replace function public.trg_parking_settings_timezone()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    if tg_op = 'UPDATE' and new.business_timezone is not distinct from old.business_timezone then
        return new;
    end if;
    if new.business_timezone is null
       or (new.business_timezone <> 'UTC'
           and new.business_timezone !~ '^(Africa|America|Antarctica|Asia|Atlantic|Australia|Europe|Indian|Pacific)/')
       or not exists (
           select 1 from pg_catalog.pg_timezone_names z
            where z.name = new.business_timezone
       ) then
        raise exception 'InvalidTimezoneError';
    end if;
    return new;
end;
$$;

revoke all on function public.trg_parking_settings_timezone()
    from public, anon, authenticated;

-- Named to run after `trg_parking_settings_region`, which may move the zone
-- when the country changes (triggers fire in name order).
drop trigger if exists trg_parking_settings_timezone on public.parking_settings;
create trigger trg_parking_settings_timezone
    before insert or update on public.parking_settings
    for each row execute function public.trg_parking_settings_timezone();
