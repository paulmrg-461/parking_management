#!/bin/sh
# Backs up the Supabase database and Storage volume into backups/<timestamp>/.
# Secrets live in .env and are NOT included: keep .env separately.
#
#   BACKUP_KEEP=14     keep the newest 14 backups (0 = all)
#   BACKUP_REMOTE=...  also copy each one with rclone, e.g. remote:parking
# Both are read from the environment first, then from .env.
#
# Exit code 0 means a complete backup, offsite copy included. The work happens
# in backups/.incomplete-<timestamp>, so a failed run never looks like a backup
# and never pushes a good one out of the retention.
set -eu
umask 077 # the dump holds personal data and PIN hashes

cd "$(dirname "$0")/.."
getenv() { grep -E "^$1=" .env 2>/dev/null | head -1 | cut -d= -f2-; }
die() { echo "BACKUP FAILED: $*" >&2; exit 1; }

[ $# -eq 0 ] || echo "WARN: the argument is ignored, backups always go to $PWD/backups" >&2
DB_NAME=$(getenv POSTGRES_DB)
DB_NAME=${DB_NAME:-parking}
KEEP=${BACKUP_KEEP:-$(getenv BACKUP_KEEP)}
REMOTE=${BACKUP_REMOTE:-$(getenv BACKUP_REMOTE)}
STAMP=$(date -u +%Y%m%dT%H%M%SZ)
OUT="backups/$STAMP"
TMP="backups/.incomplete-$STAMP"

mkdir -p "$TMP"
trap 'rm -rf "$TMP"' EXIT
trap 'exit 1' INT TERM
# Leftovers of a run that was killed.
find backups -maxdepth 1 -name '.incomplete-*' -mmin +1440 -exec rm -rf {} +

echo "dumping database $DB_NAME..."
docker compose exec -T db pg_dump -U postgres -d "$DB_NAME" -Fc >"$TMP/parking.dump" ||
  die "pg_dump stopped with an error"
[ -s "$TMP/parking.dump" ] || die "empty database dump"
# Validate the archive before declaring the backup usable.
docker compose exec -T db pg_restore --list <"$TMP/parking.dump" >"$TMP/list" ||
  die "the dump cannot be read back (pg_restore --list)"
for table in schema_migrations parking_sessions; do
  grep -q "TABLE DATA public $table " "$TMP/list" ||
    die "the dump has no public.$table (is POSTGRES_DB right?)"
done
rm "$TMP/list"

storage=storage.tgz
if [ -d supabase/volumes/storage ]; then
  echo "archiving storage..."
  code=0
  tar -czf "$TMP/storage.tgz" -C supabase/volumes storage || code=$?
  # 1 = a file changed while it was read (a photo being uploaded).
  [ "$code" -le 1 ] || die "the storage files could not be archived (run it as root?)"
  [ "$code" -eq 0 ] || echo "WARN: some files changed while they were archived" >&2
else
  echo "WARN: supabase/volumes/storage does not exist: database only" >&2
  storage=none
fi

(cd "$TMP" && sha256sum parking.dump) >"$TMP/SHA256SUMS"
[ "$storage" = none ] || (cd "$TMP" && sha256sum storage.tgz) >>"$TMP/SHA256SUMS"

cat >"$TMP/manifest.txt" <<MANIFEST
created_at=$STAMP
database=$DB_NAME
database_dump=parking.dump
storage_archive=$storage
notes=Keep .env separately; it is not part of this backup.
checksums=SHA256SUMS (verify with: sha256sum -c SHA256SUMS)
offsite=$REMOTE
MANIFEST
mv "$TMP" "$OUT"
echo "backup written to $OUT"

if [ -n "$REMOTE" ]; then
  command -v rclone >/dev/null 2>&1 ||
    die "BACKUP_REMOTE is set but rclone is not installed ($OUT is only local)"
  echo "copying backup to $REMOTE..."
  rclone copy "$OUT" "$REMOTE/$STAMP" --checksum ||
    die "offsite copy failed ($OUT is only local)"
fi

# Only complete backups count: a directory without a dump never replaces one.
case "${KEEP:=0}" in
  *[!0-9]*) echo "WARN: BACKUP_KEEP must be a number, skipping pruning" >&2 ;;
  0) ;;
  *)
    for dir in backups/[0-9]*T[0-9]*Z; do
      if [ -s "$dir/parking.dump" ]; then echo "$dir"; fi
    done | sort -r | tail -n +$((KEEP + 1)) | while read -r old; do
      echo "pruning $old"
      rm -rf "$old"
    done
    ;;
esac
