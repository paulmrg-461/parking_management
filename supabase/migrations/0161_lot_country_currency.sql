-- Lot country and currency (openspec/changes/add-country-currency).
--
--   1. `parking_settings.country` (ISO 3166-1 alpha-2: CO, US, BR; default CO)
--      next to `currency` (COP, USD, BRL). Independent: the app proposes the
--      country's default currency, the admin may keep another one.
--   2. The currency of a lot with monetary history (charged sessions,
--      shifts, passes, tariffs, pricing rules, merchants, loyalty rewards) is
--      locked: amounts are integer minor units and COP has no decimals while
--      USD/BRL store cents, so a change would silently re-denominate every
--      stored amount -> CurrencyLockedError. An empty lot may change it; the
--      settings amounts of the old unit are reset.
--   3. Online payments (Wompi) and electronic invoicing (DIAN) are
--      Colombia + COP only, enforced on both sides (enable elsewhere, or leave
--      CO/COP while enabled) -> OnlinePaymentsUnavailableError /
--      FiscalUnavailableError.
--   4. `business_timezone` follows the country while it still holds the
--      previous country's default; a custom zone is kept.
--   5. `format_money` learns BRL (`R$ 1.234,56`), mirroring Flutter `Money`.
--   6. `lot_region_status()` tells the settings page whether the currency is
--      locked and why.
-- Settings are written with PostgREST PATCH (RLS `settings_admin_write`), so
-- the rules live in a trigger. Grants are explicit (0149 convention).

alter table public.parking_settings
    add column if not exists country text not null default 'CO';

alter table public.parking_settings
    drop constraint if exists parking_settings_country_valid;
alter table public.parking_settings
    add constraint parking_settings_country_valid
    check (country in ('CO', 'US', 'BR'));

alter table public.parking_settings
    drop constraint if exists parking_settings_currency_valid;
alter table public.parking_settings
    add constraint parking_settings_currency_valid
    check (currency in ('COP', 'USD', 'BRL'));

alter table public.parking_settings
    drop constraint if exists parking_settings_online_payment_check;
alter table public.parking_settings
    add constraint parking_settings_online_payment_check check (
        online_payment_grace_minutes between 5 and 120
        and online_payment_min_amount between 0 and 100000000
        and (not online_payments_enabled or (currency = 'COP' and country = 'CO'))
    );

-- ---------------------------------------------------------------------------
-- Country defaults (pure).
-- ---------------------------------------------------------------------------
create or replace function public.country_default_currency(p_country text)
returns text
language sql
immutable
set search_path = public
as $$
    select case upper(coalesce(p_country, 'CO'))
               when 'US' then 'USD'
               when 'BR' then 'BRL'
               else 'COP'
           end;
$$;

create or replace function public.country_default_timezone(p_country text)
returns text
language sql
immutable
set search_path = public
as $$
    select case upper(coalesce(p_country, 'CO'))
               when 'US' then 'America/New_York'
               when 'BR' then 'America/Sao_Paulo'
               else 'America/Bogota'
           end;
$$;

revoke all on function public.country_default_currency(text) from public, anon;
revoke all on function public.country_default_timezone(text) from public, anon;
grant execute on function public.country_default_currency(text) to authenticated, service_role;
grant execute on function public.country_default_timezone(text) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 5. Money text (mirrors Flutter `Money.format`).
-- COP `$5.000`, USD `US$1,234.50`, BRL `R$ 1.234,56`.
-- ---------------------------------------------------------------------------
create or replace function public.format_money(p_amount bigint, p_currency text)
returns text
language sql
immutable
set search_path = public
as $$
    select case when p_amount < 0 then '-' else '' end ||
           case upper(coalesce(p_currency, 'COP'))
               when 'USD' then
                   'US$' || to_char(abs(p_amount) / 100, 'FM999,999,999,999,990') ||
                   '.' || lpad((abs(p_amount) % 100)::text, 2, '0')
               when 'BRL' then
                   'R$ ' || replace(to_char(abs(p_amount) / 100, 'FM999,999,999,999,990'), ',', '.') ||
                   ',' || lpad((abs(p_amount) % 100)::text, 2, '0')
               else
                   '$' || replace(to_char(abs(p_amount), 'FM999,999,999,999,990'), ',', '.')
           end;
$$;

