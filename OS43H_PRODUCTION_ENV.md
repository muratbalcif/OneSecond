# OS‑43H.1 Production environment inventory

Use `infra/production/.env.example` as the complete named backend setting inventory. Keep the populated file and service credentials under restricted filesystem permissions. Unset feature flags default off. Compose points to a private environment file and mounts credentials from files. Store no values from the operational environment in release records.

| Setting | Default or required dependency |
| --- | --- |
| `NODE_ENV`, `PORT`, `HOST_API_PORT` | Set production. Container listens on 3500; Compose maps to host loopback 3501 by default. Keep installed port override. |
| `DATABASE_URL`, `REDIS_URL` | Both required by the backend. PostgreSQL URI includes a secret database password. Compose Redis example is `redis://redis:6379` on private storage network. |
| `FIREBASE_PROJECT_ID`, `FIREBASE_SERVICE_ACCOUNT_PATH` | Online auth requires the project ID. Compose mounts the private service-account JSON at `/run/secrets/firebase_service_account`. Match the FCM project. |
| `FIREBASE_AUTH_EMULATOR_HOST` | Local fixtures only. Forbidden in production. |
| `PUBLIC_API_BASE_URL`, `TRUST_PROXY`, `ALLOWED_ORIGINS` | Production requires an HTTPS public API base. Trust proxy and CORS origins default empty. Set only verified proxy addresses and exact HTTPS origins as required. |
| `COMPETITIVE_TICKET_SIGNING_KEY`, `COMPETITIVE_TICKET_SIGNING_KEY_PATH` | Secret of at least 32 bytes with ranked, duels, online daily, or managed challenges. A configured file takes precedence and requires an independently provisioned read-only mount. |
| `PURCHASE_GRANT_SECRET` | Existing private Studio purchase dispatcher credential. Used only for purchase grant/revoke calls. |
| `ADMIN_API_KEYS` | Dedicated RRADMIN1 entries `keyId:secret:ROLE` with pipe-delimited roles and comma-delimited entries. Secrets require at least 32 characters. Empty means no signed admin access. Match the Worker key ID and role bindings. |
| `ADMIN_TEST_PLAYER_IDS` | Empty by default, so test sends are refused. Supply only authorized QA UUIDs. |
| `ADMIN_RATE_LIMIT_PER_MINUTE`, `ADMIN_LARGE_GRANT_SC`, `ADMIN_MAX_GRANT_SC` | 300, 5,000 and 100,000 respectively. Large grant permission applies above the configured threshold. |
| `ADMOB_SSV_AD_UNITS` | Empty by default. Production SSV requires the exact comma-separated rewarded numeric ad-unit IDs together with rewarded configuration and wallet prerequisites. Verify callback signature, unit ownership and replay behavior on staging. |
| `LOG_LEVEL`, `BODY_LIMIT_BYTES`, `RATE_LIMIT_ENABLED` | `info`, 131072, true. Nginx example has the corresponding 128 KiB body limit. |
| `RATE_LIMIT_IP_PER_MINUTE`, `RATE_LIMIT_UID_PER_MINUTE`, `RATE_LIMIT_LOOKUP_PER_MINUTE`, `RATE_LIMIT_SUBMISSION_PER_MINUTE` | 180, 120, 15 and 12 respectively. |
| `BOT_PLAYER_COUNT`, `BOT_LEADERBOARD_TARGET_SIZE`, `BOT_SCORE_UPDATE_INTERVAL_MINUTES` | 100, 100 and 30. LiveOps can govern runtime-safe controls when environment feature ceilings allow it. |
| `MATCHMAKING_TIMEOUT_SECONDS`, `MATCHMAKING_BOT_FALLBACK_SECONDS`, `AI_BATTLE_ROUND_COUNT` | 15, 10 and 10. The deployment AI round count accepts only 10. Check supported client behavior before publishing AI runtime settings. |
| `NOTIFICATION_WORKER_ENABLED`, `NOTIFICATION_WORKER_INTERVAL_SECONDS`, `NOTIFICATION_BATCH_SIZE`, `NOTIFICATION_MAX_RETRIES` | false, 30, 100, 5. Require eligible environments, appropriate push flags, provider credentials and existing worker ownership. |
| `NOTIFICATION_MAX_DAILY_REMINDERS`, `NOTIFICATION_MAX_WEEKLY_ENGAGEMENT`, `NOTIFICATION_MIN_REMINDER_INTERVAL_HOURS` | 2, 5 and 6. |
| `NOTIFICATION_QUIET_HOURS_START`, `NOTIFICATION_QUIET_HOURS_END` | 22:00 and 09:00 defaults. Existing notification policy handles user timing/preferences. |
| `NOTIFICATION_RETENTION_DAYS`, `NOTIFICATION_HISTORY_RETENTION_DAYS`, `NOTIFICATION_DELIVERY_LOG_RETENTION_DAYS` | 2,5,10,30 inactivity checkpoints, 90 days for history and 30 days for delivery logs. |
| `ONESECOND_ENV_FILE`, `ONESECOND_DATABASE_PASSWORD_FILE`, `ONESECOND_FIREBASE_ACCOUNT_FILE` | Compose interpolation defaults to `.env`, `./secrets/database-password`, `./secrets/firebase-service-account.json`. Keep deployed ownership and mode. |
| `BACKUP_DIR`, `RETENTION_DAYS`, `SKIP_BACKUP` | Deployment scripts default to a private `/var/backups/reflexrush`, 14 days and enabled backup. Leave `SKIP_BACKUP` unset during release. |
| `OS10_SEED_SEASON_ID`, `OS10_SEED_SEASON_NAME_KEY`, `OS10_SEED_SEASON_START`, `OS10_SEED_SEASON_END`, `OS10_SEED_SEASON_NUMBER`, `OS10_SEED_SEASON_CODE` | Optional manual seed inputs. Identity, name and dates must be supplied for the optional seed, number defaults to 1 and code defaults to `season_01` for number 1. Keep production data intact and skip seeding during rollout. |

