#!/bin/sh
# The upgrade to 0178 over a database that already has stays: applies 0177 and
# earlier to a second, throwaway database, adds sessions, then the rest.
set -eu

cd "$(dirname "$0")/.."
DB="upgrade_$$"
SOURCE_DB=${PGDATABASE:-parking}
psql -X -q -d "$SOURCE_DB" -c "create database $DB"
trap 'psql -X -q -d "$SOURCE_DB" -c "drop database if exists $DB"' EXIT
PSQL="psql -v ON_ERROR_STOP=1 -X -q -At -d $DB"
LOG=$(mktemp)

$PSQL -f tests/bootstrap.sql >"$LOG" 2>&1 || { cat "$LOG"; exit 1; }
STAGE=before
for file in migrations/*.sql; do
  case "$file" in migrations/0178_*)
    STAGE=after
    $PSQL <<'SQL'
insert into auth.users (id, email, raw_app_meta_data) values
    ('00000000-0000-0000-0000-0000000000e1', 'up@parking.local', '{"role": "operator"}');
insert into public.parking_lots (code, name) values ('UPA', 'A'), ('UPB', 'B');
insert into public.parking_settings (lot_id, name)
select id, name from public.parking_lots where code like 'UP_' on conflict (lot_id) do nothing;
insert into public.lot_members (lot_id, user_id, role)
select l.id, u.id, 'admin' from public.parking_lots l, public.users u
 where l.code = 'UPA' and u.auth_user_id = '00000000-0000-0000-0000-0000000000e1';
-- In lot A: `car` has a tariff, `moto` only an inactive one, `bus` none and
-- there is no `bici`. Lot B prices everything but `bus`.
insert into public.categories (name, lot_id)
select n, l.id from public.parking_lots l, unnest(array['car', 'moto', 'bus', 'bici']) n
 where l.code = 'UPB' or (l.code = 'UPA' and n <> 'bici');
insert into public.tariffs (category_id, lot_id, type, amount, active)
select c.id, c.lot_id, 'hourly',
       case l.code when 'UPA' then 5000 else 9000 end,
       not (l.code = 'UPA' and c.name = 'moto')
  from public.categories c join public.parking_lots l on l.id = c.lot_id
 where l.code like 'UP_' and c.name <> 'bus';
-- Plate: <category of lot B>-<open|closed>, parked in lot A for 90 minutes.
insert into public.vehicles (plate, category_id)
select upper(c.name) || '-' || s, c.id
  from public.categories c join public.parking_lots l on l.id = c.lot_id,
       unnest(array['OPEN', 'CLOSED']) s
 where l.code = 'UPB';
insert into public.parking_sessions (
    vehicle_id, operator_id, lot_id, status, entry_time, exit_time, amount_charged, payment_method
)
select v.id, u.id, l.id, lower(split_part(v.plate, '-', 2)), now() - interval '90 minutes',
       case when v.plate like '%CLOSED' then now() end,
       case when v.plate like '%CLOSED' then 18000 end,
       case when v.plate like '%CLOSED' then 'cash' end
  from public.vehicles v, public.users u, public.parking_lots l
 where l.code = 'UPA' and u.auth_user_id = '00000000-0000-0000-0000-0000000000e1'
   and v.plate ~ '-(OPEN|CLOSED)$';
SQL
    ;;
  esac
  $PSQL -1 -f "$file" >"$LOG" 2>&1 || { cat "$LOG"; exit 1; }
  if [ "$STAGE" = after ]; then grep "NOTICE:.*session" "$LOG" || true; fi
done
rm -f "$LOG"

$PSQL <<'SQL'
create function pg_temp.expect(p_label text, p_actual text, p_expected text)
returns void language plpgsql as $$
begin
    if p_actual is distinct from p_expected then
        raise exception 'upgrade: %: expected %, got %', p_label, p_expected, p_actual;
    end if;
end $$;
create function pg_temp.stored(p_plate text) returns text language sql as $$
    select l.code || ' ' || c.name
      from public.parking_sessions s
      join public.vehicles v on v.id = s.vehicle_id
      join public.categories c on c.id = s.category_id
      join public.parking_lots l on l.id = c.lot_id
     where v.plate = p_plate
$$;
create function pg_temp.leave(p_plate text) returns text language plpgsql as $$
begin
    return public.check_out((
        select s.id from public.parking_sessions s
          join public.vehicles v on v.id = s.vehicle_id where v.plate = p_plate
    )) ->> 'amount_charged';
exception when others then return sqlerrm;
end $$;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000e1', false),
       set_config('request.headers', json_build_object('x-lot-id', id)::text, false)
  from public.parking_lots where code = 'UPA' \g /dev/null
do $$
declare
    result text;
begin
    -- The lot's own category when it can price the stay (2 h x 5000).
    perform pg_temp.expect('priced here', pg_temp.stored('CAR-OPEN'), 'UPA car');
    perform pg_temp.expect('priced here, charge', pg_temp.leave('CAR-OPEN'), '10000');
    -- No active tariff here: an open stay keeps today's price (2 h x 9000).
    perform pg_temp.expect('no tariff here', pg_temp.stored('MOTO-OPEN'), 'UPB moto');
    perform pg_temp.expect('no tariff here, charge', pg_temp.leave('MOTO-OPEN'), '18000');
    perform pg_temp.expect('no such name', pg_temp.stored('BICI-OPEN'), 'UPB bici');
    -- A closed stay is only a label.
    perform pg_temp.expect('closed', pg_temp.stored('MOTO-CLOSED'), 'UPA moto');
    -- No tariff anywhere: the category of the lot, which its admin can fix.
    perform pg_temp.expect('no tariff at all', pg_temp.stored('BUS-OPEN'), 'UPA bus');
    perform pg_temp.expect('no tariff at all, charge',
        pg_temp.leave('BUS-OPEN'), 'MissingHourlyTariffError');
    perform public.update_vehicle_details(
        (select id from public.vehicles where plate = 'BUS-OPEN'),
        jsonb_build_object('category_id', (
            select c.id from public.categories c join public.parking_lots l on l.id = c.lot_id
             where l.code = 'UPA' and c.name = 'car')));
    perform pg_temp.expect('corrected by the lot admin', pg_temp.leave('BUS-OPEN'), '10000');
end $$;
SQL
echo "  ok: open and closed stays keep a price they can be charged with"
