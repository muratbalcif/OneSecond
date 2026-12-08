class_name RunConfiguration
extends RefCounted

var daily_challenge: DailyChallenge
var mode_id: StringName
var selected_category: StringName
var duration_ms: int
var allow_multitouch: bool
var personalized: bool
var allow_color_only: bool
var practice_difficulty: int
## OS45 single-game practice (Zen only): every round plays this game.
var practice_game: StringName
var seed_override: int
var _requested_duration: int


func _init(duration: int = 1000, multitouch: bool = false, practice: bool = false, color_only: bool = false, mode: StringName = &"classic", category: StringName = &"", practice_level: int = 0, run_seed: int = -1) -> void:
	seed_override = run_seed
	_requested_duration = duration
	practice_difficulty = practice_level
	mode_id = mode
	selected_category = category
	duration_ms = 1000 if mode == &"extreme" else RoundDuration.normalize(duration)
	allow_multitouch = multitouch
	personalized = mode == &"zen" or (practice and mode == &"classic")
	allow_color_only = color_only


func snapshot(seed_value: int = 0) -> RunConfigurationSnapshot:
	return RunConfigurationSnapshot.new(duration_ms, allow_multitouch, personalized, allow_color_only, mode_id, selected_category, practice_difficulty, seed_value, daily_challenge, practice_game)

func validated(registry: MiniGameRegistry) -> RefCounted:
	if daily_challenge != null:
		if mode_id != &"classic" or personalized or not selected_category.is_empty() \
				or daily_challenge.duration_ms != duration_ms \
				or daily_challenge.allow_multitouch != allow_multitouch \
				or daily_challenge.allow_color_only != allow_color_only:
			return null
		return self if daily_challenge.generate(registry).size() == DailyChallenge.ROUND_COUNT else null
	var definition: GameModeDefinition = GameModeRegistry.by_id(mode_id)
	if definition == null or not definition.is_valid():
		return null
	if not definition.untimed and duration_ms not in definition.supported_durations:
		return null
	if mode_id == &"extreme" and _requested_duration != definition.default_duration_ms:
		return null
	if definition.category_required and selected_category.is_empty():
		return null
	if not definition.category_required and not definition.untimed and not selected_category.is_empty():
		return null
	if practice_difficulty < 0 or practice_difficulty > 10 or (practice_difficulty > 0 and not definition.untimed):
		return null
	if not practice_game.is_empty() and (not definition.untimed or registry.definitions.all(
			func(game: MiniGameDefinition) -> bool: return game.id != practice_game)):
		return null
	var cfg: RunConfigurationSnapshot = snapshot()
	var first: int = practice_difficulty if practice_difficulty > 0 else definition.minimum_level
	var last: int = practice_difficulty if practice_difficulty > 0 else 10
	for level: int in range(first, last + 1):
		if not ModePolicy.eligible_for(registry, cfg, level).is_empty():
			return self
	return null
