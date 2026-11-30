# Shop system

The shop displays catalog previews, localized names/descriptions, actual SC prices and balance. Preview is a separate action. Owned items can be equipped immediately; unowned level/achievement/bundle rewards show their acquisition method rather than a misleading zero-price buy action. Bundles list all four deterministic contents and mark owned items.

Local purchase validates enabled/availability policy, ownership, unlock requirements and wallet funds before mutating cloned inventory/ledger state. A single JSON save replacement commits the spend and entitlement together. The client purchase request uses a stable idempotency key and the backend uses a unique `(playerId, idempotencyKey)` plus a serializable transaction, row lock, server-side price, wallet check and atomic entitlement insert.

Partial bundles charge `min(configured_bundle_price, sum_of_unowned_item_prices)`. Already owned items are preserved and never charged. There are no fake discounts. Purchase outcomes are `SUCCESS`, `ALREADY_OWNED`, `INSUFFICIENT_FUNDS`, `ITEM_UNAVAILABLE`, `REQUIREMENT_NOT_MET`, `SYNC_REQUIRED` and `TRANSACTION_FAILED`.

The Godot shop UI is local-only at present. Authenticated profiles are blocked with `SYNC_REQUIRED` until the OS-10 HTTP client receives purchase and inventory synchronization methods. No purchase should be treated as server-confirmed from a local result.
