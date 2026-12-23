-- Price estimate for the public booking form (SEC-09).
--
-- `public_availability` shows the hourly price, but not what a stay costs once
-- night and daily tariffs apply. This prices a stay that starts now with the
-- functions the desk uses: `fare_breakdown`, then the dynamic-pricing lock a
-- public hold would get right now (`lock_reservation_price`). Informational:
-- nothing is stored.
--
-- Returns null when the category has no hourly tariff (there is nothing to
-- estimate). Raises `LotNotFoundError` (unknown or inactive lot),
-- `CategoryNotFoundError` (category of another lot) and `InvalidDurationError`
-- (outside 1..1440 minutes, the longest public hold).

create or replace function public.public_booking_estimate(
    p_lot_id integer,
    p_category_id integer,
    p_minutes integer
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
    base integer;
begin
    if p_minutes is null or p_minutes not between 1 and 1440 then
        raise exception 'InvalidDurationError';
    end if;
    if not exists (
        select 1 from public.parking_lots l where l.id = p_lot_id and l.active
    ) then
        raise exception 'LotNotFoundError';
    end if;
    if not exists (
        select 1 from public.categories c
         where c.id = p_category_id and c.lot_id = p_lot_id
    ) then
        raise exception 'CategoryNotFoundError';
    end if;
    if not exists (
        select 1 from public.tariffs t
         where t.category_id = p_category_id and t.lot_id = p_lot_id
           and t.type = 'hourly' and t.active
    ) then
        return null;
    end if;

    base := (public.fare_breakdown(
        p_category_id, now(), now() + p_minutes * interval '1 minute', false
    ) ->> 'amount')::integer;

    return jsonb_build_object(
        'minutes', p_minutes,
        'amount', coalesce(public.pricing_apply(
            public.pricing_lock_for(p_lot_id, p_category_id, now(), true), base
        ), base),
        'currency', coalesce(
            (select ps.currency from public.parking_settings ps where ps.lot_id = p_lot_id),
            'COP')
    );
end;
$$;

revoke all on function public.public_booking_estimate(integer, integer, integer)
    from public;
grant execute on function public.public_booking_estimate(integer, integer, integer)
    to anon, authenticated;
