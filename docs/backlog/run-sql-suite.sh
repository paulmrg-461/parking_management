#!/bin/sh
# Runs supabase/tests/run.sh in a THROWAWAY Postgres container.
# Usage (from the repo root): sh docs/backlog/run-sql-suite.sh
# The suite is single-use per database, so every run starts a new container.
set -u
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
NAME="pm-sqltest-$$"
LOG="${TMPDIR:-/tmp}/$NAME.log"
docker run -d --name "$NAME" \
  -e POSTGRES_DB=parking -e POSTGRES_USER=supabase_admin -e POSTGRES_PASSWORD=x \
  -v "$ROOT/supabase":/sb:ro \
  supabase/postgres:17.6.1.136 >/dev/null || exit 2
ok=0
for _ in $(seq 1 90); do
  if docker exec "$NAME" psql -U supabase_admin -d parking -Atc 'select 1' >/dev/null 2>&1; then
    ok=$((ok + 1)); [ "$ok" -ge 4 ] && break
  else
    ok=0
  fi
  sleep 2
done
[ "$ok" -ge 4 ] || { echo "database never became ready"; docker rm -f "$NAME" >/dev/null; exit 3; }
docker exec "$NAME" sh -c 'cd /sb && PGUSER=supabase_admin PGDATABASE=parking sh tests/run.sh' >"$LOG" 2>&1
CODE=$?
docker rm -f "$NAME" >/dev/null
echo "exit=$CODE (full log: $LOG)"
grep -v '^  migrations/\|NOTICE' "$LOG" | tail -25
exit "$CODE"
