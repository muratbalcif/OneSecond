# OS-43G.1 backend implementation report

## Audit and changes

| Area | Existing source and extension |
|---|---|
| Analytics | OS-43A activity estimates and verified mini-game analytics are retained. The new authenticated stream adds offline, versioned, allowlisted observations, PostgreSQL deduplication, retention, UTC cohorts and game insights. Its admin response keeps client observations distinct from server data. |
| Financial and engagement reporting | Uses the OS-43A economy ledgers, SSV grants and store records, OS-40 notification events and OS-43E campaign infrastructure. Reports expose revocations and status counts. Attributable purchase conversion, refund settlement and notification conversion are unavailable. |
| Matchmaking and challenge reporting | Uses OS-43F real/AI sessions, official signed daily completions, managed challenge attempts and verified season rating events. Measured population excludes synthetic bot rows from real-player totals. |
| Moderation | Extends the existing report queue and audit service with priorities, verified evidence links, scoped inspection, resolution history and bilingual warnings delivered through OS-40. Existing block and suspension services remain in use. |
| Competitive integrity | Records explainable signals at the existing verifier's decision points, adds a manual review queue, reuses correction services and serializes corrections against season finalization. Statistical signals remain advisory. |
| Performance | Bounded body and event count, Redis rate limiting and 60-second aggregate cache, scoped SQL timeouts, date caps, indexed inputs and bounded retention batches. Aggregates are calculated from source data. No materialized rollup refresh job is required by the tested data volume. |

## Configuration and deployment

Use the existing `DATABASE_URL`, `REDIS_URL`, Firebase authentication, competitive signing, and `ADMIN_API_KEYS` settings. New ingestion defaults to disabled via `FEATURE_ANALYTICS_INGESTION=false`. Existing Redis rate limiting applies when `RATE_LIMIT_ENABLED=true`.

Apply `20261210120000_os43g_analytics_integrity` with `cd backend && npm run migrate:deploy` in an isolated environment after building with `npm ci && npm run build`. The migration adds two tables, report priority, durable correction-key hashes and query indexes. Review migration lock time on production-sized tables as part of staging. The existing admin maintenance timer performs telemetry cleanup even if ingestion is turned off. Turning ingestion off preserves reports over retained data.

Studio's OS-43F.2 gateway allowlist needs regeneration from the updated [95-operation OpenAPI contract](OS43_ADMIN_OPENAPI.json). Its gateway needs to allow the evidence route's typed path segments. The Studio client also needs to send the newly required reasons and confirmation fields for high-impact moderation actions. The existing Godot client needs telemetry instrumentation and an offline sender before it can populate the new event stream. No deployment or production data mutation was performed.

[Event schema](OS43G_ANALYTICS_EVENT_SCHEMA.md) · [Moderation policy](OS43G_MODERATION_POLICY.md) · [Test matrix](OS43G_TEST_MATRIX.md)
