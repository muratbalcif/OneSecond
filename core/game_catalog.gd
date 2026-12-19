class_name GameCatalog
extends RefCounted

## Player-facing catalog view over the registry: localized names, library groups and practice levels.
## Counts always come from the registered definitions; nothing here is hardcoded per total.

const FAMILIES: Array[StringName] = [&"reflex", &"memory", &"attention", &"logic", &"math", &"spatial", &"language", &"coordination"]
const FILTERS: Array[StringName] = [&"all", &"recommended", &"favorites", &"recent", &"reflex", &"memory", &"attention", &"logic",
	&"math", &"spatial", &"language", &"coordination", &"hard", &"expert"]
## Mechanics whose objects keep moving while the player answers.
const MOVING: Array[StringName] = [&"catch_moving", &"stop_in_zone", &"avoid_obstacle", &"steer_object", &"watch_two",
	&"moving_decoy", &"track_objects", &"keep_rhythm"]
## Games added in OS45; only these show a first-encounter tutorial, so existing players are not interrupted.
const OS45_GAMES: Array[StringName] = [&"math_chain", &"symbol_decoder", &"missing_pattern", &"double_rule", &"logic_grid",
	&"visual_trap", &"memory_grid", &"path_memory", &"reverse_memory", &"number_hunt", &"color_conflict_pro",
	&"rotating_shapes", &"fake_target", &"target_sequence", &"dual_focus", &"precision_stop"]
const OS46_GAMES: Array[StringName] = [&"more_dots", &"spot_difference", &"hidden_objects", &"tangled_lines", &"multi_tracker",
	&"pop_all", &"alternating_targets", &"rhythm_tap", &"swipe_combo", &"trace_path", &"dice_total", &"closest_number",
	&"make_sum", &"balance_scale", &"gear_train", &"turn_compass", &"map_route", &"block_count", &"missing_object",
	&"linked_memory", &"missing_letter", &"real_word", &"odd_word", &"word_opposites", &"word_scramble"]
## Practice level per tier; raised to the game's unlock level when needed.
const TIER_LEVELS: Array[int] = [2, 5, 7, 9]


static func title_key(id: StringName) -> String:
	return "GAME_" + String(id).to_upper()


## Games whose rule needs a first explanation. The other new ones unlock at level 1-2 and their prompt says it all;
## a help sheet for each would interrupt a new player's first runs again and again.
static func has_tutorial(id: StringName) -> bool:
	return id in OS45_GAMES or id in [&"multi_tracker", &"rhythm_tap", &"word_scramble", &"gear_train", &"turn_compass",
		&"block_count", &"linked_memory"]


static func groups(definition: MiniGameDefinition) -> Array[StringName]:
	var out: Array[StringName] = [&"all", definition.family_id()]
	# Hard and Expert list the games that unlock late, i.e. the advanced mechanics.
	if definition.minimum_difficulty >= 4:
		out.append(&"hard")
	if definition.minimum_difficulty >= 5:
		out.append(&"expert")
	return out


## What a player should know before choosing a game, as message keys.
static func accessibility_notes(definition: MiniGameDefinition) -> Array[String]:
	var notes: Array[String] = []
	if definition.mechanic_id() in MOVING:
		notes.append("LIBRARY_HAS_MOTION")
	if definition.requires_color_discrimination:
		notes.append("LIBRARY_NEEDS_COLOR")
	return notes


static func matches(definition: MiniGameDefinition, filter: StringName, query: String) -> bool:
	if not definition.enabled or filter not in groups(definition):
		return false
	return matches_query(definition, query)


static func matches_query(definition: MiniGameDefinition, query: String) -> bool:
	var needle: String = query.strip_edges().to_lower()
	return needle.is_empty() or TranslationServer.translate(title_key(definition.id)).to_lower().contains(needle)


static func practice_level(definition: MiniGameDefinition, tier: int) -> int:
	return clampi(maxi(TIER_LEVELS[clampi(tier, 0, 3)], definition.minimum_difficulty), 1, 10)


static func practice_duration(definition: MiniGameDefinition) -> int:
	return clampi(maxi(definition.recommended_duration_ms, definition.hard_minimum_duration_ms), definition.minimum_duration_ms,
		definition.maximum_duration_ms)
