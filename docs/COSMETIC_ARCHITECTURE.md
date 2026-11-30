# Cosmetic architecture

OS-11 adds a local-first cosmetic domain without putting it in scoring or round timing. `CosmeticDefinition` resources are indexed by `CosmeticCatalog`; `CosmeticInventory` owns entitlement validation and `CosmeticLoadout` owns the typed selected appearance. `CosmeticService` is the only application service that persists the local inventory and economy. `SaveStore` writes both JSON sections in one atomic replacement.

The only new client autoload is `CosmeticService`. It depends on `SaveService`, `ProgressionService` and `SettingsService`; UI and audio reach it through existing scene and audio services. The scene router reapplies the active Godot Theme on navigation. A temporary preview never changes `CosmeticLoadout`.

Data lives under `data/cosmetics/` and original SVG/audio files under `assets/cosmetics/`. The generator at `tools/generate_os11_catalog.py` writes the 120 stable definitions, preview art, sound resources and EN/TR names. The backend has a separate relational catalog copy inserted by an additive Prisma migration.

## Boundaries

- Cosmetic definitions can configure appearance, never gameplay rules, score, collision, response deadlines, difficulty, lives, or ranked evidence.
- Themes drive UI presentation tokens. Gameplay answer colors continue to come from each microgame.
- Shape definitions expose allow/deny compatibility metadata. The `shape_glass` pack is disabled for size, silhouette, mirror and color-recognition games.
- Effects remain bounded and use existing feedback timing. Audio keeps the existing buses, voice pool and background mute rules.
- Offline purchases use the local transaction ledger. The backend independently validates catalog prices and executes online purchases in one PostgreSQL transaction.
- The OS-10 cloud client does not yet synchronize the OS-11 wallet or loadout. Authenticated purchases are therefore gated until the client API adapter is delivered.

See [catalog](COSMETIC_CATALOG.md), [economy](GAME_ECONOMY.md), [shop](SHOP_SYSTEM.md), and [sync](COSMETIC_SYNC.md).
