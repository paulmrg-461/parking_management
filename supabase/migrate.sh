#!/bin/sh
# Apply supabase/migrations/*.sql exactly once, in filename order.
# Runs as a one-shot compose service (supabase-migrate).
#
# Each file and its row in schema_migrations are one transaction, so a failed
# run leaves the database at the last complete file: fix the cause and run it
# again. Two runs at the same time take turns.
#
#   MIGRATE_WAIT_SECONDS  how long to wait for the database (default 120)
#   MIGRATE_LOCK_TIMEOUT  how long one statement may wait for a busy table
#                         before the run stops (default 30s)
set -eu

PGHOST="${PGHOST:-db}"
PGUSER="${PGUSER:-postgres}"
PGDATABASE="${PGDATABASE:-parking}"
ADMIN_USER="${PGADMIN_USER:-supabase_admin}"
WAIT_SECONDS="${MIGRATE_WAIT_SECONDS:-120}"
LOCK_TIMEOUT="${MIGRATE_LOCK_TIMEOUT:-30s}"
export PGHOST PGUSER PGDATABASE
export PGPASSWORD="${PGPASSWORD:-postgres}"
# Any constant: every run of this script uses the same advisory lock.
RUN_LOCK="select pg_advisory_xact_lock(7819320001);"

echo "waiting for postgres at ${PGHOST}:${PGPORT:-5432}/${PGDATABASE}..."
waited=0
until pg_isready -q; do
  if [ "$waited" -ge "$WAIT_SECONDS" ]; then
    echo "FAILED: no answer from postgres after ${WAIT_SECONDS}s" >&2
    exit 1
  fi
  waited=$((waited + 1))
  sleep 1
done

# Supabase ships the `public` schema with CREATE revoked from `postgres`.
# The app role owns the tables, so let it create them (the stack superuser
# runs this bootstrap once).
echo "granting schema privileges to ${PGUSER}..."
psql -q -1 -U "$ADMIN_USER" -d "$PGDATABASE" -v ON_ERROR_STOP=1 -f - >/dev/null <<SQL
${RUN_LOCK}
grant create, usage on schema public to ${PGUSER};
grant all on database ${PGDATABASE} to ${PGUSER};
-- The runner owns and replaces functions created by earlier admin sessions.
-- Only for this run: supabase_admin is a superuser, and postgres is the role
-- jobs, backups and scripts connect as, so the membership is revoked again
-- on exit (success or failure) below.
grant ${ADMIN_USER} to ${PGUSER};
SQL

revoke_admin() {
  echo "revoking ${ADMIN_USER} from ${PGUSER}..."
  psql -q -1 -U "$ADMIN_USER" -d "$PGDATABASE" -v ON_ERROR_STOP=1 -f - >/dev/null <<SQL ||
${RUN_LOCK}
revoke ${ADMIN_USER} from ${PGUSER};
SQL
    echo "WARN: could not revoke ${ADMIN_USER} from ${PGUSER}" >&2
}
trap revoke_admin EXIT

psql -q -1 -v ON_ERROR_STOP=1 -f - >/dev/null <<SQL
${RUN_LOCK}
create table if not exists public.schema_migrations (
    name        text primary key,
    applied_at  timestamptz not null default now()
);
SQL

# One transaction: wait for any other run, look again, then apply and record.
apply() {
  psql -1 -v ON_ERROR_STOP=1 -v runner_file="$1" -v runner_name="$2" \
    -v runner_timeout="$LOCK_TIMEOUT" -f - <<SQL
\\o /dev/null
${RUN_LOCK}
\\o
select not exists (
    select 1 from public.schema_migrations where name = :'runner_name'
) as runner_pending \\gset
\\if :runner_pending
set local lock_timeout = :'runner_timeout';
\\i :runner_file
insert into public.schema_migrations (name) values (:'runner_name');
\\else
\\echo already applied by another run
\\endif
SQL
}

for file in /migrations/*.sql; do
  [ -e "$file" ] || continue
  name=$(basename "$file")
  applied=$(psql -tAc "select 1 from public.schema_migrations where name = '${name}'")
  if [ "${applied:-}" = "1" ]; then
    echo "skip ${name}"
    continue
  fi
  echo "apply ${name}"
  apply "$file" "$name" || {
    echo "FAILED: ${name} was rolled back; the files before it stay applied" >&2
    exit 1
  }
done

echo "migrations up to date"
