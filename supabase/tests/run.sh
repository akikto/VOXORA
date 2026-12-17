#!/usr/bin/env bash
# Builds a scratch database, loads the migrations and runs every test.
# Needs a running PostgreSQL. Set PGHOST, PGPORT, PGUSER the usual way.
set -euo pipefail
cd "$(dirname "$0")/.."
DB="${VOXORA_TEST_DB:-voxora_test}"
psql -q -d postgres -c "drop database if exists $DB" -c "create database $DB"
psql -q -v ON_ERROR_STOP=1 -d "$DB" -f tests/00_stub_supabase.sql
for f in migrations/*.sql; do psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$f"; done
for f in tests/05_helpers.sql tests/[1-9]*_*.sql; do psql -q -v ON_ERROR_STOP=1 -d "$DB" -f "$f"; done
bash tests/30_concurrency.sh "$DB"
bash tests/60_stress.sh "$DB"
bash tests/80_turn_check.sh "$DB"
bash tests/95_billing_race.sh "$DB"
echo "All database tests passed."
