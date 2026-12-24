#!/bin/sh
# Applies bootstrap + migrations + SQL regression tests against a fresh
# supabase/postgres database. Used by CI; requires psql in PATH.
set -eu

cd "$(dirname "$0")/.."
PSQL="psql -v ON_ERROR_STOP=1 -X"

echo "bootstrapping Supabase stubs..."
$PSQL -f tests/bootstrap.sql

echo "applying migrations..."
for file in migrations/*.sql; do
  echo "  $file"
  $PSQL -1 -f "$file"
done

echo "running SQL regression tests..."
# rpc_test.sql goes first: it expects the ids of a fresh database, and a rolled
# back file still consumes sequence values.
$PSQL -f tests/rpc_test.sql
for file in tests/*_test.sql; do
  [ "$file" = tests/rpc_test.sql ] && continue
  echo "  $file"
  $PSQL -f "$file"
done

echo "running the upgrade test..."
sh tests/billing_upgrade.sh

# Last: the races commit their fixtures.
echo "running concurrency tests..."
sh tests/billing_races.sh

echo "SQL tests passed"
