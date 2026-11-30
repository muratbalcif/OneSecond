# OS-12 Monetization Architecture

## Runtime boundary

`MonetizationService` composes typed ad and purchase providers, consent state, frequency limits, reward transactions, and cached verified entitlements. `DisabledAdProvider` and `DisabledPurchaseProvider` are the only production defaults. Ads require confirmed audience classification and a permitted consent result. Store grants require a server-verified transaction. No SDK initialization is required for startup or offline play.

Rewarded SC use the OS-11 `CurrencyLedger`. An idempotent reward request is written before display, checked against the callback's request/profile/placement/type/amount, and atomically saved with the ledger. Reusing an ID with different reward data is rejected. An online-linked profile cannot receive a local-only reward grant.

Store transactions are never fulfilled from the native callback alone. The server module has additive tables and feature-gated endpoints. Its verifier currently returns unavailable; don't enable purchase features until official store credentials, signature validation, and isolated PostgreSQL tests are configured.

## Lifecycle

- Initialize UI/gameplay without waiting for ad SDK or network.
- Refresh UMP consent only when a native provider is installed; unknown/unavailable fails closed.
- Serialize fullscreen presentations and only request a placement from a safe scene.
- Do not present forced ads during rounds, countdown, pause, tutorials, ranked/duel, Zen, or purchase flows.
- Persist UTC daily counters and grant transactions in the offline save file; monotonic cooldowns are process-local.
- Remove Ads applies only to forced placements. Opt-in rewarded ads remain a separate policy.

## Current release state

Provider contracts, persistence and feature gates exist. Android/iOS SDK bridges, store verification, SSV signature verification, network adapters, and store publisher credentials are not active. This phase is not a store-ready monetization release.
