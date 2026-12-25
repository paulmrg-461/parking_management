#!/bin/sh
# Races of check_in, check_out and revoke_merchant_validation (0180), of the
# withdrawals (0191), of the back-dated exit notice (0193), of the last admin
# (0195, 0202), of reservations, waitlist and merchant limits (0196) and of the
# turn of a car that enters (0202), each with two real connections. The first one keeps its transaction open until the
# second is blocked on a lock, so the order is fixed and nothing depends on
# timing. Commits its fixtures: run it last, on the throwaway test database.
set -eu

PSQL="psql -v ON_ERROR_STOP=1 -X -q -At"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
FAILED=0

$PSQL >/dev/null <<'SQL'
insert into auth.users (id, email, raw_app_meta_data) values
    ('00000000-0000-0000-0000-0000000000c1', 'race@parking.local', '{"role": "operator"}');
insert into public.parking_lots (code, name) values ('RACE', 'Races');
insert into public.parking_settings (lot_id, name)
select id, 'Races' from public.parking_lots where code = 'RACE' on conflict (lot_id) do nothing;
insert into public.lot_members (lot_id, user_id, role)
select l.id, u.id, 'admin' from public.parking_lots l, public.users u
 where l.code = 'RACE' and u.auth_user_id = '00000000-0000-0000-0000-0000000000c1';
insert into public.categories (name, lot_id) select 'car', id from public.parking_lots where code = 'RACE';
insert into public.tariffs (category_id, lot_id, type, amount)
select c.id, c.lot_id, 'hourly', 5000 from public.categories c
  join public.parking_lots l on l.id = c.lot_id where l.code = 'RACE';
insert into public.merchants (lot_id, name, benefit_kind, benefit_value)
select id, 'Race shop', 'percentage', 50 from public.parking_lots where code = 'RACE';
SQL

LOT=$($PSQL -c "select id from public.parking_lots where code = 'RACE'")
CATEGORY=$($PSQL -c "select id from public.categories where lot_id = $LOT")
MERCHANT=$($PSQL -c "select id from public.merchants where lot_id = $LOT")
LOGIN="set request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
set request.headers = '{\"x-lot-id\":\"$LOT\"}';"

# wait_until <condition on pg_stat_activity a>
wait_until() {
  echo "do \$\$ begin
    for i in 1..400 loop
        perform pg_stat_clear_snapshot();
        if exists (select 1 from pg_stat_activity a where $1) then return; end if;
        perform pg_sleep(0.05);
    end loop;
    raise exception 'race: the other session never got there';
end \$\$;"
}

# race <first statement> <second statement> [<first, once the second waits>]:
# outputs in $WORK/first, $WORK/second
race() {
  printf '%s\n' "$LOGIN" "begin;" "$1;" "set application_name = 'race_first_done';" \
    "$(wait_until "a.application_name = 'race_second' and a.wait_event_type = 'Lock'")" \
    "${3:-select};" "commit;" | $PSQL >"$WORK/first" 2>&1 &
  printf '%s\n' "$LOGIN" "$(wait_until "a.application_name = 'race_first_done'")" \
    "set application_name = 'race_second';" "$2;" | $PSQL >"$WORK/second" 2>&1 || true
  wait $! || { echo "FAIL first session:"; cat "$WORK/first"; FAILED=1; }
}

expect() {
  if [ "$2" = "$3" ]; then echo "  ok: $1"; else
    echo "  FAIL: $1"; echo "    expected: $3"; echo "    got:      $2"; FAILED=1
  fi
}

# stay <plate>: an open car, 2 billable hours = 10000, with a 50 % validation
stay() {
  $PSQL -c "$LOGIN" -c "select (public.check_in('$1', $CATEGORY,
      p_client_entry_time => now() - interval '90 minutes') ->> 'id')::integer" \
    -c "select public.add_merchant_validation($MERCHANT, (
      select max(id) from public.parking_sessions where lot_id = $LOT)::integer)" | head -1
}
validation() {
  $PSQL -c "select status || ' ' || coalesce(amount, 0) from public.merchant_validations where session_id = $1"
}

