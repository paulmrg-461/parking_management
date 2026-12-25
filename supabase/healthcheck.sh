#!/bin/sh
# Verifies the running stack: services, HTTP endpoints and operational backlog.
#
#   sh supabase/healthcheck.sh            # human output, exit 1 on failure
#   HEALTHCHECK_WEBHOOK=https://... sh supabase/healthcheck.sh
#
# Cron example (every 5 minutes, alert on failure):
#   */5 * * * * cd /opt/parking && HEALTHCHECK_WEBHOOK=... sh supabase/healthcheck.sh >> /var/log/parking-health.log 2>&1
#
# The webhook gets every failure, and at most once every six hours the warnings
# nobody would notice otherwise: no recent backup, full disk, jobs not running.
set -eu

cd "$(dirname "$0")/.."

getenv() { grep -E "^$1=" .env 2>/dev/null | head -1 | cut -d= -f2-; }
api=$(getenv SUPABASE_PUBLIC_URL); api=${api:-http://localhost:8000}
anon=$(getenv ANON_KEY)
db=$(getenv POSTGRES_DB); db=${db:-parking}

failures=0
warnings=0
fail() { echo "FAIL: $*"; failures=$((failures + 1)); }
warn() { echo "WARN: $*"; warnings=$((warnings + 1)); }
silent=""
alert() { warn "$*"; silent="$silent $*;"; }

sql() {
  docker compose exec -T db psql -U postgres -d "$db" -tAc "$1" 2>/dev/null | tr -d '[:space:]'
}

echo "== services"
for service in db auth rest storage realtime functions api-gw supabase-jobs; do
  state=$(docker compose ps --format '{{.Service}} {{.State}}' | awk -v s="$service" '$1==s {print $2}')
  if [ "$state" != "running" ]; then
    fail "service $service is ${state:-missing}"
  fi
done

echo "== endpoints"
code=$(curl -s -o /dev/null -w '%{http_code}' -H "apikey: $anon" "$api/auth/v1/health" || true)
[ "$code" = "200" ] || fail "auth health returned ${code:-no response}"

code=$(curl -s -o /dev/null -w '%{http_code}' -H "apikey: $anon" \
  "$api/rest/v1/parking_settings?select=id&limit=1" || true)
[ "$code" = "200" ] || fail "REST query returned ${code:-no response}"

code=$(curl -s -o /dev/null -w '%{http_code}' "$api/storage/v1/status" || true)
[ "$code" = "200" ] || fail "storage status returned ${code:-no response}"

echo "== database"
applied=$(sql "select count(*) from public.schema_migrations" || true)
[ "${applied:-0}" -gt 0 ] 2>/dev/null || fail "schema_migrations is empty (migrations never ran)"
echo "migrations applied: ${applied:-unknown}"

# `docker compose up -d` ends well even when supabase-migrate failed.
recorded=$(docker compose exec -T db psql -U postgres -d "$db" -tAc \
  "select name from public.schema_migrations" 2>/dev/null || true)
for file in supabase/migrations/*.sql; do
  name=$(basename "$file")
  printf '%s\n' "$recorded" | grep -qxF "$name" ||
    fail "migration $name is not applied (docker compose logs supabase-migrate)"
done

echo "== scheduled jobs"
interval=$(getenv JOBS_INTERVAL_SECONDS)
case "$interval" in '' | *[!0-9]*) interval=300 ;; esac
window=$((interval * 3))
[ "$window" -ge 1800 ] || window=1800
jobs_log=$(docker compose logs --no-log-prefix --since "${window}s" supabase-jobs 2>/dev/null || true)
if ! printf '%s\n' "$jobs_log" | grep -qE '^jobs: (started|cycle done)'; then
  alert "supabase-jobs shows no completed run in the last $((window / 60)) minutes"
fi
# Twice or more: right after a start the functions may not answer yet.
failing=$(printf '%s\n' "$jobs_log" | sed -n 's/^jobs: \(.*\) failed.*/\1/p' |
  sort | uniq -d | tr '\n' ' ')
[ -z "$failing" ] || alert "scheduled jobs failing: $failing"

