#!/usr/bin/env sh
set -eu
cd "$(dirname "$0")"
if [ "${1:-}" != "--apply" ]; then
    echo "Pass --apply to build, migrate and start the confirmed target." >&2
    exit 2
fi
docker compose config --quiet
docker compose build api
docker compose up -d --wait postgres redis
# Pre-migrate backup (skip with SKIP_BACKUP=1 only for throwaway environments).
if [ "${SKIP_BACKUP:-0}" != "1" ]; then
    stamp="$(date -u +%Y%m%dT%H%M%SZ)"
    backup_dir="${BACKUP_DIR:-/var/backups/reflexrush}"
    mkdir -p "$backup_dir"
    chmod 700 "$backup_dir"
    ./backup.sh "$backup_dir/onesecond-predeploy-$stamp.dump"
fi
docker compose run --rm --no-deps api npm run migrate:deploy
docker compose up -d --wait api
