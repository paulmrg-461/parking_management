#!/bin/sh
# Restores a backup produced by backup.sh. Destructive: requires
# RESTORE_CONFIRM=yes.
#
#   RESTORE_CONFIRM=yes sh supabase/restore.sh backups/<timestamp>
#
# The backup is restored into a new database while the current one stays as it
# is, and the two swap names only when that worked. The replaced database and
# photos are kept (names printed at the end) until you delete them, so the disk
# needs room for both.
#
# At the end the stack starts, and supabase-migrate applies every migration of
# this checkout that the backup does not have. To go back to an older version,
# check out that version BEFORE running this. Exit code 0 means that all of it
# worked, a photo upload through the API included.
#
# Keep this file on its own: the way back to an older version runs a copy of it
# in a checkout that may not have the other scripts of this one.
set -eu

if [ "${RESTORE_CONFIRM:-}" != "yes" ]; then
  echo "refusing to restore without RESTORE_CONFIRM=yes" >&2
  exit 2
fi
if [ $# -lt 1 ]; then
  echo "usage: RESTORE_CONFIRM=yes $0 backups/<timestamp>" >&2
  exit 2
fi

cd "$(dirname "$0")/.."
BACKUP=$(cd "$1" 2>/dev/null && pwd) || { echo "no such backup: $1" >&2; exit 1; }
test -s "$BACKUP/parking.dump" || { echo "missing $BACKUP/parking.dump" >&2; exit 1; }
if [ -f "$BACKUP/SHA256SUMS" ]; then
  (cd "$BACKUP" && sha256sum -c --quiet SHA256SUMS) ||
    { echo "the backup is damaged: checksums do not match" >&2; exit 1; }
fi

DB_NAME=$(grep -E '^POSTGRES_DB=' .env | head -1 | cut -d= -f2-)
DB_NAME=${DB_NAME:-parking}
STAMP=$(date -u +%Y%m%dt%H%M%Sz)
NEW="${DB_NAME}_restore_$STAMP"
OLD="${DB_NAME}_before_$STAMP"
# The gateway too: the containers below get other addresses when they start
# again, and a running Envoy may keep sending to an old one until its health
# checks fail there: minutes for a service without traffic. After its own
# restart it only knows the new addresses.
SERVICES="api-gw supabase-migrate supabase-jobs functions storage rest realtime auth supavisor"

admin() { # DATABASE, then psql arguments
  database=$1
  shift
  docker compose exec -T db psql -X -q -v ON_ERROR_STOP=1 -U supabase_admin -d "$database" "$@"
}
give_up() {
  echo "RESTORE FAILED: $*" >&2
  admin postgres -c "drop database if exists \"$NEW\"" >&2 || true
  echo "the current database was not changed; starting the services again" >&2
  # shellcheck disable=SC2086
  docker compose start $STOPPED >&2 || true
  exit 1
}

incomplete() {
  echo "RESTORE INCOMPLETE: the data is restored, but $*" >&2
  echo "kept: $kept" >&2
  exit 1
}

# Storage reads the type and cache header of a photo from extended attributes of
# the file. Neither tar nor most copies keep them, but the database has them too.
# shellcheck disable=SC2016 # JavaScript
PHOTO_TYPES='
const path = require("path"), xattr = require("fs-xattr")
const { FILE_STORAGE_BACKEND_PATH: root, GLOBAL_S3_BUCKET: top, TENANT_ID: tenant } = process.env
let last, set = 0, missing = 0
require("readline").createInterface({ input: process.stdin }).on("line", (line) => {
  last = line
  if (line === "end") return
  const [bucket, name, version, type, cache] = JSON.parse(line)
  const file = path.join(root, top, tenant, bucket, name, version ?? "")
  try {
    const has = xattr.listAttributesSync(file)
    const add = (key, value) => {
      if (value && !has.includes(key)) { xattr.setAttributeSync(file, key, value); set++ }
    }
    add("user.supabase.content-type", type)
    add("user.supabase.cache-control", cache)
  } catch (error) {
    if (error.code !== "ENOENT") throw error
    missing++
  }
}).on("close", () => {
  if (last !== "end") { console.error("the list of photos is not complete"); process.exit(1) }
  if (missing) console.log(`NOTE: ${missing} file(s) of the database are not in the backup`)
})'
photo_types() {
  {
    admin "$DB_NAME" -tA \
      -c "select json_build_array(bucket_id, name, version, metadata->>'mimetype',
                 metadata->>'cacheControl') from storage.objects where metadata is not null" \
      -c "select 'end'" || true
  } | docker compose exec -T -w /app storage node -e "$PHOTO_TYPES"
}

