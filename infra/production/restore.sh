#!/usr/bin/env sh
set -eu
dump="${1:?Specify the absolute path to the dump}"
db="${2:?Specify a new staging database starting with restore_}"
case "$db" in restore_*) ;; *) echo 'Use a new restore_ database.' >&2; exit 2 ;; esac
case "$db" in *[!a-z0-9_]*) echo 'Invalid database name.' >&2; exit 2 ;; esac
case "$dump" in /*) ;; *) echo 'Use an absolute dump path.' >&2; exit 2 ;; esac
test -s "$dump"
cd "$(dirname "$0")"
docker compose exec -T postgres createdb -U onesecond "$db"
docker compose exec -T postgres pg_restore -U onesecond -d "$db" --single-transaction --exit-on-error < "$dump"
