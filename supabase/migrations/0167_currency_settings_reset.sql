-- A currency change resets every money threshold of the lot.
--
-- 0161 resets `parking_settings.lost_ticket_fee` and
-- `online_payment_min_amount` when the currency changes (only possible while
-- the lot has no monetary history). The admin-only `anomaly_settings` table
-- was missed: 5 000 minor units mean COP $5.000, but USD $50.00 or BRL
-- R$50,00, so a COP lot that switched to USD kept a threshold fifty times too
-- high and the cash-shortage rule went silent.
--
-- `shortage_min_amount` and `adjustment_min_amount` are the only money columns
-- in a lot-scoped settings table (forecast_settings holds days/percentages,
-- fiscal_settings has no amounts, lpr/bay settings hold seconds and raw sensor
-- units). Tariffs and categories are money data, but `lot_money_history`
-- already locks the currency while any exist.

create or replace function public.reset_currency_anomaly_settings()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
    shortage integer := case new.currency
        when 'COP' then 5000
        when 'BRL' then 2500
        else 500
    end;
    adjustment integer := case new.currency
        when 'COP' then 1000
        when 'BRL' then 500
        else 100
    end;
begin
    insert into public.anomaly_settings (
        lot_id, shortage_min_amount, adjustment_min_amount
    ) values (
        new.lot_id, shortage, adjustment
    )
    on conflict (lot_id) do update
        set shortage_min_amount = excluded.shortage_min_amount,
            adjustment_min_amount = excluded.adjustment_min_amount;
    return null;
end;
$$;

revoke all on function public.reset_currency_anomaly_settings()
    from public, anon, authenticated;

drop trigger if exists trg_parking_settings_currency_reset
    on public.parking_settings;
create trigger trg_parking_settings_currency_reset
    after update of currency on public.parking_settings
    for each row
    when (new.currency is distinct from old.currency)
    execute function public.reset_currency_anomaly_settings();
