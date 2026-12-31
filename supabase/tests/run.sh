#!/usr/bin/env bash
# Applies the migrations to throwaway databases and runs each test file in its
# own copy, in parallel. Needs any PostgreSQL 15+ server, reached through the
# standard PGHOST / PGPORT / PGUSER / PGPASSWORD variables.
set -uo pipefail
cd "$(dirname "$0")"
export PGOPTIONS='--client-min-messages=notice'
sql() { psql -X -q -v ON_ERROR_STOP=1 "$@"; }

prefix="menuscan_test_$$"
template="${prefix}_template"
cleanup() {
  for db in "$template" $(for t in *_test.sql; do echo "${prefix}_${t%.sql}"; done); do
    sql -d postgres -c "drop database if exists $db" >/dev/null 2>&1
  done
}
trap cleanup EXIT

sql -d postgres -c "create database $template" || exit 1
for file in shim.sql ../migrations/*.sql helpers.sql; do
  sql -d "$template" -f "$file" >/dev/null || { echo "failed: $file"; exit 1; }
done

pids=(); names=()
for test in *_test.sql; do
  db="${prefix}_${test%.sql}"
  sql -d postgres -c "create database $db template $template" || exit 1
  sql -d "$db" -f "$test" >"${TMPDIR:-/tmp}/$db.log" 2>&1 &
  pids+=($!); names+=("$test")
done

status=0
for i in "${!pids[@]}"; do
  log="${TMPDIR:-/tmp}/${prefix}_${names[$i]%.sql}.log"
  if wait "${pids[$i]}"; then
    echo "PASS ${names[$i]} ($(grep -c 'ok: ' "$log") checks)"
  else
    echo "FAIL ${names[$i]}"; grep -E 'ERROR|FAILED' "$log"; status=1
  fi
  rm -f "$log"
done
exit $status
