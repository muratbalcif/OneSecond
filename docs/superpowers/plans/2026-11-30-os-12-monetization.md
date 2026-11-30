# OS-12 Monetization Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add optional, fail-closed ads and store purchase foundations without changing any gameplay or the OS-11 currency source of truth.

**Architecture:** Typed provider abstractions feed one monetization coordinator, persistent local idempotent transactions, and a serialized fullscreen coordinator. Mock providers support headless tests; absent native adapters and publisher credentials keep real ads and store verification unavailable by default.

**Tech Stack:** Godot 4.7.2 typed GDScript, existing JSON SaveStore/CurrencyLedger, NestJS 11, Prisma 6/PostgreSQL, Kotlin/Swift native plugin source/config, Godot headless tests.

**Spec:** `docs/superpowers/specs/2026-11-30-os-12-monetization-design.md` and user-provided OS-12 request at `/Users/muratbalci/.codex/attachments/020e633c-94e3-434f-b143-b133c27e892a/Pasted text.txt`.

## Global Constraints

- Preserve all 30 microgames, six base modes, 1–5 second durations, Extreme fixed 1000 ms, daily/weekly challenges, missions, 50 achievements, XP, leaderboards, friends/duels, OS-11 Second Coins and cosmetics, cloud sync, saves, EN/TR, accessibility and offline play.
- Never alter competitive score, round deadline, reaction window, difficulty, lives, hitbox, ranked eligibility, or leaderboard position through ads or purchases.
- Never show ads during active gameplay, countdown, pause, tutorial, competitive preparation, ranked duels, Zen practice, or purchase confirmation.
- No ads SDK/network behavior can block startup or offline gameplay; disabled provider is safe default.
- No client purchase callback alone is sufficient for server-confirmed entitlement or consumable grants.
- No production ID, API secret, store token, or private user data is committed.
- GMA Next-Gen Android 1.7.0, Android API 24/compile 35, iOS GMA 13.13.0, iOS 13+/Xcode 16+, UMP 4.0.0, Play Billing 9.1.0 are official-source reference versions; native builds remain unverified until the platform toolchains are run.
- Only AdMob is the initial mediation platform. Other networks are optional and disabled pending per-platform adapter and account verification.

## Review Focus

- A duplicate, stale or account-switched reward callback must not grant currency; cover in `tests/os12_reward_transactions.gd`.
- A failed or timed-out native/provider callback must release fullscreen state without carrying a queued interstitial to another scene; cover in `tests/os12_ad_provider.gd`.
- Clock rollback, UTC day change and app restart must not reset rewarded/ad limits incorrectly; cover in `tests/os12_ad_frequency.gd`.
- Pending, revoked, duplicate, wrong-product or wrong-player store events must never grant balance twice; cover in backend OS-12 purchase tests.
- Consent unavailable, unknown audience and ATT denied must keep non-permitted ad requests disabled without disabling play; cover in `tests/os12_consent.gd` and offline tests.

---

### Task 1: Domain Contracts, Catalog and Feature Flags

**Files:**
- Create: `core/monetization/ad_format.gd`, `ad_state.gd`, `ad_result.gd`, `ad_request_context.gd`, `purchase_product.gd`, `purchase_transaction.gd`, `purchase_result.gd`, `reward_transaction.gd`
- Create: `data/monetization/ad_config.tres`, `product_catalog.tres`, `reward_config.tres`
- Create: `services/monetization/ad_provider.gd`, `mock_ad_provider.gd`, `disabled_ad_provider.gd`, `purchase_provider.gd`, `mock_purchase_provider.gd`, `disabled_purchase_provider.gd`
- Modify: `backend/src/common/features.ts`, `tests/run.sh`
- Test: `tests/os12_ad_provider.gd`, `tests/os12_purchase_service.gd`

**Interfaces:**
- `AdProvider.initialize(config: AdConfig) -> void`; `load_rewarded(placement_id: String) -> void`; `show_rewarded(placement_id: String, request_id: String) -> void`; equivalent interstitial methods; banner lifecycle; `set_privacy_configuration(config: Dictionary) -> void`; `dispose() -> void`.
- Provider signals carry typed `AdResult` with `request_id`, `placement_id`, `state`, and `error_code`.
- `PurchaseProvider.initialize() -> void`, `query_products(product_ids: PackedStringArray) -> void`, `purchase(product_id: String, request_id: String) -> void`, `restore_purchases() -> void`, `query_owned_purchases() -> void`, `finish_verified_transaction(transaction_id: String) -> void`.
- Catalog IDs are fixed by the OS-12 spec (`onesecond_remove_ads`, `onesecond_premium_themes`, `onesecond_premium_cosmetics`, `onesecond_supporter_pack`, four `onesecond_coins_*` SKUs); product presentation never contains a mock price.

