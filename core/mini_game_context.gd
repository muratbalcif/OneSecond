class_name MiniGameContext
extends RefCounted

var definition: MiniGameDefinition
var round_id: int
var difficulty: int
var seed_value: int


func _init(game: MiniGameDefinition, round_number: int, level: int, round_seed: int) -> void:
	definition = game
	round_id = round_number
	difficulty = level
	seed_value = round_seed
