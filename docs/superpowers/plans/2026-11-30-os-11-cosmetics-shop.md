# OS-11 Cosmetics and Shop Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a 120-item cosmetic catalog, safe theme/shape/effect/audio customization, an offline-first Second Coins ledger and shop, and an authoritative online economy API without changing gameplay rules.

**Architecture:** Godot `Resource` definitions and a validated `CosmeticCatalog` describe all items and bundles. A local typed economy service persists an append-only idempotent transaction ledger, entitlements, pending sync state and loadout through `SaveStore` format 5. The existing NestJS API owns confirmed linked-player balances and purchases in PostgreSQL transactions; offline state is never accepted as an authoritative balance. Cosmetic presentation is injected at UI/render boundaries and snapshots at run start.

**Tech Stack:** Godot 4.7 typed GDScript, `.tres` resources, SVG/procedural assets, existing translation catalogs, NestJS 11, Prisma/PostgreSQL, Redis, Node test runner.

**Spec:** `/Users/muratbalci/.codex/attachments/9a6671b8-5349-4425-998a-f651135582dd/Pasted text.txt`

## Global Constraints

- Keep Android/iOS, Godot Compatibility renderer, portrait, offline play and English/Turkish support.
- Preserve all 30 microgames, six modes, five durations, XP/levels, achievements, missions, challenges, reward ledger and OS-10 online contracts.
- Never let cosmetics affect semantic answers, hitboxes, deadlines, score, difficulty, lives, or ranked rules.
- Use exactly the 120 stable IDs in OS-11; no external image URLs or unlicensed/copyrighted content.
- Keep real-money purchase, ads, transfers, trading, multiplayer and mystery boxes out of scope.
- Online wallet and shop features are independently feature-gated and fail closed.
- Use Prisma migrations; do not use `db push` or production data.

## Review Focus

- Offline ledger corruption or unsupported future profile version → reject unsafe writes and retain existing recovery behavior.
- Retry/concurrent purchases → unique idempotency key and serializable database transaction produce one spend and one entitlement.
- Two devices or account switching → never add local balances to server balance; preserve local entitlements as local-only.
- Missing/incompatible cosmetic asset → safe equipped default without deleting ownership or altering challenge semantics.
- Preview/app interruption → temporary presentation state is always restored and cannot mutate the persisted loadout.

---

### Task 1: Typed catalog and economy rules

**Files:**
- Create: `core/cosmetics/*.gd`, `core/economy/*.gd`, `data/cosmetics/catalog.tres`, `data/economy/economy_rules.tres`, catalog validation utility.
- Create: original vector/procedural representations for 120 definitions and deterministic bundle definitions.
- Test: `tests/os11_catalog.gd`, `tests/os11_economy_rules.gd`.

**Interfaces:**
- `CosmeticDefinition` exposes stable ID, category, rarity, localization keys, asset/preview references, unlock/availability rules, price, level/achievement gates, version, enabled flag and ordering.
- `CosmeticCatalog` exposes `get_item(id)`, `items_for_category(category)`, `validate()`, and fixed bundled IDs.
- `CurrencyRewardCalculator` exposes configured reward amounts and clamps repeatable SC per UTC day to 250.

- [ ] Write tests for exact 120 IDs, unique IDs, asset existence, allowed policy/price ranges and deterministic bundles; run to confirm failure.
- [ ] Add typed Resource classes and complete catalog/rules resources with non-empty, localized representations.
- [ ] Validate catalog on load; disable malformed entries and fail validation tests for duplicate IDs or missing references.
- [ ] Run catalog and rules tests.

### Task 2: Local economy, inventory, loadout and save migration

**Files:**
- Modify: `services/save_store.gd`, `services/progression_service.gd`.
- Create: `core/economy/currency_transaction.gd`, `currency_ledger.gd`, `currency_wallet.gd`, `purchase_request.gd`, `purchase_result.gd`, `core/cosmetics/cosmetic_inventory.gd`, `cosmetic_loadout.gd`, validators, `services/economy_service.gd`, `services/cosmetic_service.gd`.
- Test: `tests/os11_wallet.gd`, `tests/os11_inventory.gd`, `tests/os11_loadout.gd`, `tests/os11_migration.gd`.

**Interfaces:**
- `CurrencyLedger.apply(transaction) -> bool` is idempotent by stable transaction ID and validates positive integer amounts and transaction type.
- `CurrencyWallet.balance() -> int` derives balance from validated transactions/checkpoint; spending is rejected when it would go negative.
- `EconomyService.purchase(item_or_bundle_id, idempotency_key) -> PurchaseResult` atomically records spend and grants entitlement for local-only profiles.
- `CosmeticService.equip(id) -> bool` checks ownership and category; `snapshot_loadout()` returns immutable run cosmetics.

- [ ] Write tests for idempotent earns, exactly-once 200 SC initial grant, 250 UTC daily repeatable cap, non-negative balance, duplicate/insufficient purchase, interrupted write rollback, bundle partial ownership and category-safe equip; run red.
- [ ] Extend profile format to 5 with versioned cosmetics/economy payloads while preserving legacy fields, unknown fields and future-version read-only protection.
- [ ] Implement the local ledger and entitlement transaction; use existing atomic save/rollback.
- [ ] Integrate eligible OS-09 reward claims without changing reward IDs or duplicating progression rewards.
- [ ] Run migration, wallet, inventory and loadout suites.

