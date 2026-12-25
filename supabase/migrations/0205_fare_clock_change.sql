-- Fares of a stay that includes a clock change (daylight saving time).
--
-- `fare_breakdown` measured the stay with the wall clock of the lot. When the
-- clock goes back, the exit can read earlier than the entry: 20 minutes from
-- 01:50 to 01:10 were 0 days and cost 0. A longer stay split its hours between
-- day and night with one hour too many or too few on that date.
--
-- Now every border (midnight, start and end of the night tariff) is an instant
-- of the lot's time zone. A stay without a clock change costs the same as
-- before: Colombia and Brazil have none, the United States have two a year.
--
-- Data: none; closed stays keep their amount. Locks: none on tables, only the
-- function is replaced. Body: 0072. Same signature and grants.

CREATE OR REPLACE FUNCTION public.fare_breakdown(p_category_id integer, p_entry_time timestamp with time zone, p_exit_time timestamp with time zone, p_has_pass boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
    tz text;
    lot integer;
    day_cursor date;
    last_day date;
    day_start timestamptz;
    day_end timestamptz;
    seg_start timestamptz;
    seg_end timestamptz;
    hourly_amount integer;
    daily_amount integer;
    nightly_amount integer;
    night_start time;
    night_end time;
    win_start timestamptz;
    win_end timestamptz;
    night_secs numeric;
    day_secs numeric;
    bucket_secs numeric[] := '{}';
    allocated integer[];
    billable_hours integer;
    idx integer;
    day_charge bigint;
    day_hours integer := 0;
    night_hours integer := 0;
    days_charged integer := 0;
    cap_applied boolean := false;
    total bigint := 0;
begin
    if p_exit_time <= p_entry_time then
        raise exception 'InvalidBillingPeriodError';
    end if;

    if p_has_pass then
        return jsonb_build_object(
            'amount', 0,
            'hourly_rate', null,
            'nightly_rate', null,
            'daily_rate', null,
            'day_hours', 0,
            'night_hours', 0,
            'days', 0,
            'daily_cap_applied', false,
            'elapsed_seconds', extract(epoch from p_exit_time - p_entry_time)::integer
        );
    end if;

    select c.lot_id, coalesce(ps.business_timezone, 'America/Bogota')
      into lot, tz
      from public.categories c
      left join public.parking_settings ps on ps.lot_id = c.lot_id
     where c.id = p_category_id;
    tz := coalesce(tz, 'America/Bogota');

    select t.amount into hourly_amount
      from public.tariffs t
     where t.category_id = p_category_id and t.lot_id = lot
       and t.type = 'hourly' and t.active
     order by t.id limit 1;
    if hourly_amount is null then
        raise exception 'MissingHourlyTariffError';
    end if;

    select t.amount into daily_amount
      from public.tariffs t
     where t.category_id = p_category_id and t.lot_id = lot
       and t.type = 'daily' and t.active
     order by t.id limit 1;

    select t.amount, t.start_time::time, t.end_time::time
      into nightly_amount, night_start, night_end
      from public.tariffs t
     where t.category_id = p_category_id and t.lot_id = lot
       and t.type = 'nightly' and t.active
     order by t.id limit 1;

    -- Seconds per (calendar day, day|night) bucket; two buckets per day.
    -- Every border is an instant, not a wall clock time: on the night of a clock
    -- change the wall clock skips an hour or repeats one.
    day_cursor := (p_entry_time at time zone tz)::date;
    last_day := ((p_exit_time - interval '1 microsecond') at time zone tz)::date;

    while day_cursor <= last_day loop
        day_start := day_cursor::timestamp at time zone tz;
        day_end := (day_cursor + 1)::timestamp at time zone tz;
        seg_start := greatest(p_entry_time, day_start);
        seg_end := least(p_exit_time, day_end);

        if seg_end > seg_start then
            night_secs := 0;
            if nightly_amount is not null and night_start is not null and night_end is not null then
                win_start := (day_cursor + night_start) at time zone tz;
                win_end := (day_cursor + night_end) at time zone tz;
                if night_start < night_end then
                    night_secs := night_secs + greatest(
                        0,
                        extract(epoch from least(seg_end, win_end) - greatest(seg_start, win_start))
                    );
                else
                    night_secs := night_secs + greatest(
                        0,
                        extract(epoch from least(seg_end, win_end) - greatest(seg_start, day_start))
                    );
                    night_secs := night_secs + greatest(
                        0,
                        extract(epoch from least(seg_end, day_end) - greatest(seg_start, win_start))
                    );
                end if;
            end if;

            day_secs := extract(epoch from seg_end - seg_start) - night_secs;
            bucket_secs := bucket_secs || array[day_secs, night_secs];
            days_charged := days_charged + 1;
        end if;

        day_cursor := day_cursor + 1;
    end loop;

    -- Hours are rounded up once for the whole stay, never per segment.
    billable_hours := ceil(extract(epoch from p_exit_time - p_entry_time) / 3600.0)::integer;
    allocated := public.allocate_billable_hours(bucket_secs, billable_hours);

    for idx in 1 .. days_charged loop
        day_hours := day_hours + allocated[2 * idx - 1];
        night_hours := night_hours + allocated[2 * idx];
        day_charge :=
            allocated[2 * idx - 1]::bigint * greatest(hourly_amount, 0)
            + allocated[2 * idx]::bigint * greatest(coalesce(nightly_amount, 0), 0);
        if daily_amount is not null and day_charge > greatest(daily_amount, 0) then
            day_charge := greatest(daily_amount, 0);
            cap_applied := true;
        end if;
        total := total + day_charge;
    end loop;

    return jsonb_build_object(
        'amount', greatest(total, 0),
        'hourly_rate', hourly_amount,
        'nightly_rate', nightly_amount,
        'daily_rate', daily_amount,
        'day_hours', day_hours,
        'night_hours', night_hours,
        'days', days_charged,
        'daily_cap_applied', cap_applied,
        'elapsed_seconds', extract(epoch from p_exit_time - p_entry_time)::integer
    );
end;
$function$;
