#!/bin/sh
# Restores a backup into a SCRATCH database and validates it, without touching
# the live one. Safe to run on a production host: it only reads the source DB.
#
#   sh supabase/restore-drill.sh                 # fresh backup, then drill
#   sh supabase/restore-drill.sh backups/<stamp> # drill an existing backup
#
# Exit codes: 0 = the backup is restorable and complete, 1 = mismatch/error.
set -eu

cd "$(dirname "$0")/.."

getenv() { grep -E "^$1=" .env 2>/dev/null | head -1 | cut -d= -f2-; }
DB_NAME=$(getenv POSTGRES_DB); DB_NAME=${DB_NAME:-parking}

# An older backup has less than the live database by design: with a directory
# given, differences are printed, not failed.
if [ $# -ge 1 ]; then
  BACKUP=$1
  differs() { echo "  older backup: $*"; }
else
  differs() { fail "$*"; }
  echo "== creating a fresh backup"
  sh supabase/backup.sh
  BACKUP=$(find backups -maxdepth 1 -name '[0-9]*T[0-9]*Z' | sort | tail -1)
fi
BACKUP=${BACKUP%/}
test -s "$BACKUP/parking.dump" || { echo "missing $BACKUP/parking.dump" >&2; exit 1; }

SCRATCH="restore_drill_$$"
failures=0
fail() { echo "FAIL: $*"; failures=$((failures + 1)); }

sql() {
  docker compose exec -T db psql -U supabase_admin -d "$1" -tAc "$2" 2>/dev/null | tr -d '[:space:]'
}

drop_scratch() {
  docker compose exec -T db psql -U supabase_admin -d postgres \
    -c "drop database if exists \"$SCRATCH\";" >/dev/null 2>&1 || true
}
trap drop_scratch EXIT INT TERM

echo "== restoring $BACKUP into $SCRATCH"
docker compose exec -T db psql -U supabase_admin -d postgres -v ON_ERROR_STOP=1 \
  -c "drop database if exists \"$SCRATCH\";" >/dev/null
docker compose exec -T db psql -U supabase_admin -d postgres -v ON_ERROR_STOP=1 \
  -c "create database \"$SCRATCH\" template template0;" >/dev/null
# The same command as restore.sh: original owners, stop at the first error.
docker compose exec -T db pg_restore -U supabase_admin -d "$SCRATCH" --exit-on-error \
  <"$BACKUP/parking.dump" || fail "the dump did not restore cleanly"

echo "== validating schema and data"
source_migrations=$(sql "$DB_NAME" "select count(*) from public.schema_migrations")
scratch_migrations=$(sql "$SCRATCH" "select count(*) from public.schema_migrations")
[ "$source_migrations" = "$scratch_migrations" ] || \
  differs "schema_migrations: source=$source_migrations restored=$scratch_migrations"

source_policies=$(sql "$DB_NAME" \
  "select count(*) from pg_policies where schemaname in ('public','storage')")
scratch_policies=$(sql "$SCRATCH" \
  "select count(*) from pg_policies where schemaname in ('public','storage')")
[ "$source_policies" = "$scratch_policies" ] || \
  differs "RLS policies: source=$source_policies restored=$scratch_policies"

grants_ok=$(sql "$SCRATCH" \
  "select has_table_privilege('authenticated','public.parking_sessions','SELECT') \
      and has_table_privilege('authenticated','public.parking_settings','SELECT') \
      and has_table_privilege('authenticated','public.notifications','SELECT')")
[ "$grants_ok" = "t" ] || fail "authenticated table grants were not restored"

source_rpcs=$(sql "$DB_NAME" \
  "select count(*) from pg_proc where proname in ('check_in','check_out','dashboard_today','report_revenue','list_audit_log','current_lot_id')")
scratch_rpcs=$(sql "$SCRATCH" \
  "select count(*) from pg_proc where proname in ('check_in','check_out','dashboard_today','report_revenue','list_audit_log','current_lot_id')")
[ "$source_rpcs" = "$scratch_rpcs" ] || \
  differs "core RPCs: source=$source_rpcs restored=$scratch_rpcs"

# GoTrue and Storage migrate their own tables, and a security definer function
# of a superuser is a hole.
owners=$(sql "$SCRATCH" "select
  (select tableowner from pg_tables where schemaname = 'auth' and tablename = 'users')
  || (select tableowner from pg_tables where schemaname = 'storage' and tablename = 'objects')
  || (select proowner::regrole from pg_proc where proname = 'check_out' and pronamespace = 'public'::regnamespace)")
[ "$owners" = "supabase_auth_adminsupabase_storage_adminpostgres" ] || fail "wrong owners: $owners"

# A real call, as the app makes it: an operator reads the shift of a lot.
called=$(docker compose exec -T db psql -U supabase_admin -d "$SCRATCH" -v ON_ERROR_STOP=1 -qtA 2>&1 <<'SQL' || true
select set_config('request.jwt.claims', json_build_object('sub', u.auth_user_id, 'role', 'authenticated')::text, false),
       set_config('request.headers', json_build_object('x-lot-id', m.lot_id)::text, false)
  from public.users u join public.lot_members m on m.user_id = u.id
 where u.is_active and u.auth_user_id is not null order by u.id limit 1 \g /dev/null
set role authenticated;
select 'called' from (select public.current_shift(), public.dashboard_today()) answer;
SQL
)
[ "$called" = called ] || fail "an operator cannot call the RPCs: $called"

for table in users parking_lots lot_members categories tariffs vehicles \
             parking_sessions shifts monthly_passes notifications audit_log; do
  source_count=$(sql "$DB_NAME" "select count(*) from public.$table")
  scratch_count=$(sql "$SCRATCH" "select count(*) from public.$table")
  if [ "$source_count" != "$scratch_count" ]; then
    if [ "${scratch_count:-0}" = 0 ]; then
      fail "$table: source=$source_count and nothing was restored"
    elif [ $((source_count - scratch_count)) -ge 0 ] && [ $((source_count - scratch_count)) -le 20 ]; then
      echo "  $table: $scratch_count rows (the site added $((source_count - scratch_count)) meanwhile)"
    else
      differs "$table: source=$source_count restored=$scratch_count"
    fi
  else
    echo "  $table: $scratch_count rows"
  fi
done

if [ -s "$BACKUP/storage.tgz" ]; then
  objects=$(tar -tzf "$BACKUP/storage.tgz" 2>/dev/null | wc -l | tr -d ' ')
  if [ "$objects" -lt 1 ]; then
    fail "storage archive is empty"
  else
    echo "  storage archive: $objects entries"
  fi
else
  echo "  WARN: no storage archive in this backup (database only)"
fi

echo "== summary"
if [ "$failures" -ne 0 ]; then
  echo "restore drill FAILED ($failures problem(s))" >&2
  exit 1
fi
echo "restore drill OK: $BACKUP is restorable"
