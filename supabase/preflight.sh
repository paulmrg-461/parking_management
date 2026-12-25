#!/bin/sh
# Checks an installation before `docker compose up`. Read-only: it changes
# nothing, starts nothing and never prints a value, only names.
#
#   sh supabase/preflight.sh
#   PREFLIGHT_LOCAL=1 sh supabase/preflight.sh   # LAN or laptop without HTTPS
#
# Exit code: 0 = go on (read the warnings), 1 = fix the FAIL lines first.
set -eu

cd "$(dirname "$0")/.."

failures=0
warnings=0
fail() { echo "FAIL: $*"; failures=$((failures + 1)); }
warn() { echo "WARN: $*"; warnings=$((warnings + 1)); }
from() { grep -E "^$2=" "$1" 2>/dev/null | head -1 | cut -d= -f2-; }
getenv() { from .env "$1"; }

[ -f .env ] || { echo "FAIL: .env is missing (cp .env.example .env, then sh supabase/generate-env.sh)"; exit 1; }

# The rules of the secrets review: permissions, placeholders, sign-up, git.
echo "== secrets (check-secrets.sh)"
review=$(sh supabase/check-secrets.sh 2>&1 || true)
found=$(printf '%s\n' "$review" | grep -E '^(FAIL|WARN):' || true)
[ -z "$found" ] || printf '%s\n' "$found"
failures=$((failures + $(printf '%s\n' "$review" | grep -c '^FAIL:' || true)))
warnings=$((warnings + $(printf '%s\n' "$review" | grep -c '^WARN:' || true)))

echo "== variables"
# The scripts read the first line of a key and Compose the last one.
for key in $(grep -oE '^[A-Z0-9_]+=' .env | sort | uniq -d | tr -d '='); do
  fail "$key is written more than once in .env"
done
if grep -q "$(printf '\r')" .env; then
  fail ".env has Windows line endings (sed -i 's/\\r\$//' .env)"
fi

# required KEY: not empty and not the public value of .env.example
required() {
  value=$(getenv "$1")
  if [ -z "$value" ]; then
    fail "$1 is empty"
    return 1
  fi
  if [ "$value" = "$(from .env.example "$1")" ]; then
    fail "$1 still has the value of .env.example (docs/runbook-secrets.md, section 5b)"
    return 1
  fi
}
for key in POSTGRES_PASSWORD JWT_SECRET ANON_KEY SERVICE_ROLE_KEY; do
  value=$(getenv "$key")
  # An empty one is already reported above.
  [ -z "$value" ] || required "$key" || true
done
for key in SECRET_KEY_BASE PG_META_CRYPTO_KEY DASHBOARD_PASSWORD POOLER_TENANT_ID \
  S3_PROTOCOL_ACCESS_KEY_ID S3_PROTOCOL_ACCESS_KEY_SECRET; do
  required "$key" || true
done
length() { # KEY exactly|least NUMBER
  value=$(getenv "$1")
  [ -n "$value" ] || return 0
  if [ "$2" = exactly ] && [ "${#value}" -ne "$3" ]; then
    fail "$1 must have exactly $3 characters"
  elif [ "${#value}" -lt "$3" ]; then
    fail "$1 must have at least $3 characters"
  fi
}
for key in REALTIME_DB_ENC_KEY VAULT_ENC_KEY; do required "$key" || true; done
length REALTIME_DB_ENC_KEY exactly 16
length VAULT_ENC_KEY exactly 32
length SECRET_KEY_BASE least 64
length JWT_SECRET least 32
length PG_META_CRYPTO_KEY least 32
case "$(getenv POSTGRES_PASSWORD)" in
  *[!A-Za-z0-9._~-]*)
    fail "POSTGRES_PASSWORD has characters that break the connection URLs (use letters, digits, . _ ~ -)" ;;
esac

