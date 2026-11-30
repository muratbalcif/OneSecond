#!/usr/bin/env sh
set -eu
cd "$(dirname "$0")/.."

postgres_bin="${POSTGRES_BIN:-$(pg_config --bindir)}"
workspace="$(mktemp -d /tmp/onesecond-os10.XXXXXX)"
redis_pid=
api_pid=
cleanup() {
    if [ -n "$api_pid" ]; then kill "$api_pid" 2>/dev/null || true; fi
    if [ -n "$redis_pid" ]; then kill "$redis_pid" 2>/dev/null || true; fi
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
"$postgres_bin/createdb" -h 127.0.0.1 -p "$db_port" -U onesecond onesecond_test
redis_port="$(free_port)"
redis-server --bind 127.0.0.1 --port "$redis_port" --save '' --appendonly no > "$workspace/redis.log" 2>&1 &
redis_pid=$!
export DATABASE_URL="postgresql://onesecond@127.0.0.1:$db_port/onesecond_test"
export OS10_TEST_DATABASE_URL="$DATABASE_URL"
export REDIS_URL="redis://127.0.0.1:$redis_port"
npm run migrate:deploy
npm run test:e2e


if [ "${OS10_RUN_LOAD:-0}" = 1 ]; then
    api_port="$(free_port)"
    PORT="$api_port" RATE_LIMIT_ENABLED=false NODE_ENV=test FEATURE_ONLINE_AUTH=false \
        node dist/main.js > "$workspace/api.log" 2>&1 &
    api_pid=$!
    attempt=0
    until curl -fsS "http://127.0.0.1:$api_port/api/v1/health/ready" >/dev/null 2>&1; do
        attempt=$((attempt + 1))
        if [ "$attempt" -ge 25 ]; then cat "$workspace/api.log"; exit 1; fi
        sleep 1
    done
    OS10_LOAD_ORIGIN="http://127.0.0.1:$api_port" node test/load.cjs
fi