stale_sessions=$(sql "select count(*) from public.parking_sessions where status = 'open' and entry_time < now() - interval '48 hours'" || true)
if [ "${stale_sessions:-0}" -gt 0 ] 2>/dev/null; then
  warn "$stale_sessions session(s) open for more than 48h (missing check-out?)"
fi

open_shifts=$(sql "select count(*) from public.shifts where closed_at is null and opened_at < now() - interval '12 hours'" || true)
if [ "${open_shifts:-0}" -gt 0 ] 2>/dev/null; then
  warn "$open_shifts shift(s) open for more than 12h (forgotten arqueo?)"
fi

# A user without a device is not here: take_push_batch (0201) closes those.
dead_pushes=$(sql "select count(*) from public.notifications where push_attempts >= 3 and pushed_at is null and created_at > now() - interval '24 hours'" || true)
if [ "${dead_pushes:-0}" -gt 0 ] 2>/dev/null; then
  warn "$dead_pushes notification(s) of the last 24h could not be pushed after 3 attempts"
fi

if [ -n "$(getenv FCM_SERVICE_ACCOUNT_JSON)$(getenv VAPID_PUBLIC_KEY)" ]; then
  backlog=$(sql "select count(*) from public.notifications where pushed_at is null and push_attempts = 0 and created_at < now() - interval '15 minutes'" || true)
  if [ "${backlog:-0}" -gt 0 ] 2>/dev/null; then
    warn "$backlog notification(s) pending push for more than 15 minutes (is the cron running?)"
  fi
fi

client_errors=$(sql "select count(*) from public.client_error_reports where created_at > now() - interval '24 hours'" || true)
if [ "${client_errors:-0}" -gt 0 ] 2>/dev/null; then
  warn "$client_errors client error report(s) in the last 24h (see diagnostics.sql)"
fi

whatsapp_failed=$(sql "select count(*) from public.whatsapp_messages where status = 'failed'" || true)
if [ "${whatsapp_failed:-0}" -gt 0 ] 2>/dev/null; then
  warn "$whatsapp_failed WhatsApp message(s) failed after 3 attempts"
fi

idempotency=$(sql "select count(*) from public.idempotency_keys" || true)
if [ "${idempotency:-0}" -gt 100000 ] 2>/dev/null; then
  warn "$idempotency idempotency keys stored (purge job not running?)"
fi

echo "== backups and disk"
latest=$(for dir in backups/[0-9]*T[0-9]*Z; do
  if [ -s "$dir/parking.dump" ]; then echo "$dir"; fi
done | sort | tail -1)
if [ -z "$latest" ]; then
  alert "no local backup found under backups/ (run supabase/backup.sh)"
else
  age_h=$(( ( $(date +%s) - $(stat -c %Y "$latest" 2>/dev/null || echo 0) ) / 3600 ))
  if [ "$age_h" -gt 26 ]; then
    alert "latest backup is ${age_h}h old (expected < 26h): $latest"
  fi
fi
disk=$(df -P . 2>/dev/null | awk 'NR == 2 { gsub("%", "", $5); print $5 }')
if [ -n "${disk:-}" ] && [ "$disk" -ge 90 ] 2>/dev/null; then
  alert "disk usage is ${disk}% (clean old backups/evidence or grow the volume)"
fi

echo "== summary"
echo "failures: $failures, warnings: $warnings"

# Warnings repeat at most every six hours; the marker lives with the backups.
marker=backups/.alerted
notify=no
[ "$failures" -eq 0 ] || notify=yes
if [ -n "$silent" ] && [ -z "$(find "$marker" -mmin -360 2>/dev/null)" ]; then
  notify=yes
fi
if [ "$notify" = yes ] && [ -n "${HEALTHCHECK_WEBHOOK:-}" ]; then
  detail=$(printf '%s' "$silent" | tr -d '\\"')
  payload=$(printf '{"text":"parking healthcheck: %s failure(s), %s warning(s) on %s.%s"}' \
    "$failures" "$warnings" "$(uname -n)" "$detail")
  if curl -fsS -X POST "$HEALTHCHECK_WEBHOOK" \
    -H 'Content-Type: application/json' --data "$payload" >/dev/null; then
    [ -z "$silent" ] || { mkdir -p backups && touch "$marker"; }
  else
    echo "WARN: could not deliver the alert webhook"
  fi
fi

[ "$failures" -eq 0 ]
