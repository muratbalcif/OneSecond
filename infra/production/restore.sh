#!/usr/bin/env sh
# Restore a backup into a NEW database named restore_* (never the live DB).
# Usage: ./restore.sh /absolute/path/onesecond-....dump.gz restore_YYYYMMDD
set -eu
dump="${1:?Specify the absolute path to the dump (.dump or .dump.gz)}"
db="${2:?Specify a new staging database starting with restore_}"
case "$db" in restore_?*) ;; *) echo 'Use a new restore_ database.' >&2; exit 2 ;; esac
case "$db" in *[!a-z0-9_]*) echo 'Invalid database name.' >&2; exit 2 ;; esac
case "$dump" in /*) ;; *) echo 'Use an absolute dump path.' >&2; exit 2 ;; esac
test "${#db}" -le 63
test -s "$dump"
cd "$(dirname "$0")"

if [ -f "${dump}.sha256" ]; then
    echo 'Verifying checksum...'
    (cd "$(dirname "$dump")" && shasum -a 256 -c "$(basename "$dump").sha256")
fi

workdir="$(mktemp -d)"
trap 'rm -rf "$workdir"' EXIT
plain="$workdir/restore.dump"
case "$dump" in
  *.gz) gzip -dc "$dump" > "$plain" ;;
  *) cp "$dump" "$plain" ;;
esac

docker compose exec -T postgres createdb -U onesecond "$db"
docker compose exec -T postgres pg_restore -U onesecond -d "$db" --single-transaction --exit-on-error < "$plain"
echo "Restored into $db (live onesecond database untouched)."