echo "race: the same check-in key twice"
CHECK_IN="select public.check_in('RACEIN', $CATEGORY, p_idempotency_key => 'race-in')"
race "$CHECK_IN" "$CHECK_IN"
expect "the second call gets the stored entry" "$(cat "$WORK/second")" "$(cat "$WORK/first")"

echo "race: the same check-out key twice"
S=$(stay RACEOUT)
CHECK_OUT="select public.check_out($S, p_idempotency_key => 'race-out')"
race "$CHECK_OUT" "$CHECK_OUT"
expect "the second call gets the stored receipt" "$(cat "$WORK/second")" "$(cat "$WORK/first")"

echo "race: revoke waits for a check-out"
S=$(stay RACEREV)
REVOKE="select public.revoke_merchant_validation(
  (select id from public.merchant_validations where session_id = $S), 'mistake')"
race "select public.check_out($S)" "$REVOKE"
expect "the revoke is refused" \
  "$(grep -c ValidationNotRevocableError "$WORK/second" || true)" "1"
expect "the applied benefit stays" "$(validation "$S")" "applied 5000"

echo "race: check-out waits for a revoke"
S=$(stay RACEREW)
REVOKE="select public.revoke_merchant_validation(
  (select id from public.merchant_validations where session_id = $S), 'mistake')"
race "$REVOKE" "select public.check_out($S) ->> 'amount_charged'"
expect "the revoked benefit is not applied" "$(cat "$WORK/second")" "10000"
expect "the validation stays revoked" "$(validation "$S")" "revoked 0"

echo "race: two withdrawals of the same cash"
$PSQL -c "$LOGIN" -c "select public.open_shift(10000)" >/dev/null
WITHDRAW="select public.add_cash_movement('withdrawal', 8000, 'bank') ->> 'expected_cash'"
race "$WITHDRAW" "$WITHDRAW"
expect "the first one leaves 2000" "$(tail -1 "$WORK/first")" "2000"
expect "the second one is refused" \
  "$(grep -c 'HINT: *WithdrawalExceedsCashError' "$WORK/second" || true)" "1"
expect "only one is stored" "$($PSQL -c "select count(*) from public.cash_movements m
  join public.shifts s on s.id = m.shift_id where s.lot_id = $LOT")" "1"

echo "race: a withdrawal waits for a sale"
S=$(stay RACESALE)
race "select public.check_out($S, p_discount_amount => 0) ->> 'payment_method'" \
  "select public.add_cash_movement('withdrawal', 6000, 'bank') ->> 'expected_cash'"
expect "the sale counts" "$(cat "$WORK/second")" "1000"

echo "race: two back-dated exits of one operator"
S=$(stay RACELATE1)
S2=$(stay RACELATE2)
$PSQL >/dev/null <<SQL
insert into auth.users (id, email, raw_app_meta_data) values
    ('00000000-0000-0000-0000-0000000000c2', 'race-op@parking.local', '{"role": "operator"}');
insert into public.lot_members (lot_id, user_id, role)
select $LOT, id, 'operator' from public.users where username = 'race-op';
SQL
ADMIN_LOGIN=$LOGIN
LOGIN=$(echo "$LOGIN" | sed 's/0000000000c1/0000000000c2/')
race "select public.check_out($S, now() - interval '20 minutes')" \
  "select public.check_out($S2, now() - interval '30 minutes')"
LOGIN=$ADMIN_LOGIN
expect "one notice with both" "$($PSQL -c "select string_agg((data ->> 'count') || ' ' ||
  (data ->> 'max_minutes'), ',') from public.notifications
  where type = 'exit_backdated' and lot_id = $LOT")" "2 30"

echo "race: the same desk reservation twice"
RESERVE="select public.create_reservation('RACEHOLD', $CATEGORY, now() + interval '1 hour') ->> 'plate'"
race "$RESERVE" "$RESERVE"
expect "the second one is refused" \
  "$(grep -c 'HINT: *ReservationExistsError' "$WORK/second" || true)" "1"
expect "the car holds one place" "$($PSQL -c "select count(*) from public.category_reservations
  where lot_id = $LOT and plate = 'RACEHOLD' and status = 'active'")" "1"