# The way of the cameras: through the gateway to Storage, its tables and files.
# shellcheck disable=SC2016 # JavaScript
UPLOAD_CHECK='
const url = "http://api-gw:8000/storage/v1/object/evidence/restore-check/" + Date.now() + ".jpg"
const headers = { apikey: process.env.SERVICE_KEY, Authorization: "Bearer " + process.env.SERVICE_KEY }
const call = async (method, more) => {
  const answer = await fetch(url, { method, headers, signal: AbortSignal.timeout(10000), ...more })
  const text = await answer.text()
  if (!answer.ok) throw new Error(`${method} answered ${answer.status} ${text}`)
}
call("POST", { headers: { ...headers, "Content-Type": "image/jpeg" }, body: "check" })
  .then(() => call("DELETE"))
  .catch((error) => { console.error(String(error.cause ?? error)); process.exit(1) })'
wait_for_uploads() {
  tries=0
  until answer=$(docker compose exec -T storage node -e "$UPLOAD_CHECK" 2>&1); do
    tries=$((tries + 1))
    [ "$tries" -lt 30 ] || { echo "$answer" >&2; return 1; }
    sleep 2
  done
}

echo "stopping services..."
# shellcheck disable=SC2086 # one name per line on purpose
STOPPED=$(docker compose ps --services --status running | grep -xF "$(printf '%s\n' $SERVICES)" || true)
# shellcheck disable=SC2086
[ -z "$STOPPED" ] || docker compose stop $STOPPED

echo "restoring into $NEW..."
admin postgres -c "create database \"$NEW\" template template0" || give_up "could not create $NEW"
# `supabase_admin` is a superuser, so every object gets its original owner and
# grants back. Never --no-owner: all functions, security definer ones included,
# would then belong to the superuser, and GoTrue and Storage would lose the
# tables they migrate.
docker compose exec -T db pg_restore -U supabase_admin -d "$NEW" --exit-on-error \
  <"$BACKUP/parking.dump" || give_up "pg_restore stopped with an error"
migrations=$(admin "$NEW" -tAc "select name from public.schema_migrations order by name") ||
  give_up "the backup has no schema_migrations"
[ -n "$migrations" ] || give_up "the backup has no migrations"
admin "$NEW" -c "analyze" || give_up "analyze failed"

echo "swapping databases..."
admin postgres -1 \
  -c "grant all on database \"$NEW\" to postgres" \
  -c "select pg_terminate_backend(pid) from pg_stat_activity
       where datname = '$DB_NAME' and pid <> pg_backend_pid()" \
  -c "alter database \"$DB_NAME\" rename to \"$OLD\"" \
  -c "alter database \"$NEW\" rename to \"$DB_NAME\"" >/dev/null ||
  give_up "could not swap the databases"

kept="database $OLD"
if [ -s "$BACKUP/storage.tgz" ]; then
  echo "restoring storage..."
  # The files belong to root: use the database image, which is already here.
  image=$(docker inspect --format '{{.Config.Image}}' "$(docker compose ps -q db)")
  docker run --rm --user 0 --entrypoint sh -v "$PWD/supabase/volumes:/v" -v "$BACKUP:/backup:ro" \
    "$image" -ec "
      mkdir /v/storage.new
      tar xzf /backup/storage.tgz -C /v/storage.new
      if [ -d /v/storage ]; then mv /v/storage /v/storage.before_$STAMP; fi
      mv /v/storage.new/storage /v/storage
      rmdir /v/storage.new" || {
    echo "RESTORE INCOMPLETE: the database is restored, the photos are not." >&2
    echo "Services are stopped. Look at supabase/volumes and $BACKUP/storage.tgz," >&2
    echo "then run: docker compose up -d" >&2
    exit 1
  }
  kept="$kept and supabase/volumes/storage.before_$STAMP"
fi

pending=0
for file in supabase/migrations/*.sql; do
  printf '%s\n' "$migrations" | grep -qxF "$(basename "$file")" || pending=$((pending + 1))
done
[ "$pending" -eq 0 ] ||
  echo "NOTE: supabase-migrate now applies $pending migration(s) the backup does not have"

echo "starting services..."
# Recreated, not only started: storage and imgproxy must see the new directory.
docker compose up -d --force-recreate --no-deps storage imgproxy
if [ -s "$BACKUP/storage.tgz" ]; then
  photo_types || echo "WARN: old photos may be served without their type (application/octet-stream)" >&2
fi
docker compose up -d
code=$(docker wait "$(docker compose ps -aq supabase-migrate)")
[ "$code" = 0 ] || incomplete "a migration failed: docker compose logs supabase-migrate"
echo "checking a photo upload..."
wait_for_uploads || incomplete "photos cannot be uploaded: docker compose logs storage api-gw"
echo "restore complete"
echo "kept: $kept"
echo "when everything is checked, delete them:"
echo "  docker compose exec -T db psql -U supabase_admin -d postgres -c 'drop database \"$OLD\"'"
[ ! -s "$BACKUP/storage.tgz" ] || echo "  sudo rm -rf supabase/volumes/storage.before_$STAMP"
