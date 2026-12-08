# Purchases and Advertisements Redesign (MZG Studio Admin)

Date: 2026-12-08. Nothing was deployed, committed or changed in production. All changes are on mzgstudio `os43b-reflex-rush-admin`, uncommitted.

## What changed

**Purchases** (`apps/admin/src/reflex-rush/purchases.tsx`, new)

- Tabs: Overview, Transactions, Products, Entitlements, Reconciliation (Reconciliation only when that route is allowed).
- Overview KPIs: successful purchases (GRANTED), pending, failed grants (stuck > 15 min, from `/purchases/reconciliation`), refunds (REVOKED). Revenue shows **Unavailable**: Reflex Rush purchase rows carry no price. Counts state their scope ("Latest 100 rows" when more pages exist).
- Transactions: search over loaded rows, status/platform/player filters in a drawer, cursor paging with page size in the table footer. Amount shows Unavailable with a tooltip pointing to Studio.
- Detail drawer (`/purchases/{id}`): verification, grant (entitlements and wallet ledger), refund and reconciliation sections.
- **Store transaction ids and receipts are never rendered.** The test checks a token-looking value never appears.
- Grant retries and verification stay in Studio Purchases (`#purchases`), linked from the page; Reflex Rush gets no second purchase authority. No write calls exist on this page.

**Advertisements** (`advertisements.tsx`, rewritten)

- Tabs: Overview, Placements, Rewarded Ads, Policy Configuration, Version History.
- Overview: verified rewards and SSV callbacks (7 days, from `RewardedAdGrant`), SSV status, failed callbacks (Unavailable, see gaps), requests/impressions/failures/revenue as reported unavailable by the backend.
- Published, effective API, and device-applied versions are shown as three separate KPIs; device-applied is Unavailable (devices do not report it).
- Placement cards for Banner, Interstitial and Rewarded with per-placement status, frequency limits, cooldowns, daily caps and reward amounts (from `/economy`, read-only).
- Policy editor and emergency stop open in a drawer and reuse the existing draft → server preview/validation → publish → rollback flow (`PolicyDraft`, `VersionDetail`). Emergency stop creates a draft with every placement off; it only takes effect after an explicit, confirmed publish.
- Guardrails card states that Remove Ads, consent, competitive-mode restrictions and SSV are always enforced; none is editable here.
- Write controls appear only with `liveconfig.ads.write` and the allowed draft route.

Also: `workspace.tsx` routes `purchases` to the new page; EN/TR labels in `labels.ts`; styles in `workspace.css`.

RBAC, the HMAC gateway, idempotency keys and audit logging are unchanged: all writes go through the existing `MutationForm`, and the allowlist stays at 95 operations.

## Tests

| Suite | Result |
| --- | --- |
| Studio Playwright, desktop and mobile | 52 passed (6 new in `tests/purchases-ads.spec.ts`) |
| Studio lint, typecheck | passed |
| Studio API | 28 passed, 1 skipped |

`tests/os43e-management.spec.ts` was adapted to the drawer: the draft → publish → rollback assertions are unchanged.

## Missing backend capabilities

1. **Purchase amounts and revenue.** `MonetizationPurchase` has no price or currency. Revenue lives in Studio Purchases.
2. **Product catalog.** No Reflex Rush products route; the Products tab aggregates products seen in loaded purchases.
3. **Entitlement listing.** No route lists entitlements; they appear only inside a purchase's detail.
4. **Server-side KPI totals.** Purchase KPIs are counted over loaded rows (up to 100 per page), not over all time.
5. **SSV failures, ad transactions and a direct kill switch.** `adSsvFailures` and `adTransactions` exist in `admin-ops.service.ts` but are not in the Studio contract. Adding them requires a reviewed allowlist change (95 → 97+). Until then Failed callbacks shows Unavailable and the emergency stop uses the draft/publish path.
6. **Device-applied ad policy version.** Clients do not report it.

## Deployment steps (manual, not run)

1. Review and commit the mzgstudio changes on `os43b-reflex-rush-admin`, then merge to `main`.
2. `pnpm --filter @mzg/admin build && pnpm deploy:admin` (see `OS43H_ADMIN_DEPLOYMENT.md`).
3. No backend change or migration is needed.
4. Read-only check: open Purchases and Advertisements; confirm no load errors, that revenue and failed callbacks show Unavailable, and that no store transaction id appears.