echo "race: two merchants validate the last allowed time"
S=$(stay RACEMAX)
MERCHANT2=$($PSQL -c "insert into public.merchants (lot_id, name, benefit_kind, benefit_value)
  values ($LOT, 'Race shop 2', 'percentage', 10) returning id")
MERCHANT3=$($PSQL -c "insert into public.merchants (lot_id, name, benefit_kind, benefit_value)
  values ($LOT, 'Race shop 3', 'percentage', 10) returning id")
$PSQL -c "update public.parking_settings set merchant_max_per_session = 2 where lot_id = $LOT"
race "select public.add_merchant_validation($MERCHANT2, $S) is not null" \
  "select public.add_merchant_validation($MERCHANT3, $S) is not null"
expect "the limit of the stay holds" "$($PSQL -c "select count(*)
  from public.merchant_validations where session_id = $S")" "2"

# offer <plate> <seconds left>: a waitlist turn with an offer
offer() {
  $PSQL -c "with hold as (
      insert into public.category_reservations (plate, category_id, reserved_until, lot_id,
        customer_name, customer_phone, source, reserved_from)
      values ('$1', $CATEGORY, now() + interval '$2 seconds', $LOT, 'Ana', '3001234567', 'waitlist',
        now() - interval '1 hour')
      returning *)
    insert into public.reservation_waitlist (lot_id, category_id, group_name, plate,
        customer_name, customer_phone, wait_until, status, offered_at, offer_until, reservation_id)
    select lot_id, category_id, 'car', plate, 'Ana', '3001234567', now() + interval '1 hour',
           'offered', now(), reserved_until, id from hold returning id"
}
turn() {
  $PSQL -c "select w.status || ' ' || r.status from public.reservation_waitlist w
    join public.category_reservations r on r.id = w.reservation_id where w.id = $1"
}

echo "race: an offer claimed in its last instant"
E=$(offer RACECLAIM 5)
race "select public.desk_claim_waitlist($E) ->> 'status'; select pg_sleep(5.2)" \
  "select public.waitlist_expire()"
expect "the confirmed offer stays" "$(turn "$E")" "claimed active"

echo "race: a customer enters while the ended offer is closed"
$PSQL -c "update public.parking_settings set reservation_grace_minutes = 15 where lot_id = $LOT"
E=$(offer RACEENTER -60)
# The lock is the first one that check_in takes.
race "select pg_advisory_xact_lock(hashtext('group:$LOT:car'))" \
  "select public.waitlist_expire() is not null" \
  "select public.check_in('RACEENTER', $CATEGORY) ->> 'status'"
expect "no deadlock" "$(cat "$WORK/first" "$WORK/second" | grep -c deadlock || true)" "0"
expect "the turn is served" "$(turn "$E")" "claimed used"

echo "race: the last two admins of a lot demoted at once"
$PSQL >/dev/null <<SQL
insert into auth.users (id, email, raw_app_meta_data) values
    ('00000000-0000-0000-0000-0000000000c3', 'race-owner@parking.local',
     '{"role": "admin", "platform_admin": true}');
insert into public.parking_lots (code, name) values ('RACE2', 'Races 2');
insert into public.lot_members (lot_id, user_id, role)
select l.id, u.id, 'admin' from public.parking_lots l, public.users u
 where l.code = 'RACE2' and u.username in ('race', 'race-op');
SQL
LOGIN=$(echo "$LOGIN" | sed 's/0000000000c1/0000000000c3/')
demote() {
  echo "select public.set_lot_member((select id from public.users where username = '$1'),
    (select id from public.parking_lots where code = 'RACE2'), 'operator') is not null"
}
race "$(demote race)" "$(demote race-op)"
LOGIN=$ADMIN_LOGIN
expect "the second one is refused" "$(grep -c LastAdminError "$WORK/second" || true)" "1"

echo "race: the last two admins of a lot deactivated at once"
$PSQL >/dev/null <<SQL
update public.lot_members set role = 'admin'
 where lot_id = (select id from public.parking_lots where code = 'RACE2');
