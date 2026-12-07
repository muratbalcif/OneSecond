# OS-43H.2 — Integration Checklist

Tick every box before following the [deployment runbook](OS43H_ADMIN_DEPLOYMENT.md). Anything unticked keeps the decision at **NO-GO**.

## Code and release

- [x] Gateway signs RRADMIN1 exactly as the backend verifies (unit test and real-backend e2e)
- [x] Replay, idempotency, RBAC and allowlist behaviour proven against the real backend
- [x] No mock data, dead controls or missing routes in the Reflex Rush workspace
- [x] No secrets in the admin bundle
- [x] `pnpm lint && pnpm typecheck && pnpm test` and the Playwright suite pass
- [ ] Studio branch `os43b-reflex-rush-admin` with the OS-43C and OS-43H.2 changes committed, reviewed and merged to `main`
- [ ] OneSecond backend OS-43C and OS-43E.1 changes committed and released, and the OS-43H.1 backend audit moved to GO

## Backend (OneSecond VPS)

- [ ] `FEATURE_ADMIN_API=true` and an `ADMIN_API_KEYS` entry dedicated to the Studio gateway, roles capped to those bound in Studio
- [ ] Admin network path chosen and verified: Cloudflare Tunnel (recommended) or Cloudflare IP ranges on `/api/v1/admin`; `/internal/v1/` still private
- [ ] Database backed up before the backend release

## Cloudflare

- [ ] Access application for `admin.mzgstudio.com`; `ADMIN_ACCESS_ISSUER` and `ADMIN_ACCESS_AUDIENCE` set on the admin Worker
- [ ] Access application for `api.mzgstudio.com`; `ACCESS_ISSUER` and `ACCESS_AUDIENCE` set in the production config
- [ ] Admin SPA requests to the API carry `Cf-Access-Jwt-Assertion` (no `401 UNAUTHORIZED` after sign-in)
- [ ] `RATE_LIMIT_SALT` set on the API Worker
- [ ] `REFLEX_RUSH_ADMIN_ORIGIN`, `REFLEX_RUSH_ADMIN_KEY_ID`, `REFLEX_RUSH_ADMIN_SECRET` and `REFLEX_RUSH_ADMIN_ROLE_BINDINGS` set as secrets, not vars
- [ ] Each staff member has an active D1 `admin_users` row and an explicit Reflex Rush role binding
- [ ] D1 backed up

## After deployment (read-only)

- [ ] `GET https://api.mzgstudio.com/api/v1/health` returns ok
- [ ] Reflex Rush Overview loads backend health and labelled metrics
- [ ] Seasons shows `season_01` once with no write request
- [ ] Backend audit log shows the Studio actor for those reads
- [ ] Rollback commands rehearsed and the role-binding cut-off understood

## Follow-ups (not release-blocking)

- [ ] Review and raise the Studio allowlist pin from 95 to 103 to expose the OS-43E.1 ad and notification operations, then build their screens
