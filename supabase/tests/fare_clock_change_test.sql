-- Fares around a clock change and at midnight (0205). Fixed dates, so it does
-- not depend on the hour of the run. Own transaction and fixtures.
begin;

insert into public.parking_lots (code, name) values ('CC1', 'Clock change');
insert into public.parking_settings (lot_id, name)
select id, name from public.parking_lots where code = 'CC1'
on conflict (lot_id) do nothing;
insert into public.categories (name, lot_id)
select 'cc-car', id from public.parking_lots where code = 'CC1';
insert into public.tariffs (category_id, lot_id, type, amount, start_time, end_time)
select c.id, c.lot_id, t.type, t.amount, t.from_time, t.to_time
  from public.categories c,
       (values ('hourly', 500, null, null), ('nightly', 300, '20:00', '06:00'))
           as t(type, amount, from_time, to_time)
 where c.name = 'cc-car';

create function pg_temp.zone(p_zone text) returns void language sql as $$
    update public.parking_settings
       set business_timezone = p_zone
     where lot_id = (select id from public.parking_lots where code = 'CC1')
$$;
create function pg_temp.fare(p_entry text, p_exit text) returns text
language sql as $$
    select format('%s day %s night %s', f ->> 'amount', f ->> 'day_hours', f ->> 'night_hours')
      from public.fare_breakdown(
               (select id from public.categories where name = 'cc-car'),
               p_entry::timestamptz, p_exit::timestamptz) f
$$;
create function pg_temp.eq(p_label text, p_actual text, p_expected text)
returns void language plpgsql as $$
begin
    if p_actual is distinct from p_expected then
        raise exception 'clock change: %: expected %, got %', p_label, p_expected, p_actual;
    end if;
end $$;

select pg_temp.zone('America/New_York');
-- The clock goes back: 01:50 EDT to 01:10 EST are 20 minutes.
select pg_temp.eq('a short stay is never free',
    pg_temp.fare('2026-11-01 01:50-04', '2026-11-01 01:10-05'), '300 day 0 night 1');
-- 19:00 to 07:00 are 13 hours that night: 2 of day and 11 of night.
select pg_temp.eq('the repeated hour is a night hour',
    pg_temp.fare('2026-10-31 19:00-04', '2026-11-01 07:00-05'), '4300 day 2 night 11');
-- The clock goes forward: 01:00 to 08:00 are 6 hours, 4 of night and 2 of day.
select pg_temp.eq('the skipped hour is not charged',
    pg_temp.fare('2026-03-08 01:00-05', '2026-03-08 08:00-04'), '2200 day 2 night 4');
select pg_temp.eq('the days after the change keep their own night',
    pg_temp.fare('2026-10-31 12:00-04', '2026-11-02 12:00-05'), '20300 day 28 night 21');

-- Without a clock change nothing moves.
select pg_temp.zone('America/Bogota');
select pg_temp.eq('one minute over midnight',
    pg_temp.fare('2026-06-01 23:30-05', '2026-06-02 00:31-05'), '600 day 0 night 2');
select pg_temp.eq('the borders of the night',
    pg_temp.fare('2026-06-01 19:00-05', '2026-06-02 07:00-05'), '4000 day 2 night 10');
select pg_temp.eq('leaving at midnight',
    pg_temp.fare('2026-06-01 22:00-05', '2026-06-02 00:00-05'), '600 day 0 night 2');

rollback;
