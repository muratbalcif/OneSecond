# OS-43F.1 implementation report

## Existing systems reused

| Area | Existing implementation and extension |
|---|---|
| Synthetic population | Separate PostgreSQL bot and score tables. Runtime policy bounds provisioning and casual display, controls the existing Redis-coordinated score loop, and adds audited activation, deactivation and permanent retirement. Casual entries are explicitly labeled synthetic. Ranked RP and official verified boards contain human entries. Bots have no player authentication, social actions, official rewards, or purchase entitlements. Lowering the target limits use of the pool while retaining its inventory. Distribution affects new provisioning. |
| Quick Match and AI Battle | Existing authoritative ticket, session and duel services. New tickets and sessions store the policy snapshot. Compatible AI clients receive a deterministic round manifest. Existing real-player matching and shipped AI Battle recipes remain compatible. AI matches never change ranked RP. |
| Legacy daily, weekly and missions | Existing daily signed runs, weekly aggregates and season scoring retain their APIs. Managed DAILY, WEEKLY, SPECIAL_EVENT and SEASON_MISSION definitions have their own additive catalog and signed-run adapter. |
| Reconciliation and rewards | Existing competition reconciliation processes managed state changes and grants. Immutable revisions carry independently generated official seeds. Eligible accepted runs queue one grant per player and challenge. Grant transactions use the wallet ledger and cosmetic entitlements. The existing audit service records administrative writes with reasons. |
| Analytics | Recent persisted real and AI sessions, AI difficulty, tracked terminal-ticket fallback rate and matched search time. Challenge counts use official entries, accepted evidence, explicit abandonment and grant states. Missing denominators return null. Reward preview exposes a theoretical ceiling and marks exact audience unavailable. |

## Deployment requirements

1. In an isolated environment, run `cd backend && npm ci && npm run build && npm run migrate:deploy` against its PostgreSQL database. The additive migration is `20261209120000_os43f_liveops`. Use the same backup and migration ordering as [the admin runbook](OS43_DEPLOYMENT_RUNBOOK.md).
2. Set `DATABASE_URL`, `REDIS_URL`, `FEATURE_ADMIN_API` and `ADMIN_API_KEYS` through the existing backend secret and deployment configuration. Managed public routes require `FEATURE_ONLINE_AUTH`, `FEATURE_MANAGED_CHALLENGES` and the existing `COMPETITIVE_TICKET_SIGNING_KEY` of at least 32 bytes. SC rewards require `FEATURE_SOFT_CURRENCY`. Keep `FEATURE_AI_RANKED_MATCHES=false`.
3. Set the environment ceiling with the existing `FEATURE_BOT_PLAYERS`, `FEATURE_BOT_LEADERBOARDS`, `FEATURE_BOT_DYNAMIC_SCORES`, `FEATURE_BOT_AUTO_REDUCTION`, `FEATURE_QUICK_MATCH`, `FEATURE_AI_BATTLE`, `FEATURE_AI_MATCHMAKING_FALLBACK` and `FEATURE_AI_ADAPTIVE_DIFFICULTY` switches as applicable. Bot sizing defaults are `BOT_PLAYER_COUNT`, `BOT_LEADERBOARD_TARGET_SIZE` and `BOT_SCORE_UPDATE_INTERVAL_MINUTES`. Queue timing defaults are `MATCHMAKING_TIMEOUT_SECONDS` and `MATCHMAKING_BOT_FALLBACK_SECONDS`; the shipped AI client uses 10 rounds.
4. Smoke-test signed admin reads, draft validation and rollback in staging. Extend the Studio gateway allowlist and domain permissions from the [OpenAPI contract](OS43_ADMIN_OPENAPI.json) before operating these endpoints through Studio. [Managed challenge client contract](OS43F_CHALLENGE_CONFIGURATION_SCHEMA.md) and [LiveOps publication contract](OS43_LIVEOPS_CONFIGURATION_SCHEMA.md) describe the mobile capability gates.
5. For a managed production rollout, ship and exercise the client adapter on Android and iOS before enabling the managed challenge flag or scheduling an event. The Godot build in this change includes EN/TR error strings. It keeps its existing challenge screens and fixed AI recipe. The new modes and variable rounds need the client adapter.

Operational rollback uses a new LiveOps publication of the previous version. Already admitted matches keep their recipe. For code rollback, restore the previous API image and leave the additive schema in place. Managed challenges default to disabled. No deployment, production activation, or production player-data changes were performed.

See the [verification matrix](OS43F_TEST_MATRIX.md) for test results and remaining checks.
