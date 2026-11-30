# Shape skins

Shape packs are `ShapeSkinDefinition` resources containing a stable ID, renderer style, accent, conservative decoration strength and compatible/incompatible microgame IDs. Cosmetic callers should query `CosmeticService.shape_configuration(game_id)`; incompatible packs return `shape_classic`.

`shape_glass` is explicitly excluded from largest/smallest comparisons, odd-shape and mirror recognition, and color memory/conflict. Its decoration strength is capped at 0.15. Semantic colors and logical dimensions belong to the microgame and must not be replaced by a cosmetic accent.

The current phase supplies the catalog metadata, safe fallback and previews. Existing individual microgame draw routines have not all been converted to consume these skin resources, so in-game shape rendering is a known OS-11 limitation. No hitboxes or challenge generation were changed.