- [ ] **Step 1: Write provider contract tests** asserting unique request IDs, stale event metadata, disabled defaults, product identifiers and no mock localized price.
- [ ] **Step 2: Run `godot --headless --path . --script tests/os12_ad_provider.gd` and confirm expected failures.**
- [ ] **Step 3: Implement typed request/result/catalog resources and mock/disabled provider contracts.**
- [ ] **Step 4: Run provider tests and `./tests/run.sh`; confirm mock determinism and disabled provider no-ops.**
- [ ] **Step 5: Add OS-12 feature flags default-off and validate backend build.**

### Task 2: Consent, Frequency, Fullscreen and Reward Transactions

**Files:**
- Create: `services/monetization/consent_service.gd`, `ad_frequency_policy.gd`, `fullscreen_coordinator.gd`, `ad_service.gd`, `rewarded_ad_service.gd`, `monetization_service.gd`
- Modify: `services/save_store.gd`, `services/cosmetic_service.gd`, `project.godot`
- Create: `tests/os12_ad_frequency.gd`, `os12_reward_transactions.gd`, `os12_consent.gd`, `os12_offline.gd`

**Interfaces:**
- `AdFrequencyPolicy.can_show_interstitial(context: AdRequestContext, now_utc: int, monotonic_msec: int) -> bool` and `record_completed_run(...)`; defaults 5 completed runs, 180 seconds, max 4/session, max 12/day, 3 grace runs.
- `RewardedAdService.request_reward(placement_id: String, reward_type: String, amount: int, source_run_id: String) -> String` returns the persisted request ID; `process_callback(result: AdResult) -> bool` only grants `AD_REWARD_EARNED` once for a current profile/request.
- Daily bonus 50 SC once/UTC day; double eligible run coins up to 100 once/run; shop bonus 25 SC up to 3/day; cosmetic trial 30 minutes; all rewarded ads max 8/day, 60-second cooldown.
- Consent remains unknown until a native UMP response is available. Unknown/denied/unavailable consent means no ad requests. ATT is represented separately from consent.
- Existing `CurrencyLedger` remains sole SC balance authority; `SaveStore.commit_monetization_state(...)` atomically persists reward transaction and wallet sections.

- [ ] **Step 1: Add tests for all frequency limits, clock rollback/day rollover, duplicate/stale callbacks, dismissal-without-reward, profile switching, duplicate grant recovery and no gameplay reward surfaces.**
- [ ] **Step 2: Run focused OS-12 tests and record expected failures.**
- [ ] **Step 3: Implement stateful policies, transaction IDs, persistence migration and profile/run binding.**
- [ ] **Step 4: Run focused tests plus OS-11 ledger/migration tests.**
- [ ] **Step 5: Verify no gameplay score/timer/mode files are modified.**

### Task 3: Purchase and Entitlement Boundaries

**Files:**
- Create: `services/monetization/purchase_service.gd`, `entitlement_service.gd`
- Modify: `services/cosmetic_service.gd`, `services/save_store.gd`, `ui/cosmetics/shop_screen.gd`
- Create: `tests/os12_entitlements.gd`, `tests/os12_purchase_service.gd`

**Interfaces:**
- `PurchaseService.query_catalog() -> void`, `begin_purchase(product_id: String) -> String`, `restore_purchases() -> void`, `handle_verified(result: PurchaseResult) -> bool`.
- `EntitlementService.has_entitlement(entitlement_id: String) -> bool`, `apply_verified(transaction: PurchaseTransaction) -> bool`, `revoke_verified(transaction_id: String) -> bool`.
- Only server-verified responses grant permanent non-consumables or online consumables. If verification is unavailable, production store purchases remain disabled; pending states persist without client-side grant.
- Remove Ads entitlement `entitlement_remove_ads` disables forced ads only; optional rewarded remains visible.
- Purchases use store localized price/currency. Mock provider only exists in test/debug, and cannot be selected in release configuration.

- [ ] **Step 1: Add purchase/entitlement tests for success, cancel, pending, duplicate transaction, wrong product, failed verification, consumable idempotency, restore, account switch, refund and Remove Ads preserving rewarded availability.**
- [ ] **Step 2: Run focused tests and confirm failures.**
- [ ] **Step 3: Implement fail-closed purchase state machine and cached verified entitlements.**
- [ ] **Step 4: Run tests and confirm OS-11 catalog/inventory remain intact.**

### Task 4: Backend Verification, Notifications and Migration

**Files:**
- Create: `backend/src/monetization/monetization.module.ts`, `purchases/*`, `entitlements/*`, `rewarded-ads/*`, `verification/*`
- Create: `backend/prisma/monetization.prisma`, additive migration, `backend/test/monetization.e2e.cjs`
- Modify: `backend/prisma/schema.prisma`, `backend/src/app.module.ts`, `backend/src/common/features.ts`, `backend/package.json` only if a dependency is required.

