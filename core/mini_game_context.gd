class_name MiniGameContext
extends RefCounted

var definition: MiniGameDefinition
var round_id: int
var difficulty: int
var seed_value: int
var modifier: ChallengeModifierDefinition
var _duration_ms: int
var duration_ms: int:
	get: return _duration_ms
	set(_value): pass
var _read_elapsed: Callable
## Competitive round (Ranked/Duel/Daily/AI Battle): the catalog challenge this scene must render
## instead of generating its own question. Empty in Classic, Survival and Marathon.
var challenge: Dictionary = {}


func _init(game: MiniGameDefinition, round_number: int, level: int, round_seed: int, duration: int = 1000,
		challenge_modifier: ChallengeModifierDefinition = null) -> void:
	definition = game
	round_id = round_number
	difficulty = level
	seed_value = round_seed
	_duration_ms = RoundDuration.normalize(duration)
	modifier = challenge_modifier


## Competitive rounds keep the catalog's exact duration (e.g. 2500 ms), which `normalize` would turn into 1000.
func bind_challenge(round_challenge: Dictionary) -> void:
	challenge = round_challenge
	_duration_ms = int(round_challenge.get("duration_ms", _duration_ms))


func bind_elapsed_clock(read_elapsed: Callable) -> void:
	_read_elapsed = read_elapsed


func active_elapsed_usec() -> int:
	return int(_read_elapsed.call()) if _read_elapsed.is_valid() else 0
