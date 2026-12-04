# OS-25 — Production Runbook

Target host path: `/opt/reflexrush/infra/production`  
Compose services: API, PostgreSQL, Redis  
Host API port: **3601**  
Public API: `https://reflexrush-api.mzgstudio.com/api/v1`

**This document does not authorize production changes.** Apply only with explicit ops approval.

## 1. Pre-deploy

1. Confirm no other VPS apps will be touched.
2. Take PostgreSQL backup:

```bash
cd /opt/reflexrush/infra/production
umask 077
BACKUP_DIR=/var/backups/reflexrush RETENTION_DAYS=14 ./backup.sh
```

3. Verify checksum file `*.dump.gz.sha256`.
4. Confirm `.env` secrets are **not** being overwritten by deploy.
5. Confirm Postgres/Redis are bound to internal network only.

## 2. Deploy

```bash
cd /opt/reflexrush/infra/production
bash deploy.sh --apply
```

Deploy script: build API image → wait Postgres/Redis → **pre-migrate backup** → `migrate:deploy` → up API.  
(`SKIP_BACKUP=1` only for disposable environments.)  
Do **not** use systemd or host `npm` for the API process.

Dockerfile expectations: `USER node`, COPY `--chown=node:node`, readable `package.json` + Prisma migrations (avoids prior EACCES).

## 3. Post-deploy checks

```bash
curl -fsS https://reflexrush-api.mzgstudio.com/api/v1/health/ready
curl -fsS https://reflexrush-api.mzgstudio.com/api/v1/config | head
docker compose logs --tail=200 api
```

Watch for: migration errors, Redis connection errors, purchase grant signature failures, push drain `FCM_CREDENTIALS_MISSING` (expected until ADC configured).

## 4. Backup & restore drill

Restore **only** into a new database name starting with `restore_`:

```bash
./restore.sh /var/backups/reflexrush/onesecond-YYYYMMDDT....dump.gz restore_20261204
```

Never restore onto the live `onesecond` database as a test.

## 5. Edge routing for purchase grants

Nginx must proxy public `/api/v1/` **and** allowlisted `/internal/v1/` (see `nginx.conf.example`). MZG posts to `{grant_base_url}/internal/v1/purchases/grant|revoke`. Set production `purchase_applications.grant_base_url` (e.g. `https://reflexrush-api.mzgstudio.com`) only after the internal location is live and IP-restricted.

## 6. Cloudflare D1 (MZG purchase ledger)

- Export/backup D1 via Wrangler on a schedule (ops).
- Document restore to a **staging** D1 database before any destructive migration.
- Purchase grant HMAC secrets remain in MZG + Reflex Rush env; rotate with dual-write window.

## 7. Migration failure / rollback

| Failure | Action |
|---|---|
| migrate:deploy fails mid-way | Leave API on previous image; fix migration (additive only); do not rewrite applied migrations |
| App boot crash after migrate | Roll back API container image; DB additive migrations usually remain (forward-fix) |
| Data corruption suspected | Stop writes; restore latest good backup into staging; compare; only then plan cutover |

Additive migrations are preferred; destructive changes need explicit expand/contract plan.

## 8. Feature flags

Flip only via production env / config service with change ticket. Suggested order:

1. `FEATURE_ONLINE_AUTH`
2. Leaderboards + `FEATURE_CLOUD_SYNC`
3. `FEATURE_RANKED_PLAY`
4. `FEATURE_ONLINE_DAILY_CHALLENGES`
5. `FEATURE_FRIENDS` → `FEATURE_DUELS`
6. `FEATURE_SEASONS`
7. Monetization / purchase verification / ads flags

When a flag is off, clients must not spam failing APIs (gate on `/config` features).

## 9. First season (Neon Awakening)

Never auto-start on migrate. Authorized ops only:

```bash
docker compose exec api node dist/seasons/ops-seasons.js create --number 1 --code season_01 \
  --title-key OS24_SEASON_TITLE_01 --description-key OS24_SEASON_DESC_01
docker compose exec api node dist/seasons/ops-seasons.js schedule --id <uuid> --starts <ISO> --ends <ISO>
# ends = starts + 30 days
docker compose exec api node dist/seasons/ops-seasons.js status --id <uuid>
docker compose exec api node dist/seasons/ops-seasons.js activate --id <uuid>
```

Verify: reward config, ranked tickets carry `season_id`, season-1 RP carry-over, leaderboards readable.

## 10. Push credentials

Set Firebase Admin ADC / `GOOGLE_APPLICATION_CREDENTIALS` for the API container. Until then outbox rows stay `BLOCKED` — do not treat as successful delivery.

For RTDN: set `GOOGLE_RTDN_OIDC_AUDIENCE` to the full HTTPS webhook URL and optionally `GOOGLE_RTDN_OIDC_EMAILS`.

## 11. Monitoring

- Health / readiness endpoints
- Structured logs with request correlation where present
- Alert on: DB/Redis errors, purchase verify/grant failures, season finalization failures, push drain failures
- Avoid new paid APM unless ops opts in

## 12. Account deletion

In-app + `DELETE` player API schedules/deletes Firebase identity and cascades player data. Confirm Play / App Store console account-deletion URLs point at the supported flow.