**Interfaces:**
- Authenticated `GET /api/v1/monetization/products`, `GET /entitlements`, `POST /purchases/verify`, `GET /purchases/:id`, `POST /rewards/start`, `GET /rewards/:id`.
- Provider callback `GET /monetization/admob/ssv`; authenticated or signed store notifications `POST /google/notifications`, `POST /apple/notifications`.
- Store verifier returns `VERIFIED | PENDING | REJECTED | REVOKED`, never trusts client price, product or owner, and fails closed without official publisher credentials.
- Unique platform transaction key, idempotency key, player ownership and transactionally granted entitlement/SC. Purchase tokens are encrypted/referenced, never returned.
- AdMob SSV verifier uses published public keys and checks request custom data against an opaque server-issued reward record; client signal alone is not server-confirmed reward.

- [ ] **Step 1: Add database/service tests for transaction uniqueness, wrong app/product/player, pending/refund, concurrent duplicates, unauthenticated access and absent verifier credentials.**
- [ ] **Step 2: Run targeted tests and confirm failures against isolated PostgreSQL.**
- [ ] **Step 3: Add models, additive migration, validated routes, verifier interfaces and default-disabled configuration.**
- [ ] **Step 4: Run `npm run lint`, `npm run build`, `npm test`, and `sh test/run-isolated.sh`.**

### Task 5: UI, Native Source and Lifecycle Configuration

**Files:**
- Create: `ui/monetization/rewarded_ad_button.gd`, `remove_ads_screen.gd`, `premium_shop_section.gd`, `purchase_confirmation.gd`, `privacy_settings.gd`, `restore_purchases_button.gd`, `scenes/remove_ads.tscn`, native provider manifests/config/source under `plugins/monetization/android` and `plugins/monetization/ios`.
- Modify: `ui/cosmetics/shop_screen.gd`, `ui/gameplay_screen.gd`, `scenes/settings.tscn`, `i18n/en.po`, `i18n/tr.po`, `project.godot`.
- Test: `tests/os12_ui.gd`, `tests/os12_consent.gd`.

**Interfaces:**
- Shop displays exact rewarded grants, daily remaining/cooldown and state; store price rows are hidden until platform products load.
- Game-over optional double-coins action only uses already-awarded eligible coins; ad is never a prerequisite to retry. Interstitial starts only after the result is displayed and `AdFrequencyPolicy` approves natural navigation.
- UMP/ATT and billing UI are invoked only via native plugin capability checks. All native missing/error cases resolve to disabled/unavailable and preserve navigation.
- Android target: official GMA Next-Gen 1.7.0 + UMP 4.0.0; optional billing 9.1.0; iOS target: GMA 13.13.0 + StoreKit 2. Native compatibility must be explicitly labelled source-only until actual export builds succeed.

- [ ] **Step 1: Add UI tests for EN/TR, button states, no hardcoded prices, opt-in-only rewarded CTA, no purchase pop-up on loss and feature-off behavior.**
- [ ] **Step 2: Run UI tests and confirm the baseline fails.**
- [ ] **Step 3: Add localized shop/settings screens, safe native capability checks, Android plugin source/config and iOS plugin source/config.**
- [ ] **Step 4: Run all Godot tests and headless import/parse.**
- [ ] **Step 5: Attempt native builds only when matching templates/toolchains are installed; record missing toolchain as a blocker rather than claiming build verification.**

### Task 6: Compatibility, Privacy, Release Docs and Final Verification

**Files:**
- Create: `docs/MONETIZATION_ARCHITECTURE.md`, `ADMOB_SETUP.md`, `MEDIATION_NETWORKS.md`, `ADAPTER_COMPATIBILITY.md`, `AD_PLACEMENTS.md`, `AD_FREQUENCY_POLICY.md`, `REWARDED_ADS.md`, `CONSENT_AND_PRIVACY.md`, `GOOGLE_PLAY_BILLING.md`, `APPLE_STOREKIT.md`, `PURCHASE_VERIFICATION.md`, `REMOVE_ADS.md`, `REVENUE_ANALYTICS.md`, `APP_ADS_TXT.md`, `MONETIZATION_TESTING.md`.
- Modify: `README.md`, `docs/ROADMAP.md`, `docs/TESTING.md`, `docs/ASSET_LICENSES.md`.

**Interfaces:**
- Compatibility matrix links official Google mediation platform pages and records verified formats/platform availability; untested adapter versions are marked not integrated, not guessed.
- Include official setup links for Android GMA Next-Gen, iOS GMA, UMP, Apple ATT/StoreKit, Google Play Billing and Godot native plugin systems.
- Report actual commands, logs, SDK source version, device/build limitations, privacy obligations, credentials and store setup as explicit release blockers.

- [ ] **Step 1: Document all official-source compatibility and all currently disabled/unverified platform integrations.**
- [ ] **Step 2: Run `./tests/run.sh`, backend lint/build/unit/e2e, and `git diff --check`.**
- [ ] **Step 3: Review for competitive-rule changes, hardcoded user text/prices, accidental IDs/secrets and provider callbacks touching gameplay.**
- [ ] **Step 4: Commit and push `feat/os-12-monetization` stacked on OS-11; open or update a draft PR without merging.**