-- Recreated in place: `create or replace` keeps the ACL of 0073; restated.
grant execute on function public.format_money(bigint, text) to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 2. Monetary history of a lot: the kinds of rows that hold its amounts.
-- ---------------------------------------------------------------------------
create or replace function public.lot_money_history(p_lot_id integer)
returns text[]
language sql
stable
security definer
set search_path = public
as $$
    select array_remove(array[
        case when exists (
            select 1 from public.parking_sessions s
             where s.lot_id = p_lot_id
               and (s.amount_charged is not null or s.online_paid_amount > 0)
        ) then 'sessions' end,
        case when exists (select 1 from public.shifts x where x.lot_id = p_lot_id)
             then 'shifts' end,
        case when exists (select 1 from public.monthly_passes p where p.lot_id = p_lot_id)
             then 'passes' end,
        case when exists (select 1 from public.tariffs t where t.lot_id = p_lot_id)
             then 'tariffs' end,
        case when exists (select 1 from public.pricing_rules r where r.lot_id = p_lot_id)
             then 'pricing_rules' end,
        case when exists (select 1 from public.merchants m where m.lot_id = p_lot_id)
             then 'merchants' end,
        case when exists (select 1 from public.loyalty_rewards r where r.lot_id = p_lot_id)
             then 'loyalty_rewards' end
    ], null);
$$;

revoke all on function public.lot_money_history(integer) from public, anon, authenticated;
grant execute on function public.lot_money_history(integer) to service_role;

-- ---------------------------------------------------------------------------
-- 6. Region status for the settings page (lot admins of the active lot).
-- ---------------------------------------------------------------------------
create or replace function public.lot_region_status()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    lot integer := public.require_lot_admin();
    settings public.parking_settings%rowtype;
    reasons text[] := public.lot_money_history(lot);
begin
    select * into settings from public.parking_settings ps where ps.lot_id = lot;
    return jsonb_build_object(
        'country', coalesce(settings.country, 'CO'),
        'currency', coalesce(settings.currency, 'COP'),
        'currency_locked', cardinality(reasons) > 0,
        'lock_reasons', to_jsonb(reasons),
        'fiscal_enabled', exists (
            select 1 from public.fiscal_settings f
             where f.lot_id = lot and f.mode <> 'off'
        ),
        'online_payments_available',
            coalesce(settings.country, 'CO') = 'CO'
            and coalesce(settings.currency, 'COP') = 'COP'
    );
end;
$$;

revoke all on function public.lot_region_status() from public, anon;
grant execute on function public.lot_region_status() to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 2-4. Settings trigger: validation, currency lock, Colombia-only gates,
-- timezone default.
-- ---------------------------------------------------------------------------
create or replace function public.trg_parking_settings_region()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
    colombian boolean;
begin
    if new.country is null or new.country not in ('CO', 'US', 'BR') then
        raise exception 'InvalidCountryError';
    end if;
    if new.currency is null or new.currency not in ('COP', 'USD', 'BRL') then
        raise exception 'InvalidCurrencyError';
    end if;

    if tg_op = 'UPDATE' and new.currency is distinct from old.currency then
        if cardinality(public.lot_money_history(new.lot_id)) > 0 then
            raise exception 'CurrencyLockedError';
        end if;
        -- Settings amounts of the old unit mean nothing in the new one.
        new.lost_ticket_fee := null;
        new.online_payment_min_amount := case when new.currency = 'COP' then 1500 else 0 end;
    end if;

    if tg_op = 'UPDATE' and new.country is distinct from old.country
       and old.business_timezone is not distinct from public.country_default_timezone(old.country)
       and new.business_timezone is not distinct from old.business_timezone then
        new.business_timezone := public.country_default_timezone(new.country);
    end if;

    colombian := new.country = 'CO' and new.currency = 'COP';
    if new.online_payments_enabled and not colombian then
        raise exception 'OnlinePaymentsUnavailableError';
    end if;
    if not colombian and exists (
        select 1 from public.fiscal_settings f
         where f.lot_id = new.lot_id and f.mode <> 'off'
    ) then
        raise exception 'FiscalUnavailableError';
    end if;
    return new;
end;
$$;

revoke all on function public.trg_parking_settings_region() from public, anon, authenticated;

drop trigger if exists trg_parking_settings_region on public.parking_settings;
create trigger trg_parking_settings_region
    before insert or update on public.parking_settings
    for each row execute function public.trg_parking_settings_region();

-- 3. Electronic invoicing only for CO + COP lots.
create or replace function public.trg_fiscal_settings_region()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    if new.mode <> 'off' and not exists (
        select 1 from public.parking_settings ps
         where ps.lot_id = new.lot_id
           and ps.country = 'CO'
           and ps.currency = 'COP'
    ) then
        raise exception 'FiscalUnavailableError';
    end if;
    return new;
end;
$$;

revoke all on function public.trg_fiscal_settings_region() from public, anon, authenticated;

drop trigger if exists trg_fiscal_settings_region on public.fiscal_settings;
create trigger trg_fiscal_settings_region
    before insert or update on public.fiscal_settings
    for each row execute function public.trg_fiscal_settings_region();
