# OS-12 Monetization Design

## Intent

Add optional, non-intrusive ads and store purchases to ONE SECOND without affecting gameplay, score, competitive fairness, or offline play. Monetization is owned by explicit services and typed transactions, not gameplay controllers. Existing OS-11 Second Coins remain the only local currency ledger.

## Goals

- Provider-independent ad and purchase contracts with deterministic mock and fail-closed disabled providers.
- Explicit ad frequency policy, fullscreen coordination, consent gating, bounded load retries, stale callback rejection, and exactly-once local reward transactions.
- Stable product IDs and localized store prices; permanent Remove Ads and cosmetic entitlements plus consumable coin packages.
- Additive backend purchase/SSV verification interfaces and persistence; keep unverified production purchases disabled.
- English/Turkish UI, tests, migration, compatibility and release documentation.
- Preserve all existing game modes, games, durations, challenges, progression, cosmetics, saves and offline use.

## Non-goals

- Advertising during a round, countdown, pause, tutorial, ranked activity, or purchase confirmation.
- Custom auction, ad server, payment gateway, subscriptions, paid random rewards, pay-to-win, live account credentials, or production rollout.
- Claiming native store/ad verification, mediation adapters, or device builds are complete without actual Android/iOS build and store sandbox evidence.

## Constraints and Findings

- Godot 4.7.2; Compatibility renderer; typed GDScript; existing app is local-first with NestJS/Prisma backend.
- OS-11 is open as draft PR #13, so `feat/os-12-monetization` stacks on `feat/os-11-cosmetics-shop`.
- No existing ad or billing plugin is present. Native Godot plugins require platform builds and export templates; this environment cannot verify Xcode or Android SDK/Gradle integration.
- Current official docs identify GMA Next-Gen Android SDK 1.7.0 (Android API 24+, compile SDK 35+) as preferred; iOS Google Mobile Ads SDK 13.13.0 (Xcode 16+, iOS 13+); UMP Android 4.0.0; Play Billing 9.1.0. These are reference points only and must be reconciled with a real plugin/export template before enabling native builds.
- Official AdMob mediation supports the requested networks, but format, platform, bidding/waterfall and partner approval differ. Only AdMob will be configured as the active mediation platform in this phase; other adapters remain optional, documented integrations.
- Store verification requires Google Play service credentials and App Store Connect API credentials. None are present, so the backend must reject/leave pending unverifiable purchases and disable production consumable grants.

## Approaches Considered

1. **Add a third-party Godot monetization plugin.** Fastest route to native functionality, but no installed plugin can be audited against this app's interface, Godot 4.7.2, GMA Next-Gen, UMP, StoreKit 2, and current mediation requirements. Rejected until a specific maintained plugin is verified.
2. **Write complete platform SDK integration and turn it on.** Direct control, but would be misleading and unsafe without Android/iOS toolchains, app registration IDs, store catalogs and server credentials; mediation binaries also need version-by-version compatibility checks. Rejected as an unverified release path.
3. **Build a fail-closed provider architecture, deterministic mocks, server verification boundaries and native plugin source/config scaffolding; keep production adapters disabled until verified.** Chosen because it makes useful, testable progress without risking game availability, unverified purchases, or ad presentation.

## Architecture

- `MonetizationService` coordinates existing settings, save, cosmetic and progression services; no extra global service unless startup ownership requires it.
- `AdProvider` and `PurchaseProvider` expose typed domain requests/results/signals. `Mock*Provider` drives tests; `Disabled*Provider` is the default runtime until a platform adapter reports itself available.
- `AdFrequencyPolicy` persists UTC daily counters, uses monotonic elapsed time in a session, and allows an interstitial only at an eligible natural game-over transition after five completed runs and 180 seconds. Three initial runs are grace; cap four/session and twelve/day. No active-gameplay or ranked requests.
- `FullscreenCoordinator` serializes ads, consent and purchase UI. `RewardedAdService` reserves an idempotent transaction before show; dismissal never grants; callbacks are matched by request, profile and run IDs.
- Local supported callbacks grant through OS-11 `CurrencyLedger` and a single atomic `SaveStore` transaction. Online-linked rewards/paid products require backend confirmation. No ad callback can touch gameplay evidence.
- `ConsentService` uses UMP only via a native provider. Consent not yet refreshed, denied, unavailable, or age configuration unknown means ads stay disabled. ATT remains separate and optional.
- Product catalog uses stable IDs. UI prices are loaded from the store only. Purchases remain unavailable in production unless store provider and server verification are both configured; Remove Ads can use a cached previously verified entitlement offline.
- Backend `StorePurchase`, `StoreEntitlement`, `RewardedAdTransaction`, and notification/idempotency records are additive. Verifiers are injected and fail closed when publisher credentials are missing.
- Native source/config records target APIs and plugin entry points but is not called complete until export-template builds run on Android and macOS/Xcode with sandbox products and test ads.

## Security and Privacy

- No production app IDs, tokens, private player data, purchase secrets in the client, or secret-bearing save fields.
- Ad requests do not contain email, name, friend code, or exact location.
- SSV uses an opaque server-issued reward request ID and provider signature verification; client callbacks alone cannot create server-confirmed rewards.
- Store transaction grants are unique and transactional. Refund/revocation removes appropriate entitlements but never causes unrelated wallet edits.
- Unresolved child/mixed audience classification is a release blocker for ads, not a guessed setting.

## Open Implementation Calls

- Exact Godot Android/iOS plugin artifact compatibility and native builds are environment-dependent; document as blocked if export toolchains/templates are unavailable.
- Mediation demand remains disabled until app approvals, adapter versions, consent signals and per-format compatibility are verified on both platforms.
- Revenue analytics remains aggregate and privacy-limited; do not transmit identity or gameplay timing.
