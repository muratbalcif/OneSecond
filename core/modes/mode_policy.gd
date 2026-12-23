class_name ModePolicy
extends RefCounted

enum Outcome { END_RUN, CONTINUE, AWAIT_PRACTICE }

## The only games a mode leaves out because of its own mechanics, and why. Everything else comes from general
## rules: round length (Extreme is fixed at 1 s), chosen category, one-handed and colour accessibility settings.
const UNTIMED_INCOMPATIBLE: Dictionary[StringName, String] = {
	&"dont_tap": "Won by letting the round timer run out; Zen has no round timer, so it would never end.",
	&"word_color_match": "A mismatch is won by letting the round timer run out; Zen has no round timer.",
}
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
			RoundDuration.VALUES.max() if mode.untimed else snapshot.duration_ms, snapshot.allow_color_only, snapshot.selected_category):
		if not snapshot.practice_game.is_empty():
			if mode.untimed and game.id == snapshot.practice_game:
				definitions.append(game)
		elif not game.modes.is_empty() and snapshot.mode_id not in game.modes:
			continue
		elif not mode.untimed or game.id not in UNTIMED_INCOMPATIBLE:
			definitions.append(game)
	return definitions


static func minimum_active_ms(game: MiniGameDefinition, duration_ms: int, modified: bool) -> int:
	if not modified and game.id in SHORT_MARATHON_GAMES:
		return mini(400, duration_ms)
	return duration_ms