# The values travel by stdin: arguments are visible in the process list.
if command -v python3 >/dev/null 2>&1; then
  problems=$({
    getenv JWT_SECRET; getenv ANON_KEY; getenv SERVICE_ROLE_KEY; getenv FCM_SERVICE_ACCOUNT_JSON
  } | python3 -c '
import base64, hashlib, hmac, json, sys, time
lines = sys.stdin.read().split("\n") + [""] * 4
secret, fcm = lines[0], lines[3]
decode = lambda part: base64.urlsafe_b64decode(part + "=" * (-len(part) % 4))
for name, role, token in (("ANON_KEY", "anon", lines[1]), ("SERVICE_ROLE_KEY", "service_role", lines[2])):
    if not token or not secret:
        continue
    try:
        head, payload, signature = token.split(".")
        claims = json.loads(decode(payload))
        wanted = hmac.new(secret.encode(), (head + "." + payload).encode(), hashlib.sha256).digest()
        if not hmac.compare_digest(decode(signature), wanted):
            print(name + " is not signed with JWT_SECRET (run sh supabase/generate-env.sh)")
        if claims.get("role") != role:
            other = claims.get("role")
            known = other if other in ("anon", "service_role") else "another role"
            print(name + " has the role " + known + " and needs " + role)
        if claims.get("exp", 0) < time.time() + 30 * 86400:
            print(name + " has expired or expires in less than 30 days")
    except Exception:
        print(name + " is not a JWT")
if fcm:
    try:
        account = json.loads(fcm)
        missing = [k for k in ("project_id", "client_email", "private_key") if not account.get(k)]
        if missing:
            print("FCM_SERVICE_ACCOUNT_JSON has no " + ", ".join(missing))
    except Exception:
        print("FCM_SERVICE_ACCOUNT_JSON is not JSON in one line")
') || fail "the keys could not be checked"
  if [ -n "$problems" ]; then
    printf '%s\n' "$problems" | sed 's/^/FAIL: /'
    failures=$((failures + $(printf '%s\n' "$problems" | wc -l)))
  fi
else
  warn "python3 is not installed: the API keys were not checked"
fi

echo "== ports"
case "$(getenv POSTGRES_PORT)" in
  '') fail "POSTGRES_PORT is empty" ;;
  *[!0-9]*) fail "POSTGRES_PORT must be only a number (the address goes in POSTGRES_BIND_ADDRESS)" ;;
esac
open_port() { warn "$1 publishes $2 on every address; Docker goes around ufw (use $3)"; }
[ "$(getenv POSTGRES_BIND_ADDRESS)" = 127.0.0.1 ] ||
  open_port POSTGRES_BIND_ADDRESS "the database" 127.0.0.1
case "$(getenv POOLER_PROXY_PORT_TRANSACTION)" in
  127.0.0.1:*) ;; *) open_port POOLER_PROXY_PORT_TRANSACTION "the pooler" 127.0.0.1:6543 ;; esac
case "$(getenv API_GW_HTTP_PORT)" in
  127.0.0.1:*) ;; *) open_port API_GW_HTTP_PORT "the API without TLS" 127.0.0.1:8000 ;; esac

