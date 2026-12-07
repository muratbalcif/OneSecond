# OS-43H.2 — MZG Studio Admin Production Audit (Reflex Rush)

**Decision — NO-GO.** The Studio code is releasable: every gateway, RBAC, contract and frontend check below passed, including a gateway-to-real-backend run. What blocks release is environment work no code change can settle, listed under [Blockers](#blockers). Nothing was deployed, no secret was read, and no production data, notification, season or configuration was touched.

Scope: `muratbalcif/mzgstudio` branch `os43b-reflex-rush-admin` (commit `86bc0e7` plus the uncommitted OS-43C and OS-43H.2 changes) against `muratbalcif/OneSecond` `backend/` with the uncommitted OS-43E.1 changes.

## Gateway

| Check | Evidence | Result |
| --- | --- | --- |
| Exact RRADMIN1 compatibility | `gateway.ts` canonical string `RRADMIN1\ntimestamp\nnonce\nMETHOD\npath+query\nsha256(body)\nactor\nrole` matches `admin-auth.ts` `canonical()` field for field. Unit test recomputes the HMAC independently; the cross-repo e2e is accepted by the real `AdminGuard`. | Pass |
| Raw body and query signing | Body is hashed from the exact `ArrayBuffer` that is forwarded. Fetch and the signature share one `URL` serialization (no `URLSearchParams` re-encoding). The backend signs `request.originalUrl`; nginx `proxy_pass` has no URI part, so the path reaches Node unchanged. | Pass |
| Fresh timestamp and nonce | Unix seconds per request and 16 random bytes from `crypto.getRandomValues`. Replay of a used nonce returns `401 ADMIN_REPLAY` in the e2e. | Pass |
| Cloudflare Access JWT | API Worker: `jose.jwtVerify` with RS256 only, issuer pinned to `*.cloudflareaccess.com`, audience required, `exp`/`sub`/`email` required, then an active D1 `admin_users` row. Admin SPA Worker verifies separately with `ADMIN_ACCESS_ISSUER`/`ADMIN_ACCESS_AUDIENCE`. | Pass in code; live Access apps are an operator check |
| Actor and role propagation | Actor is the D1 `admin_users.id`. Role comes only from the `REFLEX_RUSH_ADMIN_ROLE_BINDINGS` secret and must be a contract role. No binding returns `403 RR_PERMISSION_DENIED`. The backend additionally caps the role by the key's allowed roles. | Pass |
| Endpoint allowlist | `matchOperation` matches only the 95 generated operations with typed path segments (UUID, section, domain, version). The generator refuses to change the count without review. | Pass |
| App-scoped RBAC | `mayCall` checks the operation's roles and, for config writes, the per-domain role (GAME_ADMIN: minigames, ads, bots, ai; MARKETING_MANAGER: ads; SUPER_ADMIN: all). Studio roles (`canWrite`) are not applied to Reflex Rush paths, so a Studio editor gets no Reflex Rush power without a binding. | Pass |
| Idempotency forwarding | Mutations require an `Idempotency-Key` (8–96 chars) and forward it unchanged; `Idempotent-Replay` is exposed back. The e2e shows a replay and `IDEMPOTENCY_KEY_REUSED`. The UI reuses the key on retry. | Pass |
| Timeout and errors | 15 s abort; `504 RR_UPSTREAM_TIMEOUT`, `502 RR_UPSTREAM_UNAVAILABLE`, redirects and non-JSON become `502 RR_UPSTREAM_RESPONSE`. Upstream error codes pass only if they match `^[A-Z][A-Z0-9_]{1,79}$`. | Pass |
| Secret isolation | Secrets exist only as Worker secrets. Responses drop credential-like keys and any reflected secret, signature or Access JWT. The built admin bundle contains no secret names, private keys, `RRADMIN1` or HMAC code. `PURCHASE_GRANT_SECRET` is not used by the gateway. | Pass |

## Admin modules

All 16 required pages exist (Overview, Players, Seasons, Ranked, Duels, Mini Games, Challenges, Bots and AI, Economy, Purchases, Advertisements, Notifications, Analytics, Moderation, Configuration, Audit Logs), plus AI & Matchmaking and Competitive Integrity.

- A static scan found all 74 route references in the workspace in the generated contract. A missing one would make `operation(...)` undefined at runtime.
- No mock data, sample fixtures, `Math.random`, fake success paths, `alert()` or empty click handlers in `apps/admin/src/reflex-rush`.
- Unsupported operations are shown as notices, not controls: duel management, bot editing beyond status, ad revenue and impressions, the client-applied config version.
- Applications and the Games product row both open the same workspace route; there is no second implementation.
- The OS-43E.1 backend routes (ad transactions, SSV failures, reconciliation, compatibility, ads kill switch, worker runs, dead letters) are **not exposed** in Studio. The allowlist still pins 95 operations, so they are unreachable rather than half-wired.

## Fixed during this audit

- **Lint blocked CI and the API deploy workflow.** `deploy-api.yml` and `ci.yml` run `pnpm lint` first; it failed with five `no-unused-vars` errors in the purchases module. The names are deliberately unused: the destructuring strips the encrypted purchase token from responses. `eslint.config.mjs` now ignores `_`-prefixed names, the standard option. Code is unchanged; `pnpm lint` passes.

## Blockers

1. **Backend ingress.** `infra/production/nginx.conf.example` has `deny all` on `/api/v1/admin` with the allow line commented out. Cloudflare Workers have no dedicated egress IP to allowlist, so the gateway cannot reach the backend as configured. Choose and verify one path: a Cloudflare Tunnel to the VPS, or allowing Cloudflare's published IP ranges with HMAC as the real control. The OS-43B runbook flagged this; it remains open.
2. **Production secrets and grants unverified.** `REFLEX_RUSH_ADMIN_ORIGIN`, `_KEY_ID`, `_SECRET`, `_ROLE_BINDINGS` on the API Worker and the matching `ADMIN_API_KEYS` entry on the backend must be set and cross-checked. The dry run shows they are not in plain vars, as intended. Whether they exist could not be checked without production access.
3. **Cloudflare Access on `api.mzgstudio.com`.** The API Worker needs a `Cf-Access-Jwt-Assertion` with the API application's audience on cross-origin calls from the admin SPA. Confirm both Access applications and that the SPA's credentialed requests carry the assertion.
4. **Backend release.** The OneSecond OS-43H.1 audit is NO-GO, and the OS-43C and OS-43E.1 backend changes are uncommitted. Studio must not be pointed at a backend that has not passed its own gate.
5. **Unmerged Studio work.** The Reflex Rush workspace is on `os43b-reflex-rush-admin`, with OS-43C and this audit's fix uncommitted. `deploy-api.yml` only runs from `main`.

Related: [Cloudflare configuration](OS43H_CLOUDFLARE_CONFIGURATION.md), [deployment](OS43H_ADMIN_DEPLOYMENT.md), [tests](OS43H_ADMIN_TEST_MATRIX.md), [checklist](OS43H_INTEGRATION_CHECKLIST.md).
