#!/bin/sh
# Checks photos through the API of a running stack, as the service role: upload,
# overwrite, download with the same type, signed link and delete. One try each:
# a failure right after a restore is a failure of the restore.
#
#   sh supabase/tests/photo_check.sh keep   # also leaves one photo behind
#   sh supabase/tests/photo_check.sh kept   # also checks that photo, deletes it
#
# Needs curl and .env.
set -eu

cd "$(dirname "$0")/../.."
getenv() { grep -E "^$1=" .env | head -1 | cut -d= -f2-; }
api=$(getenv SUPABASE_PUBLIC_URL)/storage/v1/object
key=$(getenv SERVICE_ROLE_KEY)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
printf 'not really a photo' >"$work/photo"

call() { # LABEL METHOD PATH, then curl arguments; the answer is in $work/answer
  label=$1 method=$2 path=$3
  shift 3
  code=$(curl -sS -m 20 -o "$work/answer" -w '%{http_code}' -X "$method" "$api/$path" \
    -H "apikey: $key" -H "Authorization: Bearer $key" "$@") || true
  [ "$code" = 200 ] || { echo "FAIL $label: $code $(cat "$work/answer")" >&2; exit 1; }
  echo "ok   $label"
}
upload() { # LABEL PATH, then curl arguments
  label=$1 path=$2
  shift 2
  call "$label" POST "evidence/$path" -H 'Content-Type: image/png' \
    -H 'Cache-Control: max-age=1234' --data-binary "@$work/photo" "$@"
}
download() { # LABEL PATH
  call "$1" GET "authenticated/evidence/$2" -D "$work/headers"
  cmp -s "$work/photo" "$work/answer" || { echo "FAIL $1: other content" >&2; exit 1; }
  for header in 'content-type: image/png' 'cache-control: max-age=1234'; do
    grep -qi "^$header" "$work/headers" || {
      echo "FAIL $1: no '$header' in:" >&2
      cat "$work/headers" >&2
      exit 1
    }
  done
}

photo="photo-check/$(date +%s)-$$.png"
kept="photo-check/kept.png"
upload "upload" "$photo"
upload "overwrite" "$photo" -H 'x-upsert: true'
download "download" "$photo"
call "sign" POST "sign/evidence/$photo" -H 'Content-Type: application/json' -d '{"expiresIn":60}'
link=$(sed -n 's/.*"signedURL":"\([^"]*\)".*/\1/p' "$work/answer")
curl -fsS -m 20 "${api%/object}$link" | cmp -s - "$work/photo" ||
  { echo "FAIL signed link" >&2; exit 1; }
echo "ok   signed link"
call "delete" DELETE "evidence/$photo"
case "${1:-}" in
  keep) upload "photo to keep" "$kept" -H 'x-upsert: true' ;;
  kept)
    download "photo from before" "$kept"
    call "delete the photo from before" DELETE "evidence/$kept"
    ;;
esac
