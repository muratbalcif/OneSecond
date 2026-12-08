# OS‑43H.1 Reflex Rush production readiness audit

**Decision — NO-GO.** Keep the admin API, new campaign sends, and managed competitive content gated pending the checks below. The audit used local fixtures. No deployment, production data access, or production mutation was performed.

| Area | Implementation and release disposition |
| --- | --- |
| OS‑43A/B admin and gateway | Studio forwards allowlisted routes using RRADMIN1 and dedicated credentials. The API verifies raw request bytes, query order, actor, role, timestamp and one-time nonce. PostgreSQL enforces nonce uniqueness and stores idempotency records. Failed response storage after a committed mutation now leaves its reservation in place. Studio applies Access authentication and per-application role binding. Audit rows have update/delete protection. |
| Players and seasons | Player support and sensitive actions use the existing domain, audit and permission paths. Season transitions, rewards and retries reuse the backend state machine. The seeded upgrade preserves existing `season_01` and its identifiers. |
| OS‑43D client configuration | The Godot service caches validated configuration, supports rollback and offline defaults, and applies mini-game selection changes between runs. Environment prerequisites and competitive rules remain authoritative. |
| OS‑43E ads and notifications | Versioned ad workflow and campaign operations use the existing gateway. Consent, Remove Ads, competitive restrictions and SSV remain authoritative. Production SSV now requires the rewarded ad-unit allowlist. Campaign preview and test-recipient restrictions use the existing workers. Provider acceptance means the provider accepted the request. Impression, revenue, device-delivery and attribution gaps must remain unavailable. |
| OS‑43F bots, AI and challenges | Backend configuration, reconciliation and Studio management use existing services. Synthetic accounts are distinguished from humans. The shipped client uses its existing daily/weekly flows and fixed AI Battle round assumptions. Managed content and incompatible AI settings require a supported client before activation. AI-ranked RP stays disabled and an attempt to enable its environment flag fails at startup. |
| OS‑43G analytics | Bounded telemetry is separate from competitive and financial authority. The client has opt-in batching and diagnostics. Admin economy rollups now include normal earns/spends and admin credits/debits and use UTC-typed bounds. Missing metrics remain unavailable. |
| OS‑43G moderation and anti-cheat | Studio and backend share permission-checked reports, evidence and review flows. Risk signals are advisory. Corrections use the existing audit and idempotency paths. Live moderation and restricted evidence access still require staging verification with real role bindings. |

## Release blockers

1. Five compressed database dump paths and their checksum files are already tracked under `infra/production/backups`. Their contents and provenance were outside this audit. Repository and data owners must establish sensitivity, distribution and access, then authorize any remediation. New backups default to a private location outside the repository.
2. The repository’s Nginx example now denies admin traffic by default. The installed reverse proxy, stable gateway ingress identity and production-equivalent Access-to-Worker-to-VPS path remain unverified.
3. Complete the staging Docker rollout and timed backup/restore rehearsal. A native PostgreSQL fixture cannot establish the lock duration or backup size of an operational database.
4. Complete the Android signed release and physical Android/iOS checks. Exact ad-unit mapping and real provider delivery, notification deep links, account suspension handling and mobile compatibility must be verified with isolated accounts and test devices. Headless smoke tests also report cleanup warnings that warrant device memory checks.
5. Keep managed challenges and incompatible AI configuration gated until the release client consumes the corresponding contracts.

The audit also reconciled Prisma metadata against the historical PostgreSQL types, defaults, relations and indexes without changing checked-in migration SQL. Godot regression fixes addressed deferred result finalization when rewarded ads are unavailable, a home wallet callback that could outlive its view, stale result display state, malformed upstream error responses, and unreachable timing windows in high-difficulty Stop the Bar practice rounds. Studio’s RTDN Worker type fix preserves the existing Web Crypto input bytes. See the regression matrix for the executed checks and gaps.

## Integration gaps to keep visible

- Analytics filters apply only where the source dimensions exist. The ledger is server-verified. Offline activity and notification engagement depend on client observations. Device delivery, ad fill/eCPM and several attribution metrics lack an authoritative feed.
- Campaign templates, automations and supported segmentation come from the OS‑40 backend. Depend on the current scheduler and test recipient allowlist. Verify any provider-side or real device behavior in staging.
- Synthetic matchmaking and official challenge rewards use backend policy. Keep managed challenge activation gated for mobile clients that lack the managed contract. Never use synthetic participation as human engagement.
- Moderation and anti-cheat evidence requires authorized human review. Keep statistical flags distinct from confirmed violations. Verify staging lifecycle and audit retention under the actual role configuration.
- A 409 on an admin request whose response could not be persisted may mean the mutation committed. Reconcile the audit and domain ledger before retrying with another key. The maintenance window for old keys is 24 hours.
