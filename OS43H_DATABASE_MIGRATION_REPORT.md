# OS‑43H.1 Database migration report

PostgreSQL 17.11 verified all 21 migrations on a fresh isolated database. Prisma schema validation succeeded, and the freshly migrated database matched the Prisma datamodel. Historical SQL was preserved. Prisma metadata now reflects timestamp types, database defaults, relation actions and index definitions that the deployed schema already uses. Partial push-token uniqueness remains enforced by historical SQL.

The upgrade fixture first applied the 17 migrations before `20261207120000_os43_admin`, then inserted a synthetic player, wallet balance, currency ledger entry, purchase and existing `season_01`. The actual backup and restore scripts ran through a Docker command shim backed by the disposable local PostgreSQL instance. The test checked backup checksum and collision handling, restored into `restore_os43h`, and migrated both the original populated database and the restored copy through the last four migrations. Existing IDs and values survived. Redeploys found no pending migrations, both upgrade paths matched fresh-install schema, and targeted assertions exercised admin audit immutability and critical index presence.

```sh
cd backend
npm ci
POSTGRES_BIN=/path/to/postgresql17/bin sh test/migration-fresh.sh
```

The test does not measure operational table lock duration, confirm every live index or certify an actual VPS backup. Run preflight against a controlled staging clone and record migration-status output, backup checksum verification, row and balance reconciliation, timings, and recovery duration. Preserve the original backup under restricted ownership. Never run a Prisma reset or restore into the live database. The checked-in compose volume is persistent and must survive image replacement.

Existing tracked archive paths are a release blocker pending owner review. Use `/var/backups/reflexrush` or an approved private backup filesystem for new archives. Do not open historic archives merely to test the backup tooling.
