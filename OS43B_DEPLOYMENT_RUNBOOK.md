# OS-43B Deployment Runbook

These commands are operator steps. OS-43B verification used local fixtures. No deployment or production data write was performed.

## Preflight

1. Put the approved Studio changes in an isolated staging deployment with its own API Worker, Access audience, D1 registry, allowlisted origin, and staging Reflex Rush hostname. Keep smoke-test players and campaigns isolated.
2. Confirm protected network ingress to the Reflex Rush admin prefix. Apply the OS-43A Nginx restriction using a verified Worker egress path or a private equivalent. Verify the platform's actual egress setup before enabling the backend.
3. Register only the necessary Studio actors and Reflex Rush roles. Confirm the HMAC key role ceiling matches those grants. Set the Worker secrets and backend variables described in [OS43B_GATEWAY_SETUP.md](OS43B_GATEWAY_SETUP.md).
4. Check that the expected existing season is present in the target backend. The workspace loads the season list and uses its IDs. `season_01` is neither seeded nor duplicated by the workspace.

## Safe build and dry run

From the MZG Studio root, with the locked dependencies installed:

```sh
pnpm --filter @mzg/admin typecheck
pnpm --filter @mzg/admin test
pnpm --filter @mzg/api test
pnpm --filter @mzg/admin build
pnpm --filter @mzg/api build
pnpm dry-run:admin
pnpm dry-run:api
```

`dry-run:api` needs the repository's generated production Wrangler configuration. `pnpm --filter @mzg/api build` exercises the bundle-only configuration and requires no production bindings. Review the [test matrix](OS43B_TEST_MATRIX.md) for outstanding baseline lint and type-check findings.

## Operator deployment order

1. If OS-43A is not already installed in the target, deploy it with the feature flag off. From the OneSecond checkout, use the existing command and follow the [OS-43A runbook](OS43_DEPLOYMENT_RUNBOOK.md) for backups and database migration checks.

   ```sh
   cd infra/production
   ./deploy.sh --apply
   ```

2. Verify preflight and install the four Worker secrets using the target config. From Studio, use the existing deployment commands only when deploying to the approved production target.

   ```sh
   pnpm deploy:api
   pnpm build:admin
   pnpm deploy:admin
   ```

3. Enable `FEATURE_ADMIN_API=true` in the target backend configuration when ingress and credentials are ready. Recreate the backend container through the existing deployment process so updated environment values are loaded.

   ```sh
   cd infra/production
   docker compose up -d --force-recreate --wait api
   ```

4. Sign in through Cloudflare Access and open **Applications → Reflex Rush**. Read permissions, dashboard, and health. Confirm DB and Redis health and verify the existing season ID and code. Confirm a valid Studio identity without a Reflex Rush grant receives a denial. Confirm that existing Studio dashboard, legal workflows, and purchase tools still load.
5. Exercise confirmed mutations in staging only. Use a dedicated test player and test season. Check actor ID, role, reason and outcome in the audit log, then verify a repeated idempotency key does not duplicate a grant.

## Rollback and rotation

- Disable `FEATURE_ADMIN_API` and recreate the backend target if urgent containment is needed. A previous Studio deployment can remove the workspace and forwarding route. Existing backend audit and idempotency records can remain in place.
- For planned rotation, add the new `ADMIN_API_KEYS` entry first, finish or reconcile pending mutation retries, then set the new Worker key ID and secret together. Verify signed reads and retire the previous key. If a credential is suspected compromised, remove its backend key entry immediately.
- Server-side rewarded daily limits apply upon ad configuration publish. Do not rely on other remotely published ad or mini-game settings until the Godot consumer ships. Use an Android and an iOS staging build independently to verify client-side effect when that integration is available.
