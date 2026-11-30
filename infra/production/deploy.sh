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
docker compose run --rm --no-deps api npm run migrate:deploy
docker compose up -d --wait api
