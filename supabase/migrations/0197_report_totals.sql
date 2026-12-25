-- Two figures of the reports that did not agree with the money.
--
-- * `dashboard_today.cash_revenue` added the whole amount of a stay closed in
--   cash, also the part paid online before. `shift_totals` and
--   `report_revenue` take it out; now the home card does too.
-- * `report_pricing_impact` compared each exit with the tariffs of today: a new
--   tariff rewrote the past, a category without an hourly tariff made the
--   report fail, and it priced every stay twice (a year of 50000 stays took 20
--   seconds, more than the 15 that the API allows). The difference is now
--   stored at the exit in `parking_sessions.pricing_delta`, with the tariffs of
--   that moment. Exits before this migration have no value: the base comes from
--   their own locked rule and gross amount (`pricing_base_of`), exact up to the
--   rounding of the rule.
--
-- Data: no row is rewritten. Locks: ADD COLUMN and CREATE TRIGGER take
-- parking_sessions exclusively for an instant (no default, no rewrite).
-- Bodies: 0038 and 0178. Same signatures, keys and grants.

set local lock_timeout = '10s';

alter table public.parking_sessions add column if not exists pricing_delta integer;
comment on column public.parking_sessions.pricing_delta is
    'Gross amount minus the plain tariff at the exit, for a stay with a pricing '
    'lock. Null: no lock, lost ticket, pass, or an exit before 0197.';

-- The plain amount that a locked rule turned into `p_gross`. Each candidate
-- undoes one branch of `pricing_apply_detail` (rule, floor, ceiling).
create or replace function public.pricing_base_of(p_lock jsonb, p_gross integer)
returns integer
language sql
immutable
set search_path = public
as $$
    select coalesce((
        select c.base
          from (
              select 1 as preference,
                     round((p_gross - coalesce((p_lock ->> 'surcharge_amount')::numeric, 0))
                           * 10000 / nullif((p_lock ->> 'multiplier_bps')::numeric, 0)
                     )::integer as base
              union all
              select 2, round(p_gross * 10000
                              / nullif((p_lock ->> 'ceiling_bps')::numeric, 0))::integer
              union all
              select 3, round(p_gross * 10000
                              / nullif((p_lock ->> 'floor_bps')::numeric, 0))::integer
          ) c
         where c.base > 0
         order by abs((public.pricing_apply_detail(p_lock, c.base) ->> 'amount')::bigint
                      - p_gross), c.preference
         limit 1
    ), p_gross)
$$;

revoke all on function public.pricing_base_of(jsonb, integer)
    from public, anon, authenticated;
grant execute on function public.pricing_base_of(jsonb, integer) to service_role;

create or replace function public.store_pricing_delta()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
    begin
        new.pricing_delta := new.gross_amount - (public.fare_breakdown(
            new.category_id, new.entry_time, new.exit_time, false
        ) ->> 'amount')::integer;
    exception when others then
        -- A figure of a report never stops a vehicle from leaving.
        new.pricing_delta := null;
    end;
    return new;
end;
$$;

revoke all on function public.store_pricing_delta() from public, anon, authenticated;

drop trigger if exists trg_store_pricing_delta on public.parking_sessions;
create trigger trg_store_pricing_delta
    before update of status on public.parking_sessions
    for each row
    when (old.status = 'open' and new.status = 'closed'
          and new.pricing_lock is not null
          and new.gross_amount is not null
          and not new.lost_ticket
          and new.payment_method is distinct from 'monthly_pass')
    execute function public.store_pricing_delta();

create or replace function public.dashboard_today()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    actor integer := public.require_app_user();
    lot integer := public.current_lot_id();
    tz text;
    window_start timestamptz;
    window_end timestamptz;
    revenue bigint;
    cash_revenue bigint;
    pass_revenue bigint;
    entries bigint;
    exits bigint;
    open_now bigint;
