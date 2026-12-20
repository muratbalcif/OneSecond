class_name PlayLevel
extends RefCounted

## Four difficulty levels over the round time. The level is always read from the saved round time, so the two can
## never disagree; the 4 s round has no level. Every round time keeps its own records, and competitive rules ignore it.
const IDS: Array[StringName] = [&"easy", &"medium", &"hard", &"expert"]
const DURATIONS: Array[int] = [5000, 3000, 2000, 1000]


static func for_duration(duration_ms: int) -> StringName:
	var index: int = DURATIONS.find(duration_ms)
	return IDS[index] if index >= 0 else &""


static func label_key(id: StringName) -> String:
	return "PLAY_LEVEL_" + String(id).to_upper() if id in IDS else "PLAY_LEVEL_CUSTOM"


## Games that appear a little more often at a level; a preference, never a restriction. Medium keeps the even mix.
static func recommended(registry: MiniGameRegistry, id: StringName) -> Array[StringName]:
	var games: Array[StringName] = []
	if registry != null:
		for game: MiniGameDefinition in registry.definitions:
			if game != null and _suits(game, id):
				games.append(game.id)
	return games


static func _suits(game: MiniGameDefinition, id: StringName) -> bool:
	match id:
		&"easy":
			return game.minimum_difficulty <= 2 and game.interaction_steps == 1 and game.mechanic_id() not in GameCatalog.MOVING
		&"hard":
			return game.minimum_difficulty >= 2 and game.minimum_duration_ms <= 2000 \
				and game.family_id() in [&"memory", &"logic", &"math", &"attention"]
		&"expert":
			return game.minimum_difficulty >= 3 and game.minimum_duration_ms <= 1000
	return false
