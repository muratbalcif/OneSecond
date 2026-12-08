# OS-43E Implementation Report

The Reflex Rush workspace now has dedicated Advertisements and Notifications screens. Studio continues to use its existing Cloudflare Access authentication, application roles, RRADMIN1 gateway, OpenAPI allowlist, shared controls and mutation idempotency. OneSecond retains its existing SSV verifier, notification worker, outbox and LiveOps services. No production settings or campaigns were changed.

## Reused implementations

| Source | Audit and reuse |
| --- | --- |
| OS-40 | Existing catalog, worker hooks, timezone schedules, preferences, quiet hours, engagement budgets, outbox delivery, and analytics were inspected. These continue to operate the automations and campaigns. |
| OS-43A | Reused ad metrics, versioned configuration, player reward records, notification settings, templates, campaigns, and audit endpoints. |
| OS-43B | Reused the Studio workspace, app role grant, HTTPS HMAC proxy, confirmation forms, and existing purchase and player permissions. |
| OS-43C | No separate report, contract, or matching history entry was found in the available OneSecond and MZG Studio checkouts. The integration follows the actual implemented contracts. |
| OS-43D | The mobile client applies compatible policy versions after a successful refresh and can retain an offline policy. Studio displays the backend version and marks device-applied versions unavailable. |

## Delivered behavior

- **Advertisements** includes typed placement, frequency, cooldown, grace and reward-limit fields, validated draft diffs, publication history, publish/discard/rollback, an emergency stop draft, grouped SSV records, and a permission-gated per-player reward history.
- **Notifications** includes a bilingual campaign wizard, Android/iOS presentation previews, the five supported audience filters, server-estimated eligible audience, scheduling, test queueing, status transitions, and an emergency stop. Campaign and delivery views distinguish enqueue progress, provider acceptance and inbox opens.
- **Automations and templates** read the existing worker and catalog. The UI describes actual triggers, schedules and audiences, reports available event counts, and previews localized templates with catalog variables. Editing is available for campaign copy only.
- **Server safeguards** require a recent audited audience preview by the same actor and for the current campaign revision before HTTP activation. Activation and transition audit are committed together. Campaign workers serialize batch enqueue and cursor changes with pause and cancel, retaining the existing per-player dedupe key. LiveOps publishing refuses drafts older than the current publication so OS-43D clients see increasing versions. Routes, request fields and schema migrations are unchanged.

## Known limits

- Ads lack impression, revenue, eCPM, fill-rate and callback failure telemetry. Stored reward statuses can be inspected. Duplicate or rejected callback attempts have no admin history feed.
- Campaign filters for player level, challenge participation, season participation and arbitrary preferences are unsupported. Announcements opt-in and enabled push devices are mandatory eligibility rules.
- There is no explicit campaign expiry transition. Individual notification rows already have worker TTLs. Per-campaign provider failures, conversions, reactivation, opt-outs and invalid-token counts are unavailable in the admin contract.
- Automation definitions are deployment-managed. Per-trigger enabled state and last and next run timestamps are unavailable. A global worker stop or emergency push stop is shown where known.
- Android and iOS previews are illustrative. Actual delivery and mobile policy adoption require staging builds, allowed test accounts, and device verification.

[Advertisement guide](OS43E_ADVERTISEMENT_GUIDE.md) · [Notification operations](OS43E_NOTIFICATION_OPERATIONS.md) · [Test matrix](OS43E_TEST_MATRIX.md)
