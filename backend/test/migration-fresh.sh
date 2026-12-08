#!/usr/bin/env sh
# Fresh + upgrade migration checks against isolated PostgreSQL only.
set -eu
cd "$(dirname "$0")/.."

postgres_bin="${POSTGRES_BIN:-$(pg_config --bindir)}"
workspace="$(mktemp -d /tmp/onesecond-migrate.XXXXXX)"
repository="$(cd .. && pwd)"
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

echo "== fresh migration and Prisma drift =="
npx prisma validate --schema prisma
npx prisma migrate deploy --schema prisma
fresh_url="$DATABASE_URL"
drift_status=0
drift() {
    result=0
    npx prisma migrate diff --from-url "$1" --to-schema-datamodel prisma --script --exit-code || result=$?
    case "$result" in
        0) echo "Prisma datamodel drift: none" ;;
        2) echo "Prisma datamodel drift detected (see SQL above)"; drift_status=1 ;;
        *) return "$result" ;;
    esac
}
drift "$fresh_url"

echo "== pre-OS-43 upgrade with existing player, wallet, purchase and season =="
"$postgres_bin/createdb" -h 127.0.0.1 -p "$db_port" -U onesecond onesecond
export DATABASE_URL="postgresql://onesecond@127.0.0.1:$db_port/onesecond"
mkdir -p "$workspace/prior/migrations"
cp prisma/*.prisma "$workspace/prior/"
cp prisma/migrations/migration_lock.toml "$workspace/prior/migrations/"
for migration in prisma/migrations/*/; do
    name="$(basename "$migration")"
    case "$name" in
        20261207120000_os43_admin) break ;;
        *) cp -R "${migration%/}" "$workspace/prior/migrations/" ;;
    esac
done
npx prisma migrate deploy --schema "$workspace/prior"

"$postgres_bin/psql" "$DATABASE_URL" -X -v ON_ERROR_STOP=1 <<'SQL'
INSERT INTO "Player" (id,"publicCode")
VALUES ('268702fd-b17d-41bc-9fee-745e7210e044','OS-QA2345');
INSERT INTO "CurrencyWallet" ("playerId",balance,revision,"updatedAt")
VALUES ('268702fd-b17d-41bc-9fee-745e7210e044',120,1,now());
INSERT INTO "CurrencyTransaction" (id,"playerId","transactionType",amount,"sourceType","sourceId")
VALUES ('fixture-ledger','268702fd-b17d-41bc-9fee-745e7210e044','EARN',120,'store','fixture-purchase');
INSERT INTO "StoreProduct" (id,platform,"productType","updatedAt")
VALUES ('fixture-product','android','CONSUMABLE',now());
INSERT INTO "MonetizationPurchase" (id,"playerId","productId",platform,"transactionId",status,"updatedAt")
VALUES ('edec05ee-1174-48d8-bbb2-dc71ac91fb55','268702fd-b17d-41bc-9fee-745e7210e044','fixture-product','android','fixture-purchase','VERIFIED',now());
INSERT INTO "CompetitiveSeason" (id,"nameKey","seasonNumber","code","titleKey","descriptionKey","startsAt","endsAt",status)
VALUES ('c0c74fbd-143a-4315-9d49-447b9b4f4491','SEASON_01',1,'season_01','SEASON_01_TITLE','SEASON_01_DESC',
        '2026-11-01','2027-01-01','ACTIVE');
SQL

snapshot() {
    "$postgres_bin/psql" "$1" -XAt -v ON_ERROR_STOP=1 <<'SQL'
SELECT p.id,p."publicCode",w.balance,w.revision,t.amount,m.id,m.status,s.id,s.code,s.status
FROM "Player" p JOIN "CurrencyWallet" w ON w."playerId"=p.id
JOIN "CurrencyTransaction" t ON t."playerId"=p.id AND t.id='fixture-ledger'
JOIN "MonetizationPurchase" m ON m."playerId"=p.id
CROSS JOIN "CompetitiveSeason" s WHERE p."publicCode"='OS-QA2345' AND s.code='season_01';
SQL
}
before="$(snapshot "$DATABASE_URL")"
test -n "$before"

# Exercise the production scripts unchanged against this disposable cluster only.
# Translate their Docker exec wrapper into the native PostgreSQL 17 fixture tools.
mkdir "$workspace/bin"
cat > "$workspace/bin/docker" <<'SHIM'
#!/usr/bin/env sh
set -eu
test "$1 $2 $3 $4" = "compose exec -T postgres"
shift 4
tool="$1"; shift
case "$tool" in pg_dump|createdb|pg_restore) exec "$OS43H_POSTGRES_BIN/$tool" "$@";; *) exit 2;; esac
SHIM
chmod 700 "$workspace/bin/docker"
export OS43H_POSTGRES_BIN="$postgres_bin" PGHOST=127.0.0.1 PGPORT="$db_port" BACKUP_DIR="$workspace" RETENTION_DAYS=14
PATH="$workspace/bin:$PATH" "$repository/infra/production/backup.sh" "$workspace/before.dump"
if PATH="$workspace/bin:$PATH" "$repository/infra/production/backup.sh" "$workspace/before.dump"; then
    echo "Backup unexpectedly overwrote a fixture." >&2
    exit 1
fi
PATH="$workspace/bin:$PATH" "$repository/infra/production/restore.sh" "$workspace/before.dump.gz" restore_os43h
restore_url="postgresql://onesecond@127.0.0.1:$db_port/restore_os43h"
test "$(snapshot "$restore_url")" = "$before"

for target in "$DATABASE_URL" "$restore_url"; do
    DATABASE_URL="$target" npx prisma migrate deploy --schema prisma
    DATABASE_URL="$target" npx prisma migrate deploy --schema prisma
    npx prisma migrate diff --from-url "$fresh_url" --to-url "$target" --exit-code
    test "$(snapshot "$target")" = "$before"
done

"$postgres_bin/psql" "$DATABASE_URL" -X -v ON_ERROR_STOP=1 <<'SQL'
DO $guard$
BEGIN
  IF NOT EXISTS (SELECT FROM pg_trigger WHERE NOT tgisinternal AND tgrelid='"AdminAuditLog"'::regclass)
    OR to_regclass('"AnalyticsEvent_occurredAt_playerId_id_idx"') IS NULL
    OR to_regclass('"RankedRatingCorrection_requestKeyHash_key"') IS NULL
    OR to_regclass('"ManagedChallengeAttempt_challengeId_playerId_idempotencyKey_key"') IS NULL
  THEN RAISE EXCEPTION 'Release index or audit trigger is missing';
  END IF;
END
$guard$;
SQL
test "$drift_status" -eq 0
echo "migration-fresh: matching deployed schemas, populated upgrade, and backup/restore verified"
