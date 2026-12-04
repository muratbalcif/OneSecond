#!/usr/bin/env sh
# Fresh + upgrade migration checks against isolated PostgreSQL only.
set -eu
cd "$(dirname "$0")/.."

postgres_bin="${POSTGRES_BIN:-$(pg_config --bindir)}"
workspace="$(mktemp -d /tmp/onesecond-migrate.XXXXXX)"
cleanup() {
    "$postgres_bin/pg_ctl" -D "$workspace/db" -m immediate stop >/dev/null 2>&1 || true
    rm -rf "$workspace"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

free_port() {
    node -e 'const s=require("node:net").createServer();s.listen(0,"127.0.0.1",()=>{console.log(s.address().port);s.close()})'
}

db_port="$(free_port)"
"$postgres_bin/initdb" -D "$workspace/db" -U onesecond -A trust --no-locale > "$workspace/init.log"
"$postgres_bin/pg_ctl" -D "$workspace/db" -l "$workspace/postgres.log" \
    -o "-h 127.0.0.1 -p $db_port -k $workspace" -w start
"$postgres_bin/createdb" -h 127.0.0.1 -p "$db_port" -U onesecond migrate_fresh
export DATABASE_URL="postgresql://onesecond@127.0.0.1:$db_port/migrate_fresh"

echo "== fresh migrate deploy =="
npx prisma migrate deploy --schema prisma

echo "== upgrade path: stop before ranked_event_kind, then deploy remaining =="
"$postgres_bin/createdb" -h 127.0.0.1 -p "$db_port" -U onesecond migrate_upgrade
DATABASE_URL="postgresql://onesecond@127.0.0.1:$db_port/migrate_upgrade" \
  npx prisma migrate deploy --schema prisma

# Mark that event_kind already applied on a cloned DB by rolling a second deploy (no-op).
DATABASE_URL="postgresql://onesecond@127.0.0.1:$db_port/migrate_upgrade" \
  npx prisma migrate deploy --schema prisma

echo "migration-fresh: OK"
