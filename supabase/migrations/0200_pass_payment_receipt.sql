-- The printable receipt of a monthly pass payment.
--
-- The app has most of it when it collects, but not later, and never these:
--   * who registered it, and the date in the lot's time zone (the app has no
--     time zone database);
--   * whether an online payment was voided by the gateway afterwards: the void
--     is stored in `payment_intents`, the charge itself stays `paid`;
--   * the period that was paid. A manual renewal moves the dates of the same
--     pass and creates no new charge, so the current dates may be another
--     period. The audit trail keeps the row as it was.
--
-- Read-only. A pass has at most one charge (0016), so the pass finds it. Same
-- permission as collecting it: an admin of the active lot.

-- The dates of the pass when it was paid. Null when nobody can tell: the audit
-- trail is purged after 365 days (0071), so for an older payment dates that do
-- not start on the due date of the charge are not trusted.
create or replace function public.paid_pass_period(
    p_charge public.monthly_pass_payments
)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
    select jsonb_build_object('start', period.first_day, 'end', period.last_day)
      from (
        select coalesce((kept.before ->> 'start_date')::date, mp.start_date) as first_day,
               coalesce((kept.before ->> 'end_date')::date, mp.end_date) as last_day
          from public.monthly_passes mp
          left join lateral (
              select a.before
                from public.audit_log a
               where a.table_name = 'monthly_passes'
                 and a.action = 'update'
                 and a.entity_id = mp.id::text
                 and a.created_at > p_charge.paid_at
               order by a.created_at, a.id
               limit 1
          ) kept on true
         where mp.id = p_charge.monthly_pass_id
      ) period
     where p_charge.paid_at > now() - interval '365 days'
        or period.first_day = p_charge.due_date;
$$;

revoke all on function public.paid_pass_period(public.monthly_pass_payments)
    from public, anon, authenticated;
grant execute on function public.paid_pass_period(public.monthly_pass_payments)
    to service_role;

-- Null while the pass has not been paid. `paid_at_local` is a wall clock time
-- without an offset.
create or replace function public.pass_payment_receipt(p_monthly_pass_id bigint)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    lot integer;
    charge public.monthly_pass_payments%rowtype;
    period jsonb;
    voided boolean;
    tz text;
begin
    perform public.require_admin();
    lot := public.current_lot_id();
    select * into charge
      from public.monthly_pass_payments p
     where p.monthly_pass_id = p_monthly_pass_id and p.lot_id = lot;
    if not found then
        raise exception 'PaymentNotFoundError';
    end if;
    if charge.status <> 'paid' then
        return null;
    end if;

    -- Another approved payment of the same offer still covers the charge.
    voided := charge.payment_method = 'online' and coalesce((
        select bool_or(i.status = 'voided') and not bool_or(i.status = 'approved')
          from public.pass_renewal_offers o
          join public.payment_intents i on i.pass_renewal_offer_id = o.id
         where o.renewal_pass_id = charge.monthly_pass_id
           and o.lot_id = lot), false);
    period := public.paid_pass_period(charge);
    select s.business_timezone into tz
      from public.parking_settings s where s.lot_id = lot;

    return (
        select jsonb_build_object(
                   'payment_id', charge.id,
                   'plate', v.plate,
                   'amount', charge.amount,
                   'payment_method', charge.payment_method,
                   'paid_at_local', to_char(
                       charge.paid_at at time zone coalesce(tz, 'America/Bogota'),
                       'YYYY-MM-DD"T"HH24:MI:SS'),
                   'due_date', charge.due_date,
                   'period_start', period ->> 'start',
                   'period_end', period ->> 'end',
                   'registered_by', (select u.display_name from public.users u
                                      where u.id = charge.paid_by),
                   'voided', voided)
          from public.monthly_passes mp
          join public.vehicles v on v.id = mp.vehicle_id
         where mp.id = charge.monthly_pass_id
    );
end;
$$;

revoke all on function public.pass_payment_receipt(bigint) from public, anon;
grant execute on function public.pass_payment_receipt(bigint)
    to authenticated, service_role;
