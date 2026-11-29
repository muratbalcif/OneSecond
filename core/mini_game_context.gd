class_name MiniGameContext
extends RefCounted

var definition: MiniGameDefinition
var round_id: int
var difficulty: int
var seed_value: int
var _read_elapsed: Callable


func _init(game: MiniGameDefinition, round_number: int, level: int, round_seed: int) -> void:
	definition = game
	round_id = round_number
	difficulty = level
	seed_value = round_seed



func bind_elapsed_clock(read_elapsed: Callable) -> void:
	_read_elapsed = read_elapsed


func active_elapsed_usec() -> int:
	return int(_read_elapsed.call()) if _read_elapsed.is_valid() else 0