begin
    select coalesce(business_timezone, 'America/Bogota') into tz
      from public.parking_settings
     where lot_id = lot;
    tz := coalesce(tz, 'America/Bogota');
    window_start := date_trunc('day', now() at time zone tz) at time zone tz;
    -- A calendar day, not 24 hours: they differ when the clocks change.
    window_end := (date_trunc('day', now() at time zone tz) + interval '1 day') at time zone tz;

    select coalesce(sum(s.amount_charged), 0),
           coalesce(sum(s.amount_charged - s.online_paid_amount)
                    filter (where s.payment_method = 'cash'), 0),
           count(*)
      into revenue, cash_revenue, exits
      from public.parking_sessions s
     where s.lot_id = lot
       and s.status = 'closed'
       and s.exit_time >= window_start
       and s.exit_time < window_end;

    select count(*) into entries
      from public.parking_sessions s
     where s.lot_id = lot
       and s.entry_time >= window_start
       and s.entry_time < window_end;

    select count(*) into open_now
      from public.parking_sessions s
     where s.lot_id = lot and s.status = 'open';

    select coalesce(sum(p.amount), 0) into pass_revenue
      from public.monthly_pass_payments p
     where p.lot_id = lot
       and p.status = 'paid'
       and p.paid_at >= window_start
       and p.paid_at < window_end;

    return jsonb_build_object(
        'lot_id', lot,
        'revenue', revenue,
        'cash_revenue', cash_revenue,
        'pass_revenue', pass_revenue,
        'entries', entries,
        'exits', exits,
        'open_now', open_now
    );
end;
$$;

revoke all on function public.dashboard_today() from public, anon;
grant execute on function public.dashboard_today() to authenticated, service_role;

CREATE OR REPLACE FUNCTION public.report_pricing_impact(p_start_date date, p_end_date date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
    lot integer := public.current_lot_id();
    tz text;
    window_start timestamptz;
    window_end timestamptz;
    locked integer;
    surcharged integer;
    discounted integer;
    extra bigint;
    given_discount bigint;
    by_rule jsonb;
begin
    perform public.require_admin();
    if p_start_date is null or p_end_date is null or p_start_date > p_end_date then
        raise exception 'InvalidReportRangeError';
    end if;

    select coalesce(business_timezone, 'America/Bogota') into tz
      from public.parking_settings where lot_id = lot;
    tz := coalesce(tz, 'America/Bogota');
    window_start := p_start_date::timestamp at time zone tz;
    window_end := (p_end_date + 1)::timestamp at time zone tz;

    with rows as materialized (
        select (s.pricing_lock ->> 'rule_id')::integer as rule_id,
               s.pricing_lock ->> 'rule_name' as rule_name,
               coalesce(
                   s.pricing_delta,
                   s.gross_amount - public.pricing_base_of(s.pricing_lock, s.gross_amount)
               ) as delta
          from public.parking_sessions s
         where s.lot_id = lot
           and s.status = 'closed'
           and s.pricing_lock is not null
           and not coalesce(s.lost_ticket, false)
           and s.payment_method is distinct from 'monthly_pass'
           and s.gross_amount is not null
           and s.exit_time >= window_start
           and s.exit_time < window_end
    ), per_rule as (
        select rule_id, rule_name, count(*) as sessions,
               coalesce(sum(delta), 0) as delta
          from rows
         group by 1, 2
    )
    select count(*),
           count(*) filter (where delta > 0),
           count(*) filter (where delta < 0),
           coalesce(sum(delta) filter (where delta > 0), 0),
           coalesce(-sum(delta) filter (where delta < 0), 0),
           (select coalesce(jsonb_agg(jsonb_build_object(
                       'rule_id', coalesce(p.rule_id, -1),
                       'name', p.rule_name,
                       'sessions', p.sessions,
                       'delta', p.delta
                   ) order by p.sessions desc), '[]'::jsonb)
              from per_rule p)
      into locked, surcharged, discounted, extra, given_discount, by_rule
      from rows;

    return jsonb_build_object(
        'from', p_start_date,
        'to', p_end_date,
        'locked_sessions', locked,
        'surcharged_sessions', surcharged,
        'discounted_sessions', discounted,
        'extra_revenue', extra,
        'discount_given', given_discount,
        'net_delta', extra - given_discount,
        'by_rule', by_rule
    );
end;
$function$;
revoke all on function public.report_pricing_impact(date, date) from public, anon;
grant execute on function public.report_pricing_impact(date, date)
    to authenticated, service_role;
