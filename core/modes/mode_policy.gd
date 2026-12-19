class_name ModePolicy
extends RefCounted

enum Outcome { END_RUN, CONTINUE, AWAIT_PRACTICE }

const ZEN_GAMES: Array[StringName] = [
	&"tap_target", &"color_choice", &"largest_shape", &"odd_shape", &"smallest_shape",
	&"missing_number", &"quick_math", &"count_objects", &"mirror_match", &"missing_piece",
	&"hold_release", &"dodge_obstacle", &"gravity_switch", &"rule_switch",
	&"more_dots", &"spot_difference", &"hidden_objects", &"tangled_lines", &"dice_total", &"closest_number", &"make_sum",
	&"balance_scale", &"gear_train", &"turn_compass", &"map_route", &"block_count", &"missing_object", &"linked_memory",
	&"missing_letter", &"real_word", &"odd_word", &"word_opposites", &"word_scramble", &"pop_all", &"trace_path", &"swipe_combo",
]
const SHORT_MARATHON_GAMES: Array[StringName] = [
	&"tap_target", &"color_choice", &"largest_shape", &"odd_shape", &"smallest_shape",
	&"color_conflict", &"arrow_hunt",
]

var definition: GameModeDefinition


func _init(mode: GameModeDefinition) -> void:
	definition = mode


func difficulty(baseline: int, practice_level: int) -> int:
	if definition.untimed and practice_level > 0:
		return practice_level
	return clampi(baseline + definition.minimum_level - 1, 1, 10)


func after_failure(lives: int) -> Outcome:
	match definition.failure:
		GameModeDefinition.Failure.DEDUCT_LIFE:
			return Outcome.CONTINUE if lives > 0 else Outcome.END_RUN
		GameModeDefinition.Failure.CONTINUE:
			return Outcome.CONTINUE
		GameModeDefinition.Failure.PRACTICE:
			return Outcome.AWAIT_PRACTICE
	return Outcome.END_RUN


static func eligible_for(registry: MiniGameRegistry, snapshot: RunConfigurationSnapshot, level: int) -> Array[MiniGameDefinition]:
	var definitions: Array[MiniGameDefinition] = []
	if registry == null or (snapshot.mode_id == &"category_master" and snapshot.selected_category.is_empty()):
		return definitions
	var mode: GameModeDefinition = GameModeRegistry.by_id(snapshot.mode_id)
	if mode == null:
		return definitions
	for game: MiniGameDefinition in registry.eligible(level, snapshot.allow_multitouch and mode.allows_multitouch,
			snapshot.duration_ms, snapshot.allow_color_only, snapshot.selected_category):
		if not snapshot.practice_game.is_empty():
			if mode.untimed and game.id == snapshot.practice_game:
				definitions.append(game)
		elif not game.modes.is_empty() and snapshot.mode_id not in game.modes:
			continue
		elif not mode.untimed or game.id in ZEN_GAMES:
			definitions.append(game)
	return definitions


static func minimum_active_ms(game: MiniGameDefinition, duration_ms: int, modified: bool) -> int:
	if not modified and game.id in SHORT_MARATHON_GAMES:
		return mini(400, duration_ms)
	return duration_ms
