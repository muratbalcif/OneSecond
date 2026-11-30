# Cosmetic catalog

The shipped catalog version is `1` and contains exactly 120 enabled definitions. IDs and counts are validated by `CosmeticCatalog.validate()` and `tests/os11_catalog.gd`. Price, unlock policy, category, rarity, localized keys, preview path and gameplay-safe resource are data, not UI strings.

| Category | Count | IDs |
|---|---:|---|
| Themes | 15 | `theme_original`, `theme_cyberpunk`, `theme_ocean`, `theme_sunset`, `theme_minimal_light`, `theme_minimal_dark`, `theme_gold`, `theme_forest`, `theme_galaxy`, `theme_ice`, `theme_volcano`, `theme_candy`, `theme_retro`, `theme_midnight`, `theme_aurora` |
| Shape packs | 10 | `shape_classic`, `shape_neon`, `shape_crystal`, `shape_pixel`, `shape_candy`, `shape_metal`, `shape_outline`, `shape_glass`, `shape_retro`, `shape_space` |
| Effects | 10 | `effect_default`, `effect_star_burst`, `effect_electric`, `effect_confetti`, `effect_galaxy_dust`, `effect_pixel_burst`, `effect_fireworks`, `effect_ice_shards`, `effect_gold_spark`, `effect_soft_ripple` |
| Sounds | 5 | `sound_default`, `sound_arcade`, `sound_soft`, `sound_retro`, `sound_space` |
| Avatars | 30 | `avatar_default`, `avatar_robot`, `avatar_fox`, `avatar_cat`, `avatar_dog`, `avatar_panda`, `avatar_owl`, `avatar_penguin`, `avatar_lion`, `avatar_tiger`, `avatar_bear`, `avatar_rabbit`, `avatar_frog`, `avatar_octopus`, `avatar_alien`, `avatar_astronaut`, `avatar_ghost`, `avatar_ninja`, `avatar_knight`, `avatar_wizard`, `avatar_dragon`, `avatar_phoenix`, `avatar_pixel`, `avatar_crystal`, `avatar_neon`, `avatar_sun`, `avatar_moon`, `avatar_star`, `avatar_lightning`, `avatar_crown` |
| Frames | 15 | `frame_default`, `frame_bronze`, `frame_silver`, `frame_gold`, `frame_platinum`, `frame_diamond`, `frame_neon`, `frame_galaxy`, `frame_fire`, `frame_ice`, `frame_forest`, `frame_pixel`, `frame_crystal`, `frame_royal`, `frame_legendary` |
| Titles | 20 | `title_rookie`, `title_quick_finger`, `title_reflex_master`, `title_speedster`, `title_unstoppable`, `title_one_second`, `title_survivor`, `title_marathon_runner`, `title_zen_master`, `title_extreme_player`, `title_shape_master`, `title_color_master`, `title_daily_champion`, `title_weekly_champion`, `title_streak_master`, `title_neon_runner`, `title_precision_master`, `title_elite`, `title_legend`, `title_grandmaster` |
| Badges | 15 | `badge_rookie`, `badge_reflex`, `badge_speed`, `badge_precision`, `badge_survival`, `badge_marathon`, `badge_zen`, `badge_extreme`, `badge_daily`, `badge_weekly`, `badge_streak`, `badge_silver`, `badge_gold`, `badge_diamond`, `badge_legendary` |

Eight cosmetics are free defaults. Common/rare/epic/legendary catalog price bands are represented as 180/550/1100/2200 SC. Player-level and achievement policies are distinct from currency offers. Existing OS-09 entitlement IDs map to the new display IDs without deleting the source record. Bundle IDs and item membership are fixed in the four bundle resources.

All icon art is original generated SVG. Sound packs contain short procedural PCM WAV cues. There are no external URLs, brand marks, or third-party character assets. See [asset license notes](ASSET_LICENSES.md).
