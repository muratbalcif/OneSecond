# OS-43H.2 — MZG Studio Admin Deployment Runbook

Do not run any of this until every item in the [integration checklist](OS43H_INTEGRATION_CHECKLIST.md) is ticked. Run from the Studio repository root on `main` after the Reflex Rush branch is merged. Commands that change production are marked **(writes)**.

## 1. Pre-flight (local, no production changes)

```bash
pnpm install --frozen-lockfile
```

```bash
pnpm lint && pnpm typecheck && pnpm test
```

```bash
pnpm --filter @mzg/admin exec playwright test
```

```bash
pnpm validate:production --verify-account
```

```bash
pnpm dry-run:api
```

```bash
pnpm dry-run:admin
```

## 2. D1 backup

```bash
bash scripts/backup-d1.sh DB "d1-backup-$(date -u +%Y%m%dT%H%M%SZ).sql"
```

Keep the file off the repository (the script writes it with mode 600). To test a restore locally only:

```bash
bash scripts/restore-d1-local.sh <backup.sql> <new-local-directory>
```

## 3. D1 migrations (writes)

Reflex Rush adds no D1 migration; this applies any pending Studio migrations.

```bash
pnpm --dir apps/api exec wrangler d1 migrations list DB --remote --config ../../infra/cloudflare/production.wrangler.jsonc
```

```bash
pnpm --dir apps/api exec wrangler d1 migrations apply DB --remote --config ../../infra/cloudflare/production.wrangler.jsonc
```

## 4. Worker secrets (writes)

Each command prompts for the value; never pass it on the command line.

```bash
cd apps/api && pnpm exec wrangler secret put REFLEX_RUSH_ADMIN_ORIGIN --config ../../infra/cloudflare/production.wrangler.jsonc
```

```bash
cd apps/api && pnpm exec wrangler secret put REFLEX_RUSH_ADMIN_KEY_ID --config ../../infra/cloudflare/production.wrangler.jsonc
```

```bash
cd apps/api && pnpm exec wrangler secret put REFLEX_RUSH_ADMIN_SECRET --config ../../infra/cloudflare/production.wrangler.jsonc
```

```bash
cd apps/api && pnpm exec wrangler secret put REFLEX_RUSH_ADMIN_ROLE_BINDINGS --config ../../infra/cloudflare/production.wrangler.jsonc
```

Check names only (no values are printed):

```bash
cd apps/api && pnpm exec wrangler secret list --config ../../infra/cloudflare/production.wrangler.jsonc
```

Set the same key ID and secret in the OneSecond backend `ADMIN_API_KEYS` before step 7.

## 5. API deployment (writes)

Preferred: run the **Deploy API** GitHub workflow (`workflow_dispatch` on `main`). It lints, type-checks, tests, verifies the account, dry-runs, applies D1 migrations and deploys. Manual equivalent:

```bash
pnpm deploy:api
```

## 6. Admin deployment (writes)

```bash
pnpm --filter @mzg/admin build
```

```bash
pnpm deploy:admin
```

## 7. Health verification

```bash
curl -fsS https://api.mzgstudio.com/api/v1/health
```

Expect `{"ok":true}`. Then open `https://admin.mzgstudio.com`, sign in through Access, and confirm the dashboard loads with your Studio role.

## 8. Gateway connectivity verification (read-only)

Signed in as a staff member bound in `REFLEX_RUSH_ADMIN_ROLE_BINDINGS`:

1. Open **Applications → Reflex Rush → Overview**. Backend health and metrics load; missing metrics show as unavailable.
2. Open **Seasons**. `season_01` appears once and no write request is made.
3. In the browser network panel, Reflex Rush calls return 200. Interpret failures as follows:
   - `RR_PERMISSION_DENIED`: no role binding.
   - `RR_GATEWAY_UNAVAILABLE`: a secret is missing or malformed.
   - `RR_UPSTREAM_UNAVAILABLE` or `RR_UPSTREAM_TIMEOUT`: the network path or nginx.
   - `ADMIN_SIGNATURE_INVALID` or `ADMIN_KEY_UNKNOWN`: a key mismatch.
4. On the backend, confirm the requests appear in the admin audit log with the Studio actor ID.

Do not run any mutation as part of verification.

## 9. Rollback

- Admin Worker (writes):

```bash
pnpm --filter @mzg/admin exec wrangler rollback --config wrangler.jsonc
```

- API Worker (writes):

```bash
pnpm --dir apps/api exec wrangler rollback --config ../../infra/cloudflare/production.wrangler.jsonc
```

- To cut the gateway off immediately without a redeploy, remove the binding for the affected actor (or replace `REFLEX_RUSH_ADMIN_ROLE_BINDINGS` with `{}`). On the backend, remove the key from `ADMIN_API_KEYS` or set `FEATURE_ADMIN_API=false`.
- D1 has no Reflex Rush schema to roll back. Restore from the step 2 backup only for an unrelated Studio migration failure, after review.