## Flags and dependencies

The example lists each `FEATURE_*` setting. All default false, and `FEATURE_ONLINE_AUTH` gates the remaining backend flags. Runtime configuration can disable environment-enabled features. Its dependency map covers season → ranked, shop → soft currency, bundles → shop, SSV → soft currency, rewarded continue and double score → rewarded ads, bot leaderboards and dynamic scores → bot players, AI fallback → Quick Match, and campaign/retention → push. Enable only validated groups through their existing rollout sequence. Admin API and online auth are deployment controls. `FEATURE_AI_RANKED_MATCHES` is permanently false. `FEATURE_BOT_DUELS` and `FEATURE_BOT_SEASONS` are reporting markers. `FEATURE_NOTIFICATION_ADMIN` is obsolete and should stay false. `NOTIFICATION_WORKER_ENABLED` independently controls worker execution. PORT and the Firebase path appear in both the example and Compose because Compose fixes the container values.

## Studio Worker and client

| Setting | Requirement |
| --- | --- |
| `REFLEX_RUSH_ADMIN_ORIGIN` | Server-side binding for the dedicated, authenticated HTTPS upstream. |
| `REFLEX_RUSH_ADMIN_KEY_ID`, `REFLEX_RUSH_ADMIN_SECRET` | Worker secrets matching a dedicated backend key. |
| `REFLEX_RUSH_ADMIN_ROLE_BINDINGS` | Worker secret containing the per-actor role map, using the actor format in the gateway contract. |
| `ACCESS_ISSUER`, `ACCESS_AUDIENCE`, `ADMIN_ORIGIN`, `API_HOST`, `APP_ENV` | Existing Studio identity and deployment bindings. Set the issuer/audience and exact admin origin for the approved environment and preserve the existing D1, R2 and KV bindings. |
| `PURCHASE_TOKEN_SECRET`, `PURCHASE_GRANT_SECRET`, `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON`, `GOOGLE_RTDN_OIDC_AUDIENCE`, `GOOGLE_RTDN_OIDC_EMAILS`, `GOOGLE_RTDN_PUSH_SECRET`, `FIREBASE_PROJECT_ID` | Existing Studio purchase-related bindings. Preserve Play token encryption and grant secret, and verify OIDC service identity. Legacy RTDN shared token applies only where explicitly configured. None of these authenticate Reflex Rush admin API requests. |
| `VITE_API_ORIGIN`, `VITE_ACCESS_LOGOUT_URL` | Optional public Studio build parameters. Production default API is the existing Studio origin; logout defaults to Access logout on the current host. |
| `ONESECOND_API_BASE_URL`, `ONESECOND_FIREBASE_API_KEY` | Godot overrides for local fixtures and environment-specific builds. Mobile needs public client configuration only. Never package admin, OAuth service-account, signing or purchase credentials. |

This inventory was compared with source and templates. A privileged operator must compare the active VPS and Worker setting names in private before deployment.
