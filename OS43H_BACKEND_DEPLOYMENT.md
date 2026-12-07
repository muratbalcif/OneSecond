# OS‑43H.1 Backend deployment runbook

**Operator procedure. The audit decision is NO-GO.** Run on staging after the applicable approvals. Preserve the existing Compose project, mounted secrets, PostgreSQL volume, Redis and Nginx configuration. The repository default is host loopback 3501 to container 3500. Retain a verified host-specific override and corresponding Nginx target.

## Backup, update and candidate rollout

Before changing images, record the active Git revision, image and installed Nginx file in the change record. Provide `APPROVED_RELEASE_SHA` and `PUBLIC_API_BASE_URL` from the approved release record. Run with a shell that can manage the existing Docker Compose project. Before running the block, review the local changes and confirm the intended upstream branch, database volume, private backup target, time synchronization, and configured values. The key verification window is five minutes in either direction.

```sh
set -eu
cd /opt/reflexrush/infra/production
: "${APPROVED_RELEASE_SHA:?Set the approved release commit}"
: "${PUBLIC_API_BASE_URL:?Set the existing HTTPS API origin}"
docker compose config --quiet
git status --short
git rev-parse HEAD
api_id=$(docker compose ps -q api)
previous_image=$(docker inspect --format '{{.Image}}' "$api_id")
image_ref=$(docker inspect --format '{{.Config.Image}}' "$api_id")
rollback_ref="onesecond-api:rollback-$(date -u +%Y%m%dT%H%M%SZ)"
docker image tag "$previous_image" "$rollback_ref"
printf 'Record rollout image and rollback tag: %s %s\n' "$image_ref" "$rollback_ref"
sudo install -d -m 0700 -o "$(id -un)" -g "$(id -gn)" /var/backups/reflexrush
backup="/var/backups/reflexrush/onesecond-$(date -u +%Y%m%dT%H%M%SZ).dump"
./backup.sh "$backup"
(cd "$(dirname "$backup")" && shasum -a 256 -c "$(basename "$backup").gz.sha256")
git pull --ff-only
test "$(git rev-parse HEAD)" = "$APPROVED_RELEASE_SHA"
docker compose config --quiet
docker compose build api
docker compose run --rm --no-deps api npm run migrate:deploy
docker compose run --rm --no-deps api npx prisma migrate status --schema prisma
docker compose up -d --no-build --no-deps --wait api
api_bind=$(docker compose port api 3500)
curl -fsS "http://${api_bind}/api/v1/health/live"
curl -fsS "http://${api_bind}/api/v1/health/ready"
curl -fsS "${PUBLIC_API_BASE_URL%/}/api/v1/config" | jq -e '.features.FEATURE_ADMIN_API == false'
```

Check the dirty-worktree result before proceeding and stop on unrelated changes. First rollout keeps `FEATURE_ADMIN_API=false`. Rehearse the backup in separate staging storage using `./restore.sh /absolute/path/onesecond-TIMESTAMP.dump.gz restore_os43h`. Validate its contents and schema before retiring it under the staging retention policy.

## Admin activation

Keep public ingress denied. Merge only the scoped admin location into the installed Nginx site. Keep the existing cert files, hostname, upstream port and purchase routing. Allow only a verified dedicated Worker egress or approved private relay. Check the exact requests for query-string and raw-body fidelity. Validate and reload Nginx. Check denial from outside the ingress path, including case variants and prefix siblings. A publicly reachable fallback to Nest is a stop condition.

```sh
sudo nginx -t
sudo systemctl reload nginx
curl -sS -o /dev/null -w '%{http_code}\n' "${PUBLIC_API_BASE_URL%/}/api/v1/admin/health"
```

Provision the four dedicated Worker secrets using `pnpm --filter @mzg/api exec wrangler secret put NAME` in the approved Studio environment. Set `ADMIN_API_KEYS` through the existing VPS private environment file. After staging authorization checks, operator approval and environment review, set `FEATURE_ADMIN_API=true` there and recreate only the API.

```sh
docker compose up -d --no-build --no-deps --force-recreate --wait api
```

From a least-privileged approved Studio account verify signed health, permissions and read-only `season_01`. Verify cross-app denial and rejection of an unsigned request on the restricted route. Run write-path verification on synthetic staging players and seasons. For an ambiguous mutation timeout, check the audit and affected domain records before using a different idempotency key.

## Rollback

First close admin ingress and disable the admin API. Use the exact image reference and saved rollback tag recorded above. Recheck public readiness, suspension enforcement and existing purchases. Older binaries may fail to enforce newer suspension rules. Keep traffic restricted if required enforcement cannot be preserved.

```sh
: "${image_ref:?Set the recorded Compose image reference}"
: "${rollback_ref:?Set the recorded rollback tag}"
docker image tag "$rollback_ref" "$image_ref"
docker compose up -d --no-build --no-deps --force-recreate --wait api
api_bind=$(docker compose port api 3500)
curl -fsS "http://${api_bind}/api/v1/health/ready"
```

Leave additive schema changes in place. Investigate data recovery on a private isolated restore. Escalate any failed migration with its recorded migration name and database health evidence before changing migration state.