### Task 3: Theme, shape, effects and sound presentation

**Files:**
- Create: theme/shape/effect/sound definitions, render adapters, preview components, and the 15 theme resources, 10 shape packs, 10 effect packs and 5 sound packs.
- Modify: `ui/design_system/arcade_theme.gd`, `services/audio_service.gd`, `services/feedback_service.gd`, relevant cosmetic-aware shape/target components.
- Test: `tests/os11_themes.gd`, `tests/os11_shapes.gd`, `tests/os11_feedback.gd`.

**Interfaces:**
- `ThemeService.preview(id)`, `equip(id)`, `restore_equipped()`; accessibility settings override contrast/motion.
- Shape renderers receive logical shape, size and semantic color separately; drawing must not alter geometry or input.
- Feedback/audio pack adapters reuse existing services, settings, buses and concurrency limits.

- [ ] Write tests proving live theme apply/restore/persistence and unchanged semantic color, dimensions, hitboxes and timing; run red.
- [ ] Add typed token resources and switch all shared UI tokens at runtime without changing gameplay semantic colors.
- [ ] Add compatibility-aware shape rendering and default fallback for incompatible games.
- [ ] Add bounded reduced-motion effects and procedural pack audio that respects audio settings/background state.
- [ ] Run focused tests and all existing microgame regressions.

### Task 4: Backend authoritative economy and cosmetics

**Files:**
- Modify: `backend/src/common/features.ts`, `backend/src/config/config.ts`, `backend/src/app.module.ts`, `backend/src/competitive-runs/competition.service.ts`, `backend/src/players/players.service.ts`, `backend/prisma/schema.prisma`.
- Create: `backend/src/economy/`, `backend/src/cosmetics/`, `backend/src/shop/`, Prisma migration, unit and e2e tests.

**Interfaces:**
- Authenticated `/api/v1/cosmetics`, `/api/v1/economy`, and `/api/v1/shop` routes return catalog, private inventory/loadout, wallet/history and idempotent purchase outcomes.
- The server prices catalog entries and commits spend, transaction, purchase and entitlements in a database transaction with unique constraints.
- Only server-verified competitive events grant confirmed repeatable SC; offline client balances remain provisional and are not imported as confirmed funds.

- [ ] Write tests for validated ledger, duplicate grants, concurrent spending, no negative balance, idempotency, wrong price/catalog version, ownership/privacy, feature flags and atomic bundle purchase; run red.
- [ ] Add normalized Prisma models and additive migration with safe indexes/constraints.
- [ ] Implement catalog/inventory/loadout/wallet/shop APIs, validation, ownership checks, rate limits and feature flags.
- [ ] Award confirmed SC from accepted ranked result/daily completion using run ID idempotency and UTC cap.
- [ ] Integrate bootstrap one-time grant and public cosmetic profile fields with ownership validation.
- [ ] Run lint, build, unit and isolated e2e suites.

### Task 5: Sync, localization and UI flows

**Files:**
- Modify: `services/online/online_service.gd`, `services/scene_router.gd`, `ui/menu_screen.gd`, `i18n/en.po`, `i18n/tr.po`.
- Create: `ui/cosmetics/` shop, inventory, customization, detail, preview, card, selector, wallet and confirmation components; scenes and translations.
- Test: `tests/os11_sync.gd`, `tests/os11_ui.gd`.

**Interfaces:**
- Online sync uploads only allow-listed pending transaction references and loadout revision; server confirmed balance is never replaced by client JSON.
- Shop/catalog screens consume actual resources/service data and expose accessibility/reduced-motion states.
- Navigation retains Quick Play in at most two actions and does not interrupt gameplay or auto-open the shop.

- [ ] Write tests for account switching, revision conflict, pending/confirmed/local-only display, preview isolation, keyboard/touch activation and English/Turkish keys; run red.
- [ ] Add safe revision-based loadout sync and preserve all valid entitlements during conflicts.
- [ ] Add featured/category/bundle shop, wallet, inventory and customization flows with confirmation and immediate equip.
- [ ] Add compact menu wallet/shop/customization/profile entry points without removing existing actions.
- [ ] Run all existing and new UI/sync tests.

### Task 6: Documentation, full verification and delivery

**Files:**
- Create/update: `docs/COSMETIC_ARCHITECTURE.md`, `COSMETIC_CATALOG.md`, `THEME_ENGINE.md`, `SHAPE_SKINS.md`, `GAME_ECONOMY.md`, `CURRENCY_LEDGER.md`, `SHOP_SYSTEM.md`, `COSMETIC_SYNC.md`, `ASSET_LICENSES.md`, `SAVE_MIGRATION.md`, `TESTING.md`, `ROADMAP.md`, `README.md`.

- [ ] Document all 120 IDs, generated asset provenance, price/reward policy, online/offline accounting, sync limits, migrations, endpoints and OS-12 boundaries.
- [ ] Run `./tests/run.sh`, Godot headless import/boot, backend `npm ci`, lint, build, unit and isolated e2e tests.
- [ ] Run catalog validator and production Compose config validation; record measured local load data only if run.
- [ ] Review `git diff --check`, preserve local SDK credentials, commit by domain, push `feat/os-11-cosmetics-shop` and open/update an unmerged PR based on OS-10.