echo "== addresses"
address() { if [ "${PREFLIGHT_LOCAL:-0}" = 1 ]; then warn "$*"; else fail "$*"; fi; }
# origin KEY VALUE: https://host[:port] and nothing after it
origin() {
  case "$2" in
    https://?*) ;;
    http://?*) address "$1 must start with https://" ;;
    *) fail "$1 has an entry that is not an address (https://host)"; return 0 ;;
  esac
  rest=${2#*://}
  case "$rest" in
    */) fail "$1 must not end with /" ;;
    */* | *\?* | *\#* | *[[:space:]]*) fail "$1 must be only scheme and host, without a path" ;;
  esac
  case "$rest" in localhost* | 127.* | *example.com*) address "$1 is not the public address" ;; esac
}
for key in SUPABASE_PUBLIC_URL SITE_URL; do
  value=$(getenv "$key")
  if [ -n "$value" ]; then origin "$key" "$value"; else fail "$key is empty"; fi
done
case "$(getenv API_EXTERNAL_URL)" in
  "$(getenv SUPABASE_PUBLIC_URL)/auth/v1") ;;
  *) warn "API_EXTERNAL_URL is not SUPABASE_PUBLIC_URL followed by /auth/v1" ;;
esac
origins() { # KEY: comma-separated list
  getenv "$1" | tr ',' '\n' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//' | grep -v '^$' || true
}
for key in ALLOWED_ORIGINS PUBLIC_ALLOWED_ORIGINS; do
  list=$(origins "$key")
  [ -n "$list" ] || continue
  while IFS= read -r entry; do origin "$key" "$entry"; done <<EOF
$list
EOF
done
[ -n "$(origins ALLOWED_ORIGINS)" ] ||
  warn "ALLOWED_ORIGINS is empty: any web page may call the staff functions (list every address staff use)"
if [ "$(getenv ENVOY_XFF_TRUSTED_HOPS)" != 1 ]; then
  warn "ENVOY_XFF_TRUSTED_HOPS is not 1: behind one TLS proxy every user shares the same login rate limit"
fi
[ "$(getenv PASSWORD_LOCKOUT_HOOK_ENABLED)" != false ] ||
  warn "PASSWORD_LOCKOUT_HOOK_ENABLED is false: wrong PINs do not lock the account"

echo "== optional services"
together() { # KEYS: all of them or none
  filled=''
  for key in "$@"; do [ -z "$(getenv "$key")" ] || filled=yes; done
  [ -n "$filled" ] || return 1
  for key in "$@"; do [ -n "$(getenv "$key")" ] || fail "$key is empty and the others of its group are not"; done
}
together VAPID_PUBLIC_KEY VAPID_PRIVATE_KEY || true
together WHATSAPP_TOKEN WHATSAPP_PHONE_NUMBER_ID || true
together FISCAL_PROVIDER_URL FISCAL_PROVIDER_TOKEN || true
belongs() { # KEY PREFIX_SANDBOX PREFIX_PRODUCTION
  value=$(getenv "$1")
  if [ "$wompi" = production ]; then right=$3 wrong=$2; else right=$2 wrong=$3; fi
  case "$value" in
    '' | "$right"*) ;;
    "$wrong"*) fail "$1 does not belong to WOMPI_ENV=$wompi (it starts with $wrong)" ;;
    *) warn "$1 does not start with $right: check that it is the right key" ;;
  esac
}
if together WOMPI_PUBLIC_KEY WOMPI_PRIVATE_KEY WOMPI_INTEGRITY_SECRET WOMPI_EVENTS_SECRET; then
  wompi=$(getenv WOMPI_ENV)
  case "$wompi" in
    sandbox | production)
      belongs WOMPI_PUBLIC_KEY pub_test_ pub_prod_
      belongs WOMPI_PRIVATE_KEY prv_test_ prv_prod_
      belongs WOMPI_INTEGRITY_SECRET test_integrity_ prod_integrity_
      belongs WOMPI_EVENTS_SECRET test_events_ prod_events_ ;;
    *) fail "WOMPI_ENV must be sandbox or production" ;;
  esac
  [ "$wompi" != sandbox ] || echo "note: payments run in the Wompi sandbox (no real money)"
  base=$(getenv PAYMENT_REDIRECT_BASE_URL)
  if [ -z "$base" ]; then
    fail "PAYMENT_REDIRECT_BASE_URL is empty: online payments stay off"
  else
    origin PAYMENT_REDIRECT_BASE_URL "$base"
    if [ -n "$(origins ALLOWED_ORIGINS)" ] && ! origins ALLOWED_ORIGINS | grep -qxF "$base"; then
      warn "the origin of PAYMENT_REDIRECT_BASE_URL is not in ALLOWED_ORIGINS (right only if staff use another address)"
    fi
  fi
fi

echo "== host"
# The message of Compose may quote a value, so it is not shown.
docker compose config -q >/dev/null 2>&1 ||
  fail "docker compose config reports an error (run it yourself to read it)"
set -- "$(df -Pk . | awk 'NR == 2 { print int($4 / 1048576) }')" \
  "$(df -Pk . | awk 'NR == 2 { gsub("%", "", $5); print $5 }')"
if [ "$1" -lt 5 ]; then
  fail "only $1 GB free on this disk (5 GB is the minimum; a restore keeps two copies of the data)"
elif [ "$2" -ge 90 ]; then
  warn "the disk is $2% full"
fi

echo "== database"
db=$(getenv POSTGRES_DB)
recorded=$(docker compose exec -T db psql -U postgres -d "${db:-parking}" -tAc \
  "select name from public.schema_migrations" 2>/dev/null || true)
if [ -z "$recorded" ]; then
  echo "no running database with migrations: a first installation, or start only 'db' and run this again"
else
  pending=0
  first=''
  for file in supabase/migrations/*.sql; do
    name=$(basename "$file")
    printf '%s\n' "$recorded" | grep -qxF "$name" && continue
    pending=$((pending + 1))
    first=${first:-$name}
    case "$name" in 0178_*)
      rows=$(docker compose exec -T db psql -U postgres -d "${db:-parking}" -tAc \
        "select count(*) from public.parking_sessions" 2>/dev/null || echo '?')
      echo "note: 0178 blocks the whole site while it rewrites $rows sessions (docs/runbook-deploy.md)" ;;
    esac
  done
  if [ "$pending" -eq 0 ]; then echo "no pending migrations"; else
    echo "note: $pending migration(s) pending, from $first"; fi
  while IFS= read -r name; do
    [ -e "supabase/migrations/$name" ] ||
      fail "the database already has $name and this checkout does not: this code is older"
  done <<EOF
$recorded
EOF
  recent=$(find backups -maxdepth 1 -name '[0-9]*T[0-9]*Z' -mmin -1440 2>/dev/null | sort | tail -1)
  [ -n "$recent" ] && [ -s "$recent/parking.dump" ] ||
    fail "no complete backup in the last 24 hours (sh supabase/backup.sh)"
fi

echo "== summary"
echo "failures: $failures, warnings: $warnings"
[ "$failures" -eq 0 ]
