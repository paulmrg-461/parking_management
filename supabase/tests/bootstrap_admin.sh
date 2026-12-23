#!/bin/sh
# Creates accounts through a REAL GoTrue and checks what the auth triggers
# made of them. rpc_test.sql cannot catch this: it inserts `auth.users` with
# the metadata already set, while GoTrue inserts the row first and writes
# `app_metadata` in a second statement.
#
#   sh supabase/tests/bootstrap_admin.sh
#
# Needs Docker. Uses its own throwaway containers, never the dev stack.
set -eu

cd "$(dirname "$0")/.."
image_of() { sed -n "s|^ *image: \($1:.*\)|\1|p" docker-compose.yml | head -1; }

name="pm-bootstrap-$$"
secret="throwaway-secret-with-at-least-32-characters"
cleanup() {
  docker rm -f "$name-auth" "$name-db" >/dev/null 2>&1 || true
  docker network rm "$name" >/dev/null 2>&1 || true
}
trap cleanup EXIT INT TERM

sql() { docker exec -i "$name-db" psql -v ON_ERROR_STOP=1 -X -q -U supabase_admin -d parking "$@"; }

docker network create "$name" >/dev/null
docker run -d --name "$name-db" --network "$name" \
  -e POSTGRES_DB=parking -e POSTGRES_USER=supabase_admin -e POSTGRES_PASSWORD=x \
  -v "$PWD":/sb:ro "$(image_of supabase/postgres)" >/dev/null

# The image restarts Postgres during init: wait for a stable run of answers.
ok=0
for _ in $(seq 1 120); do
  if sql -Atc 'select 1' >/dev/null 2>&1; then ok=$((ok + 1)); else ok=0; fi
  [ "$ok" -ge 4 ] && break
  sleep 1
done
[ "$ok" -ge 4 ] || { echo "database never became ready" >&2; exit 3; }
sql -c 'create schema if not exists auth'

docker run -d --name "$name-auth" --network "$name" -p 127.0.0.1::9999 \
  -e GOTRUE_API_HOST=0.0.0.0 -e GOTRUE_API_PORT=9999 \
  -e API_EXTERNAL_URL=http://localhost -e GOTRUE_SITE_URL=http://localhost \
  -e GOTRUE_DB_DRIVER=postgres \
  -e "GOTRUE_DB_DATABASE_URL=postgres://supabase_admin:x@$name-db:5432/parking?search_path=auth" \
  -e GOTRUE_JWT_SECRET="$secret" -e GOTRUE_JWT_ADMIN_ROLES=service_role \
  -e GOTRUE_JWT_AUD=authenticated -e GOTRUE_DISABLE_SIGNUP=true \
  "$(image_of supabase/gotrue)" >/dev/null
api="http://$(docker port "$name-auth" 9999 | head -1)"
for _ in $(seq 1 60); do
  curl -fsS "$api/health" >/dev/null 2>&1 && break
  sleep 1
done
curl -fsS "$api/health" >/dev/null || { docker logs --tail 20 "$name-auth" >&2; exit 3; }

echo "applying migrations..."
docker exec "$name-db" sh -c '
  set -e; cd /sb
  P="psql -v ON_ERROR_STOP=1 -X -q -U supabase_admin -d parking"
  $P -f tests/bootstrap.sql
  for f in migrations/*.sql; do $P -1 -f "$f"; done' >/dev/null 2>&1 || {
  echo "migrations failed (run sh supabase/tests/run.sh for the error)" >&2; exit 1; }
sql -c "insert into public.parking_lots (code, name) values ('BOOT2', 'Second lot')"
lot2=$(sql -Atc "select id from public.parking_lots where code = 'BOOT2'")

token=$(python3 - "$secret" <<'PY'
import base64, hashlib, hmac, json, sys, time
b64 = lambda raw: base64.urlsafe_b64encode(raw).rstrip(b"=")
claims = {"role": "service_role", "aud": "authenticated", "exp": int(time.time()) + 600}
body = b64(b'{"alg":"HS256","typ":"JWT"}') + b"." + b64(json.dumps(claims).encode())
print((body + b"." + b64(hmac.new(sys.argv[1].encode(), body, hashlib.sha256).digest())).decode())
PY
)

# create USERNAME APP_METADATA
create() {
  curl -fsS -X POST "$api/admin/users" -H "Authorization: Bearer $token" \
    -H 'Content-Type: application/json' \
    -d "{\"email\":\"$1@parking.local\",\"password\":\"123456\",\"email_confirm\":true,\"app_metadata\":$2}" \
    >/dev/null
}

# expect USERNAME "<role>|<platform>|<lot:role,...>"
expect() {
  actual=$(sql -Atc "
    select u.role || '|' || u.is_platform_admin || '|' ||
           coalesce(string_agg(lm.lot_id || ':' || lm.role, ',' order by lm.lot_id), '')
      from public.users u left join public.lot_members lm on lm.user_id = u.id
     where u.username = '$1' group by u.id")
  if [ "$actual" = "$2" ]; then echo "ok   $1 $actual"; else
    echo "FAIL $1: got $actual, expected $2" >&2; failed=1; fi
}

failed=0
create owner '{"role":"admin"}'
create guard '{"role":"operator"}'
create second '{"role":"admin"}'
create branch "{\"role\":\"admin\",\"initial_lot_id\":\"$lot2\"}"
create helper "{\"role\":\"operator\",\"initial_lot_id\":\"$lot2\"}"

expect owner "admin|true|1:admin"       # the first admin owns the installation
expect guard "operator|false|1:operator"
expect second "admin|false|1:admin"     # later admins are lot-scoped
expect branch "admin|false|$lot2:admin" # and never touch lot 1
expect helper "operator|false|$lot2:operator"
[ "$failed" = 0 ] || exit 1
echo "account bootstrap OK"
