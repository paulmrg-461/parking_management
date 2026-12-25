#!/bin/sh
# Races of check_in, check_out and revoke_merchant_validation (0180), of the
# withdrawals (0191) and of the back-dated exit notice (0193), each with two real
# connections. The first one keeps its transaction open until the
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

# race <first statement> <second statement>: outputs in $WORK/first, $WORK/second
race() {
  printf '%s\n' "$LOGIN" "begin;" "$1;" "set application_name = 'race_first_done';" \
    "$(wait_until "a.application_name = 'race_second' and a.wait_event_type = 'Lock'")" \
    "commit;" | $PSQL >"$WORK/first" 2>&1 &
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

exit "$FAILED"
