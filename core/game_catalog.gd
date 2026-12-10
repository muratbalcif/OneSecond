class_name GameCatalog
extends RefCounted

## Player-facing catalog view over the registry: localized names, library groups and practice levels.
## Counts always come from the registered definitions; nothing here is hardcoded per total.

const FILTERS: Array[StringName] = [&"all", &"reflex", &"memory", &"attention", &"logic", &"precision", &"calculation", &"hard", &"expert"]
const PRECISION: Array[StringName] = [&"perfect_timing", &"stop_the_bar", &"precision_stop", &"hold_release", &"catch_falling",
	&"moving_target", &"drag_to_target"]
const CALCULATION: Array[StringName] = [&"quick_math", &"math_chain", &"symbol_decoder", &"biggest_number", &"even_odd",
	&"missing_number", &"true_false", &"count_objects"]
## Games added in OS45; only these show a first-encounter tutorial, so existing players are not interrupted.
const OS45_GAMES: Array[StringName] = [&"math_chain", &"symbol_decoder", &"missing_pattern", &"double_rule", &"logic_grid",
	&"visual_trap", &"memory_grid", &"path_memory", &"reverse_memory", &"number_hunt", &"color_conflict_pro",
	&"rotating_shapes", &"fake_target", &"target_sequence", &"dual_focus", &"precision_stop"]
## Practice level per tier; raised to the game's unlock level when needed.
const TIER_LEVELS: Array[int] = [2, 5, 7, 9]


static func title_key(id: StringName) -> String:
	return "GAME_" + String(id).to_upper()


static func groups(definition: MiniGameDefinition) -> Array[StringName]:
	var out: Array[StringName] = [&"all"]
	if definition.id in PRECISION:
		out.append(&"precision")
	if definition.id in CALCULATION:
		out.append(&"calculation")
	match definition.category:
		&"memory": out.append(&"memory")
		&"logic", &"shape": out.append(&"logic")
		&"attention", &"color": out.append(&"attention")
		_: if definition.id not in PRECISION: out.append(&"reflex")
	# Hard and Expert list the games that unlock late, i.e. the advanced mechanics.
	if definition.minimum_difficulty >= 4:
		out.append(&"hard")
	if definition.minimum_difficulty >= 5:
		out.append(&"expert")
	return out


static func matches(definition: MiniGameDefinition, filter: StringName, query: String) -> bool:
	if not definition.enabled or filter not in groups(definition):
		return false
	var needle: String = query.strip_edges().to_lower()
	return needle.is_empty() or TranslationServer.translate(title_key(definition.id)).to_lower().contains(needle)


static func practice_level(definition: MiniGameDefinition, tier: int) -> int:
	return clampi(maxi(TIER_LEVELS[clampi(tier, 0, 3)], definition.minimum_difficulty), 1, 10)


static func practice_duration(definition: MiniGameDefinition) -> int:
	return clampi(maxi(definition.recommended_duration_ms, definition.minimum_duration_ms), definition.minimum_duration_ms,
		definition.maximum_duration_ms)
