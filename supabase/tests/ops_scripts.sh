#!/bin/sh
# Tests backup.sh, restore.sh, healthcheck.sh, preflight.sh and generate-env.sh in a
# made-up installation with a fake `docker` and `curl`: no containers, no
# network, no real `.env`.
#
#   sh supabase/tests/ops_scripts.sh
set -eu

REPO=$(cd "$(dirname "$0")/../.." && pwd)
work=$(mktemp -d)
trap 'chmod -R u+rwX "$work" 2>/dev/null || true; rm -rf "$work"' EXIT
trap 'exit 1' INT TERM
failed=0

check() { # LABEL ACTUAL EXPECTED
  if [ "$2" = "$3" ]; then echo "ok   $1"; else
    echo "FAIL $1: got '$2', expected '$3'" >&2; failed=1; fi
}
has() { # LABEL TEXT: the last output contains it
  if grep -qF -- "$2" "$work/log"; then echo "ok   $1"; else
    echo "FAIL $1: '$2' is not in:" >&2; sed 's/^/     /' "$work/log" >&2; failed=1; fi
}
lacks() {
  if grep -qF -- "$2" "$work/log"; then
    echo "FAIL $1: found '$2'" >&2; failed=1; else echo "ok   $1"; fi
}
run() { # script and arguments; sets $code, output in $work/log
  code=0
  (cd "$work/site" && PATH="$work/bin:$PATH" sh "$@") >"$work/log" 2>&1 || code=$?
}

