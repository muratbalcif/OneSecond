# Cosmetic synchronization

The backend schema has player-scoped wallets, transaction history, entitlements, loadout revisions, purchase records, catalog rows and deterministic bundle membership. `/api/v1/cosmetics/catalog`, inventory/loadout, `/api/v1/economy/wallet` and transactions, plus `/api/v1/shop` routes are behind `AuthGuard` and explicit feature flags. Purchases accept offer ID, expected catalog version and idempotency key; they never accept a client price.

All nine OS-11 feature flags default off and are also gated by `FEATURE_ONLINE_AUTH`. The additive Prisma migration populates all 120 catalog items and four bundles; `test/run-isolated.sh` creates a temporary PostgreSQL/Redis environment and applies migrations without destructive `db push`.

Godot's existing OS-10 client currently synchronizes competitive data only. Wallet rewards, pending transaction import, cosmetic inventory, loadout revision conflict handling, account switching, and public profile appearance have not been connected. Local entitlements remain local-only and are not silently promoted to verified online ownership. The backend does not merge client balances.