-- Only RACE2 is at stake: the first lot has another admin.
insert into public.lot_members (lot_id, user_id, role)
select $LOT, id, 'admin' from public.users where username = 'race-owner'
on conflict (user_id, lot_id) do update set role = 'admin';
SQL
off() {
  echo "select public.admin_update_user(
    (select id from public.users where username = '$1'), null, false, null, null) is not null"
}
race "$(off race)" "$(off race-op)"
expect "the second one is refused" "$(grep -c LastAdminError "$WORK/second" || true)" "1"
expect "the lot keeps an active admin" "$($PSQL -c "select string_agg(u.username, ',')
  from public.lot_members lm join public.users u on u.id = lm.user_id and u.is_active
  join public.parking_lots l on l.id = lm.lot_id where l.code = 'RACE2' and lm.role = 'admin'")" "race-op"
$PSQL -c "update public.users set is_active = true where username = 'race'"

echo "race: one admin demoted in the lot, the other deactivated"
OWNER_LOGIN=$(echo "$ADMIN_LOGIN" | sed 's/0000000000c1/0000000000c3/')
LOGIN=$OWNER_LOGIN
race "$(demote race)" "$(off race-op)"
LOGIN=$ADMIN_LOGIN
expect "the second one is refused" "$(grep -c LastAdminError "$WORK/second" || true)" "1"

# waiting <plate> <group>: a waitlist turn without an offer
waiting() {
  $PSQL -c "insert into public.reservation_waitlist (lot_id, category_id, group_name, plate,
      customer_name, customer_phone, wait_until)
    select $LOT, id, '$2', '$1', 'Ana', '3001234567', now() + interval '1 hour'
      from public.categories where lot_id = $LOT and name = '$2' returning id"
}
$PSQL >/dev/null <<SQL
insert into public.categories (name, lot_id) values ('moto', $LOT);
insert into public.tariffs (category_id, lot_id, type, amount)
select id, lot_id, 'hourly', 2000 from public.categories where lot_id = $LOT and name = 'moto';
update public.parking_settings set waitlist_enabled = true where lot_id = $LOT;
SQL

echo "race: a car enters while the job offers it a place"
E=$(waiting RACEJOB car)
race "select public.waitlist_dispatch_all() is not null" \
  "select public.check_in('RACEJOB', $CATEGORY) ->> 'status'"
expect "it enters with the offer" "$(cat "$WORK/second") $(turn "$E")" "open claimed used"

# The customer claims (turn, then hold) while check_in has the hold. If the
# check-in waited for the turn, this would be a deadlock.
echo "race: a car enters while its offer is being claimed"
E=$(offer RACEBOTH 600)
DONE="a.application_name = 'race_second' and (a.wait_event_type = 'Lock' or a.state = 'idle in transaction')"
printf '%s\n' "$LOGIN" "begin;" \
  "select 1 from public.reservation_waitlist where id = $E for update;" \
  "set application_name = 'race_first_done';" "$(wait_until "$DONE")" \
  "select public.desk_claim_waitlist($E) ->> 'status';" "commit;" | $PSQL >"$WORK/first" 2>&1 &
{ printf '%s\n' "$LOGIN" "$(wait_until "a.application_name = 'race_first_done'")" \
    "set application_name = 'race_second';" "begin;" \
    "select public.check_in('RACEBOTH', $CATEGORY) ->> 'status';"
  sleep 3; echo "commit;"; } | $PSQL >"$WORK/second" 2>&1 || true
wait $! || true
expect "no deadlock" "$(cat "$WORK/first" "$WORK/second" | grep -c deadlock || true)" "0"
expect "the car is in" "$(cat "$WORK/second")" "open"
expect "the claim is too late" "$(grep -c OfferNoLongerAvailableError "$WORK/first" || true)" "1"
$PSQL -c "select public.waitlist_expire()" >/dev/null
expect "the job closes the turn" "$(turn "$E")" "claimed used"

echo "race: a car enters while the job offers it a place as a motorcycle"
E=$(waiting RACEOTHER moto)
race "select public.waitlist_dispatch_all() is not null" \
  "select public.check_in('RACEOTHER', $CATEGORY) ->> 'status'; begin;
   select pg_advisory_xact_lock(hashtext('group:$LOT:moto')); commit"
expect "it does not wait for the turn" "$(head -1 "$WORK/second")" "open"
expect "the offer is made" "$(turn "$E")" "offered active"
$PSQL -c "select public.waitlist_expire()" >/dev/null
expect "the job frees the place" "$(turn "$E")" "claimed used"

exit "$FAILED"
