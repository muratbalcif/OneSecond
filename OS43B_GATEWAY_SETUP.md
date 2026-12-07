# OS-43B Gateway Setup

Reflex Rush management requests enter the existing MZG Studio **API Worker** at `/api/v1/admin/applications/reflex-rush/*`. The separate Admin Worker continues serving the protected Studio UI. Configure the API Worker in the Studio checkout and the Reflex Rush backend in the OneSecond checkout.

## Studio API Worker bindings

| Binding | Required value |
| --- | --- |
| `REFLEX_RUSH_ADMIN_ORIGIN` | HTTPS Reflex Rush origin without a trailing slash, path, query, or user info. |
| `REFLEX_RUSH_ADMIN_KEY_ID` | Dedicated backend key ID matching `^[a-z0-9][a-z0-9_-]{2,31}$`. |
| `REFLEX_RUSH_ADMIN_SECRET` | Dedicated HMAC secret of at least 32 characters, matching the backend key entry. Generate 32 random bytes and encode as hex. |
| `REFLEX_RUSH_ADMIN_ROLE_BINDINGS` | JSON object mapping active Studio `admin_users.id` values to explicit OS-43A roles. Example structure `{"00000000-0000-4000-8000-000000000001":"ANALYTICS_VIEWER"}`. |
| `ACCESS_ISSUER`, `ACCESS_AUDIENCE` | Existing API Worker Access token issuer and API application audience. |
| `ADMIN_ORIGIN`, `API_HOST`, `RATE_LIMIT_SALT` | Existing Studio origin, API hostname, and server-side rate limit salt. |

Set all four `REFLEX_RUSH_ADMIN_*` bindings as secrets on the **API Worker** using the selected Wrangler configuration. Use separate input files provisioned through the team's secret manager or enter each value at the Wrangler prompt.

```sh
cd apps/api
pnpm exec wrangler secret put REFLEX_RUSH_ADMIN_ORIGIN --config ../../infra/cloudflare/production.wrangler.jsonc
pnpm exec wrangler secret put REFLEX_RUSH_ADMIN_KEY_ID --config ../../infra/cloudflare/production.wrangler.jsonc
pnpm exec wrangler secret put REFLEX_RUSH_ADMIN_SECRET --config ../../infra/cloudflare/production.wrangler.jsonc
pnpm exec wrangler secret put REFLEX_RUSH_ADMIN_ROLE_BINDINGS --config ../../infra/cloudflare/production.wrangler.jsonc
```

For staging, use the corresponding isolated staging configuration in every command. Keep the existing Admin Worker `ADMIN_ACCESS_ISSUER` and `ADMIN_ACCESS_AUDIENCE` bindings and API login flow in place.

Studio role and Reflex Rush role are assigned separately. A Studio account must be active and have a valid Studio role. Studio ownership alone grants no Reflex Rush access. A Studio viewer with an explicit Reflex Rush support grant may perform permitted Reflex Rush writes. Existing Studio product and purchase permissions still apply to their respective routes.

Valid Reflex Rush roles are `SUPER_ADMIN`, `GAME_ADMIN`, `PLAYER_SUPPORT`, `MODERATOR`, `ECONOMY_MANAGER`, `MARKETING_MANAGER`, and `ANALYTICS_VIEWER`. Remove the individual ID from the binding to revoke Reflex Rush access or deactivate the Studio account to revoke Studio access.

## OneSecond backend environment

| Variable | Setting |
| --- | --- |
| `FEATURE_ADMIN_API` | Set to `false` for deployment. Enable after the gateway and edge checks. |
| `ADMIN_API_KEYS` | `keyId:secret:ROLE\|ROLE`. Use comma-separated entries during rotation. Restrict the key to the deployed grants. |
| `ADMIN_RATE_LIMIT_PER_MINUTE` | Default `300` per key and actor. |
| `ADMIN_LARGE_GRANT_SC` | Default `5000`. Large grants need extra permissions. |
| `ADMIN_MAX_GRANT_SC` | Default `100000`. |
| `ADMIN_TEST_PLAYER_IDS` | Comma-separated test player UUIDs for campaign test sends. |
| `FEATURE_SEASONS`, `FEATURE_RANKED_PLAY` | Existing feature flags required for the season lifecycle. Use the intended environment's settings. |

Generate the admin key material using `openssl rand -hex 32` in a secure operator session and store it directly in the two secret stores. `PURCHASE_GRANT_SECRET` belongs to the existing purchase grant pipeline. Keep it independent of RRADMIN1.

## Request handling

The API Worker validates the Access JWT and resolves the active Studio actor through the existing D1 registry. Exact method and route templates are generated from the 76-operation OneSecond OpenAPI contract. The Worker also enforces domain permissions for live config mutations. The backend retains its service-level permissions, including rules for PII, large grants, permanent suspensions, and exceptional season transitions.

Web Crypto signs the outgoing method, request-target and SHA-256 digest of the untouched body, using a fresh Unix timestamp and nonce per attempt. The browser's idempotency key is forwarded unchanged. Retry an uncertain mutation with the original body and key. A rotation changes the backend idempotency namespace, so resolve pending mutations before switching key IDs.

JSON responses are private and uncached. The Worker forwards structured error codes and safe request IDs while dropping arbitrary upstream error text and headers. Timeouts return `504 RR_UPSTREAM_TIMEOUT`. Redirects are rejected. Neither Studio browser code nor local frontend public variables require the upstream credentials.
