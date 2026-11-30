extends SceneTree

const EXPECTED_IDS: Array[String] = [
	"theme_original", "theme_cyberpunk", "theme_ocean", "theme_sunset", "theme_minimal_light",
	"theme_minimal_dark", "theme_gold", "theme_forest", "theme_galaxy", "theme_ice", "theme_volcano",
	"theme_candy", "theme_retro", "theme_midnight", "theme_aurora",
	"shape_classic", "shape_neon", "shape_crystal", "shape_pixel", "shape_candy", "shape_metal",
	"shape_outline", "shape_glass", "shape_retro", "shape_space",
	"effect_default", "effect_star_burst", "effect_electric", "effect_confetti", "effect_galaxy_dust",
	"effect_pixel_burst", "effect_fireworks", "effect_ice_shards", "effect_gold_spark", "effect_soft_ripple",
	"sound_default", "sound_arcade", "sound_soft", "sound_retro", "sound_space",
	"avatar_default", "avatar_robot", "avatar_fox", "avatar_cat", "avatar_dog", "avatar_panda",
	"avatar_owl", "avatar_penguin", "avatar_lion", "avatar_tiger", "avatar_bear", "avatar_rabbit",
	"avatar_frog", "avatar_octopus", "avatar_alien", "avatar_astronaut", "avatar_ghost", "avatar_ninja",
	"avatar_knight", "avatar_wizard", "avatar_dragon", "avatar_phoenix", "avatar_pixel", "avatar_crystal",
	"avatar_neon", "avatar_sun", "avatar_moon", "avatar_star", "avatar_lightning", "avatar_crown",
	"frame_default", "frame_bronze", "frame_silver", "frame_gold", "frame_platinum", "frame_diamond",
	"frame_neon", "frame_galaxy", "frame_fire", "frame_ice", "frame_forest", "frame_pixel",
	"frame_crystal", "frame_royal", "frame_legendary",
	"title_rookie", "title_quick_finger", "title_reflex_master", "title_speedster", "title_unstoppable",
	"title_one_second", "title_survivor", "title_marathon_runner", "title_zen_master", "title_extreme_player",
	"title_shape_master", "title_color_master", "title_daily_champion", "title_weekly_champion",
	"title_streak_master", "title_neon_runner", "title_precision_master", "title_elite", "title_legend",
	"title_grandmaster",
	"badge_rookie", "badge_reflex", "badge_speed", "badge_precision", "badge_survival", "badge_marathon",
	"badge_zen", "badge_extreme", "badge_daily", "badge_weekly", "badge_streak", "badge_silver",
	"badge_gold", "badge_diamond", "badge_legendary",
]

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var catalog: Resource = load("res://data/cosmetics/catalog.tres")
	_check(catalog != null, "catalog resource loads")
	if catalog != null:
		var items: Array = catalog.all_items()
		_check(items.size() == 120, "catalog contains exactly 120 definitions")
		var actual_ids: Array[String] = []
		var unique_ids: Dictionary = {}
		for item: Variant in items:
			_check(item is Resource, "catalog entry is a resource")
			if item is Resource:
				var cosmetic_id: String = str(item.get("cosmetic_id"))
				actual_ids.append(cosmetic_id)
				unique_ids[cosmetic_id] = true
				_check(bool(item.get("enabled")), "%s is enabled" % cosmetic_id)
				var asset_reference: String = str(item.get("asset_reference"))
				_check(ResourceLoader.exists(asset_reference), "%s asset exists" % cosmetic_id)
		_check(unique_ids.size() == actual_ids.size(), "catalog IDs are unique")
		_check(actual_ids == EXPECTED_IDS, "catalog IDs match the OS-11 contract")
		var catalog_errors: PackedStringArray = catalog.validate()
		_check(catalog_errors.is_empty(), "production catalog validation errors: " + ", ".join(catalog_errors))
		_check(catalog.bundles.size() == 4, "four deterministic bundles are configured")
	print("OS-11 catalog: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	printerr("FAIL: " + message)
