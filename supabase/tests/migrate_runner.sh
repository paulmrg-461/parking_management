#!/bin/sh
# Tests supabase/migrate.sh with small made-up migrations: a normal run, a
# second run, a migration that fails half way, two runs at the same time and a
# database that never answers.
#
#   sh supabase/tests/migrate_runner.sh
#   MIGRATE_SH=/path/to/other/migrate.sh sh supabase/tests/migrate_runner.sh
#
# Needs Docker. Uses its own throwaway container, never the dev stack.
set -eu

cd "$(dirname "$0")/.."
RUNNER=${MIGRATE_SH:-$PWD/migrate.sh}
image=$(sed -n 's|^ *image: \(supabase/postgres:.*\)|\1|p' docker-compose.yml | head -1)
name="pm-migrate-$$"
work=$(mktemp -d)
failed=0
trap 'docker rm -f "$name" >/dev/null 2>&1 || true; rm -rf "$work"' EXIT
trap 'exit 1' INT TERM

mkdir "$work/m"
chmod 755 "$work" "$work/m"
cp "$RUNNER" "$work/migrate.sh"
docker run -d --name "$name" -e POSTGRES_DB=parking -e POSTGRES_USER=supabase_admin \
  -e POSTGRES_PASSWORD=x -v "$work/m:/migrations:ro" \
  -v "$work/migrate.sh:/migrate.sh:ro" "$image" >/dev/null

sql() { docker exec "$name" psql -X -At -U supabase_admin -d parking -c "$1"; }
# The image restarts Postgres during init: wait for a stable run of answers.
ok=0
for _ in $(seq 1 120); do
  if sql 'select 1' >/dev/null 2>&1; then ok=$((ok + 1)); else ok=0; fi
  [ "$ok" -ge 4 ] && break
  sleep 1
done
[ "$ok" -ge 4 ] || { echo "database never became ready" >&2; exit 3; }

migrate() {
  docker exec -e PGHOST=/var/run/postgresql "$name" sh /migrate.sh
}
check() { # LABEL ACTUAL EXPECTED
  if [ "$2" = "$3" ]; then echo "ok   $1"; else
    echo "FAIL $1: got '$2', expected '$3'" >&2; failed=1; fi
}
applied() { sql "select coalesce(string_agg(name, ' ' order by name), '') from public.schema_migrations"; }
member() {
  sql "select count(*) from pg_auth_members
        where member = 'postgres'::regrole and roleid = 'supabase_admin'::regrole"
}

echo "create table public.one (id int);" >"$work/m/0001_one.sql"
code=0; migrate >"$work/log" 2>&1 || code=$?
check "first run" "$code $(applied)" "0 0001_one.sql"
code=0; migrate >"$work/log" 2>&1 || code=$?
check "second run changes nothing" "$code $(applied)" "0 0001_one.sql"

cat >"$work/m/0002_half.sql" <<'SQL'
create table public.half (id int);
insert into public.half values (1);
select 1 / 0;
SQL
echo "create table public.three (id int);" >"$work/m/0003_three.sql"
code=0; migrate >"$work/log" 2>&1 || code=$?
check "a failing migration fails the run" "$([ "$code" -ne 0 ] && echo yes)" yes
check "and leaves nothing behind" \
  "$(applied) $(sql "select to_regclass('public.half') is null and to_regclass('public.three') is null")" \
  "0001_one.sql t"
check "and gives the admin role back" "$(member)" 0
check "and names the file" "$(grep -c 'FAILED.*0002_half.sql' "$work/log")" 1
echo "create table public.half (id int);" >"$work/m/0002_half.sql"
code=0; migrate >"$work/log" 2>&1 || code=$?
check "a new run continues" "$code $(applied)" "0 0001_one.sql 0002_half.sql 0003_three.sql"

for n in 4 5 6 7; do
  echo "create table public.t$n (id int); select pg_sleep(0.5);" >"$work/m/000${n}_t.sql"
done
a=0; b=0
migrate >"$work/a" 2>&1 & first=$!
migrate >"$work/b" 2>&1 & second=$!
wait "$first" || a=$?
wait "$second" || b=$?
check "two runs at once both succeed" "$a $b" "0 0"
[ "$a $b" = "0 0" ] || grep -h ERROR "$work/a" "$work/b" >&2 || true
check "each file applied once" "$(sql 'select count(*) from public.schema_migrations')" 7
check "the admin role is given back" "$(member)" 0

# A session that holds a lock must not block the site for ever.
echo "alter table public.one add column x int;" >"$work/m/0008_lock.sql"
docker exec "$name" psql -X -q -U supabase_admin -d parking \
  -c "begin; lock table public.one; select pg_sleep(20)" >/dev/null 2>&1 & holder=$!
sleep 1
code=0
docker exec -e PGHOST=/var/run/postgresql -e MIGRATE_LOCK_TIMEOUT=2s "$name" \
  timeout 15 sh /migrate.sh >"$work/log" 2>&1 || code=$?
check "a busy table stops the run" "$([ "$code" -ne 0 ] && [ "$code" -lt 124 ] && echo yes)" yes
kill "$holder" 2>/dev/null || true
sql "select pg_terminate_backend(pid) from pg_stat_activity where query like 'begin; lock%'" >/dev/null

code=0
docker exec -e PGHOST=127.0.0.1 -e PGPORT=1 -e MIGRATE_WAIT_SECONDS=2 "$name" \
  timeout 15 sh /migrate.sh >"$work/log" 2>&1 || code=$?
check "an unreachable database ends with an error" "$code" 1

[ "$failed" = 0 ] || exit 1
echo "migrate runner OK"