mkdir -p "$work/bin" "$work/site/supabase/volumes/storage/stub" "$work/site/supabase/migrations"
cp "$REPO"/supabase/*.sh "$work/site/supabase/"
cp "$REPO/.env.example" "$work/site/.env.example"
echo photo >"$work/site/supabase/volumes/storage/stub/a.jpg"
touch "$work/site/supabase/migrations/0001_a.sql" "$work/site/supabase/migrations/0002_b.sql"

# Fake docker: FAKE_* variables choose what the stack answers.
cat >"$work/bin/docker" <<'F'
#!/bin/sh
echo "$*" | head -1 >>"$FAKE_CALLS"
case "$*" in
  *"ps --services --status running"*) printf '%s\n' db api-gw storage rest auth functions ;;
  "wait "*) echo "${FAKE_MIGRATE:-0}" ;;
  *json_build_array*) echo '["evidence", "a.jpg", "v1", "image/jpeg", null]'; echo end ;;
  *"-w /app storage node"*) cat >"$FAKE_TYPES" ;;
  *"storage node"*) [ -z "${FAKE_UPLOAD:-}" ] || { echo "$FAKE_UPLOAD" >&2; exit 1; } ;;
  *"pg_dump "*)
    case "${FAKE_DUMP:-ok}" in
      ok) echo "PGDMP fake dump" ;;
      cut) echo "PGDMP fake dump"; exit 1 ;;
      empty) ;;
      down) echo "no such container" >&2; exit 1 ;;
      other) echo "PGDMP other database" ;;
    esac ;;
  *"pg_restore --list"*)
    case "$(cat)" in
      *"fake dump"*) echo "1; 0 1 TABLE DATA public parking_sessions postgres"
                     echo "2; 0 2 TABLE DATA public schema_migrations postgres" ;;
      *"other database"*) echo "1; 0 1 SCHEMA - public postgres" ;;
      *) echo "pg_restore: error: input file is too short" >&2; exit 1 ;;
    esac ;;
  *"compose ps"*)
    for s in db auth rest storage realtime functions api-gw supabase-jobs; do
      [ "$s" = "${FAKE_STOPPED:-}" ] || echo "$s running"
    done ;;
  *"compose logs"*"supabase-jobs"*) printf '%b\n' "${FAKE_JOBS_LOG-jobs: cycle done}" ;;
  *"select name from public.schema_migrations"*) printf '%b' "${FAKE_APPLIED-0001_a.sql\n0002_b.sql\n}" ;;
  *"count(*) from public.schema_migrations"*) echo 2 ;;
  *"config -q"*) exit 0 ;;
  *) echo 0 ;;
esac
F
cat >"$work/bin/curl" <<'F'
#!/bin/sh
case "$*" in
  *"$FAKE_HOOK"*) echo "$*" >>"$FAKE_SENT" ;;
  *) printf 200 ;;
esac
F
printf '#!/bin/sh\n' >"$work/bin/no-wait"
chmod +x "$work/bin/docker" "$work/bin/curl" "$work/bin/no-wait"
export FAKE_HOOK=hook.invalid FAKE_SENT="$work/sent" FAKE_CALLS="$work/calls" FAKE_TYPES="$work/types"

backups() { (cd "$work/site" && find backups -mindepth 1 -maxdepth 1 -printf "%f\n" 2>/dev/null | sort | tr '\n' ' '); }
old_backup() { # STAMP
  mkdir -p "$work/site/backups/$1"
  echo good >"$work/site/backups/$1/parking.dump"
}
printf 'POSTGRES_DB=parking\n' >"$work/site/.env"

echo "== backup.sh"
old_backup 20260101T000000Z
old_backup 20260102T000000Z
for kind in down cut empty other; do
  export FAKE_DUMP=$kind BACKUP_KEEP=1
  run supabase/backup.sh
  check "$kind dump is a failure" "$([ "$code" -ne 0 ] && echo yes)" yes
  check "$kind dump leaves the good backups alone" "$(backups)" "20260101T000000Z 20260102T000000Z "
done
export FAKE_DUMP=ok
unset BACKUP_KEEP
if [ "$(id -u)" -ne 0 ]; then
  chmod 000 "$work/site/supabase/volumes/storage/stub"
  run supabase/backup.sh
  check "unreadable photos are a failure" "$([ "$code" -ne 0 ] && echo yes)" yes
  check "and do not count as a backup" "$(backups)" "20260101T000000Z 20260102T000000Z "
  chmod 755 "$work/site/supabase/volumes/storage/stub"
fi
mkdir "$work/site/backups/keep-this"
touch -d '2020-01-01' "$work/site/backups/keep-this"
echo 'BACKUP_KEEP=2' >>"$work/site/.env"
run supabase/backup.sh
check "a good backup" "$code" 0
check "BACKUP_KEEP from .env removes only the oldest backup" \
  "$(backups | grep -c '^20260102T000000Z .* keep-this $')" 1
latest=$(cd "$work/site" && find backups -maxdepth 1 -name "2*" | sort | tail -1)
check "checksums match" "$(cd "$work/site/$latest" && sha256sum -c --quiet SHA256SUMS 2>&1)" ""
check "the photos are in it" "$(tar tzf "$work/site/$latest/storage.tgz" | grep -c a.jpg)" 1
check "nobody else can read it" "$(stat -c %a "$work/site/$latest" "$work/site/$latest/parking.dump" | tr '\n' ' ')" "700 600 "
rm -rf "$work/site/backups"
export BACKUP_REMOTE=fake:remote
if ! command -v rclone >/dev/null 2>&1; then
  run supabase/backup.sh
  check "a remote without rclone is a failure" "$([ "$code" -ne 0 ] && echo yes)" yes
  check "but the local backup stays" "$(backups | wc -w | tr -d ' ')" 1
fi
unset BACKUP_REMOTE
run supabase/backup.sh /var/backups/parking
has "an ignored destination is announced" "WARN: the argument is ignored"

echo "== restore.sh"
latest=$(cd "$work/site" && find backups -maxdepth 1 -name "2*" | sort | tail -1)
restore() { # [FAKE_VARIABLE=value]
  : >"$FAKE_CALLS"
  rm -f "$FAKE_TYPES"
  if [ $# -gt 0 ]; then export "${1?}"; fi
  run supabase/restore.sh "$latest"
  if [ $# -gt 0 ]; then unset "${1%%=*}"; fi
}
restore
check "a restore without RESTORE_CONFIRM does nothing" "$code $(wc -l <"$FAKE_CALLS" | tr -d ' ')" "2 0"
export RESTORE_CONFIRM=yes
mv "$work/bin/no-wait" "$work/bin/sleep"
restore
check "a restore" "$code" 0
has "a restore" "restore complete"
check "the gateway forgets the old addresses" "$(grep -c '^compose stop .*api-gw' "$FAKE_CALLS")" 1
check "the photos get their type back" "$(cat "$FAKE_TYPES")" \
  "$(printf '["evidence", "a.jpg", "v1", "image/jpeg", null]\nend')"
restore "FAKE_UPLOAD=POST answered 503 upstream connect error"
check "a restore without uploads is a failure" "$code" 1
has "a restore without uploads says why" "POST answered 503"
has "a restore without uploads" "photos cannot be uploaded"
lacks "a restore without uploads" "restore complete"
restore FAKE_MIGRATE=3
check "a failed migration is a failure" "$code" 1
has "a failed migration" "a migration failed"
echo changed >>"$work/site/$latest/parking.dump"
restore
check "a damaged backup is refused before anything stops" "$code $(wc -l <"$FAKE_CALLS" | tr -d ' ')" "1 0"
rm "$work/bin/sleep"
unset RESTORE_CONFIRM

echo "== healthcheck.sh"
export HEALTHCHECK_WEBHOOK="https://$FAKE_HOOK/x"
sent() { [ -s "$FAKE_SENT" ] && echo yes || echo no; }
health() { # [FAKE_VARIABLE=value]
  rm -f "$FAKE_SENT" "$work/site/backups/.alerted"
  if [ $# -gt 0 ]; then export "${1?}"; fi
  run supabase/healthcheck.sh
  if [ $# -gt 0 ]; then unset "${1%%=*}"; fi
}
health
check "healthy" "$code $(sent)" "0 no"
health FAKE_APPLIED='0001_a.sql\n'
has "a pending migration" "0002_b.sql"
check "a pending migration fails and alerts" "$code $(sent)" "1 yes"
health FAKE_STOPPED=supabase-jobs
check "the jobs container is watched" "$code $(sent)" "1 yes"
health FAKE_JOBS_LOG=
has "silent jobs" "no completed run"
check "silent jobs alert" "$code $(sent)" "0 yes"
health FAKE_JOBS_LOG='jobs: purge_audit_log failed\njobs: cycle done'
check "one failure of a job is not an alert" "$(sent)" no
health FAKE_JOBS_LOG='jobs: purge_audit_log failed\njobs: cycle done\njobs: purge_audit_log failed'
has "a failing job is named" "purge_audit_log"
check "a failing job alerts" "$(sent)" yes
touch -d '3 days ago' "$work"/site/backups/2*
health
check "an old backup alerts" "$code $(sent)" "0 yes"
rm -f "$FAKE_SENT"
run supabase/healthcheck.sh
check "the same warning is not sent every five minutes" "$(sent)" no
mv "$work/site/backups" "$work/gone"
health
check "no backup at all alerts" "$code $(sent)" "0 yes"
mv "$work/gone" "$work/site/backups"
unset HEALTHCHECK_WEBHOOK

echo "== generate-env.sh"
cp "$work/site/.env" "$work/env.saved"
cp "$work/site/.env.example" "$work/site/.env"
value() { grep "^$1=" "$work/site/.env" | head -1 | cut -d= -f2-; }
put() { # KEY VALUE, in the made-up .env
  grep -v "^$1=" "$work/site/.env" >"$work/env.next" || true
  echo "$1=$2" >>"$work/env.next"
  mv "$work/env.next" "$work/site/.env"
  chmod 600 "$work/site/.env"
}
run supabase/generate-env.sh
check "first run" "$code" 0
kept="POSTGRES_PASSWORD JWT_SECRET ANON_KEY SERVICE_ROLE_KEY REALTIME_DB_ENC_KEY VAULT_ENC_KEY POOLER_TENANT_ID \
S3_PROTOCOL_ACCESS_KEY_ID S3_PROTOCOL_ACCESS_KEY_SECRET SUPABASE_PUBLIC_URL API_EXTERNAL_URL SITE_URL"
check "the example SECRET_KEY_BASE is replaced" "$(grep -c "^SECRET_KEY_BASE=UpNVntn3" "$work/site/.env" || true)" 0
sleep 1 # a new API key would carry another second
put SUPABASE_PUBLIC_URL https://parking.example.org
put API_EXTERNAL_URL https://parking.example.org/auth/v1
put SITE_URL https://parking.example.org
for key in $kept; do echo "$key=$(value "$key")"; done >"$work/first"
run supabase/generate-env.sh
for key in $kept; do echo "$key=$(value "$key")"; done >"$work/second"
check "a second run keeps keys and addresses" \
  "$(diff "$work/first" "$work/second" | sed -n 's/^> \([A-Z0-9_]*\)=.*/\1/p' | tr '\n' ' ')" ""

echo "== preflight.sh"
rm -rf "$work"/site/backups
old_backup "$(date -u +%Y%m%dT%H%M%SZ)"
put API_GW_HTTP_PORT 127.0.0.1:8000
put POSTGRES_BIND_ADDRESS 127.0.0.1
put POOLER_PROXY_PORT_TRANSACTION 127.0.0.1:6543
put ENVOY_XFF_TRUSTED_HOPS 1
put ALLOWED_ORIGINS https://parking.example.org
cp "$work/site/.env" "$work/env.good"
# expect LABEL CODE TEXT KEY VALUE: one change to a good file
expect() {
  cp "$work/env.good" "$work/site/.env"
  chmod 600 "$work/site/.env"
  [ $# -lt 5 ] || put "$4" "$5"
  run supabase/preflight.sh
  check "$1: exit code" "$code" "$2"
  has "$1" "$3"
}
expect "a good file" 0 "failures: 0, warnings: 0"
grep -E '(PASSWORD|SECRET|KEY)[A-Z_]*=..' "$work/site/.env" | cut -d= -f2- >"$work/secrets"
check "no secret is printed" "$(grep -cFf "$work/secrets" "$work/log")" 0
expect "an empty key" 1 "JWT_SECRET is empty" JWT_SECRET ""
expect "an example key" 1 "SECRET_KEY_BASE still has the value of .env.example" \
  SECRET_KEY_BASE "$(grep ^SECRET_KEY_BASE= "$REPO/.env.example" | cut -d= -f2-)"
expect "a wrong length" 1 "VAULT_ENC_KEY must have exactly 32 characters" VAULT_ENC_KEY abc123
expect "a password that breaks the connection URLs" 1 "POSTGRES_PASSWORD has characters" \
  POSTGRES_PASSWORD 'abcdefghijklmnopqrstuvwxyz0123456789@/x'
expect "a key signed with another secret" 1 "ANON_KEY is not signed with JWT_SECRET" \
  JWT_SECRET 0123456789abcdef0123456789abcdef0123456789abcdef
expect "swapped keys" 1 "ANON_KEY has the role service_role" ANON_KEY "$(grep ^SERVICE_ROLE_KEY= "$work/env.good" | cut -d= -f2-)"
expect "an address in POSTGRES_PORT" 1 "POSTGRES_PORT must be only a number" POSTGRES_PORT 127.0.0.1:5432
expect "a public database port" 0 "POSTGRES_BIND_ADDRESS" POSTGRES_BIND_ADDRESS 0.0.0.0
expect "plain http" 1 "SUPABASE_PUBLIC_URL must start with https://" SUPABASE_PUBLIC_URL http://parking.example.org
expect "a trailing slash" 1 "SUPABASE_PUBLIC_URL must not end with /" SUPABASE_PUBLIC_URL https://parking.example.org/
expect "a path in the address" 1 "SITE_URL must be only scheme and host" SITE_URL https://parking.example.org/app
expect "a star as staff origin" 1 "ALLOWED_ORIGINS has an entry that is not an address" ALLOWED_ORIGINS '*'
expect "no staff origin" 0 "ALLOWED_ORIGINS is empty" ALLOWED_ORIGINS ""
expect "half of Wompi" 1 "WOMPI_PRIVATE_KEY is empty" WOMPI_PUBLIC_KEY pub_test_1
expect "one WhatsApp value" 1 "WHATSAPP_PHONE_NUMBER_ID is empty" WHATSAPP_TOKEN fake-token
expect "a broken Firebase account" 1 "FCM_SERVICE_ACCOUNT_JSON" FCM_SERVICE_ACCOUNT_JSON '{"project_id": '

for pair in PUBLIC_KEY=pub_test_1 PRIVATE_KEY=prv_test_1 INTEGRITY_SECRET=test_integrity_1 EVENTS_SECRET=test_events_1 ENV=sandbox; do
  put "WOMPI_${pair%%=*}" "${pair#*=}"
done
put FCM_SERVICE_ACCOUNT_JSON ""
put PAYMENT_REDIRECT_BASE_URL https://parking.example.org
cp "$work/site/.env" "$work/env.good"
expect "sandbox payments" 0 "failures: 0"
expect "sandbox keys in production" 1 "WOMPI_PRIVATE_KEY does not belong to WOMPI_ENV=production" WOMPI_ENV production
expect "a production key in the sandbox" 1 "WOMPI_PUBLIC_KEY does not belong to WOMPI_ENV=sandbox" WOMPI_PUBLIC_KEY pub_prod_1
expect "an unknown environment" 1 "WOMPI_ENV must be sandbox or production" WOMPI_ENV prod
expect "payments without a return address" 1 "PAYMENT_REDIRECT_BASE_URL is empty" PAYMENT_REDIRECT_BASE_URL ""
expect "a path in the return address" 1 "PAYMENT_REDIRECT_BASE_URL must be only scheme and host" \
  PAYMENT_REDIRECT_BASE_URL https://parking.example.org/evidence
expect "staff on another address" 0 "the origin of PAYMENT_REDIRECT_BASE_URL is not in ALLOWED_ORIGINS" \
  ALLOWED_ORIGINS https://staff.example.org

cp "$work/env.good" "$work/site/.env"
echo "JWT_SECRET=other" >>"$work/site/.env"
run supabase/preflight.sh
has "a key written twice" "JWT_SECRET is written more than once"
cp "$work/env.good" "$work/site/.env"
chmod 600 "$work/site/.env"
FAKE_APPLIED='0001_a.sql\n'
export FAKE_APPLIED
run supabase/preflight.sh
has "pending migrations" "1 migration(s) pending, from 0002_b.sql"
check "pending migrations are not a failure" "$code" 0
export FAKE_APPLIED='0001_a.sql\n0002_b.sql\n0003_c.sql\n'
run supabase/preflight.sh
check "a database newer than the code" "$code" 1
has "a database newer than the code" "0003_c.sql"
unset FAKE_APPLIED
rm -rf "$work"/site/backups
run supabase/preflight.sh
check "no backup before an upgrade" "$code" 1
has "no backup before an upgrade" "sh supabase/backup.sh"
old_backup "$(date -u +%Y%m%dT%H%M%SZ)"
printf '#!/bin/sh\necho H\necho "/dev/x 100 99 1000000 99%% /"\n' >"$work/bin/df"
chmod +x "$work/bin/df"
run supabase/preflight.sh
check "a full disk" "$code" 1
rm "$work/bin/df"
rm "$work/site/.env"
run supabase/preflight.sh
check "no .env" "$code" 1
mv "$work/env.saved" "$work/site/.env"

[ "$failed" = 0 ] || exit 1
echo "ops scripts OK"
