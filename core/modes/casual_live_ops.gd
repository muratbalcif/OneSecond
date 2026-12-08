extends RefCounted

const SUPPORTED: Array[StringName] = [&"classic", &"survival", &"zen", &"marathon"]


static func for_run(registry: MiniGameRegistry, config: RunConfigurationSnapshot, games: Dictionary) -> Dictionary:
	if games.is_empty() or config.daily_challenge != null or config.mode_id not in SUPPORTED:
		return {}
	var first: int = config.practice_difficulty if config.practice_difficulty > 0 else 1
	var last: int = config.practice_difficulty if config.practice_difficulty > 0 else 10
	for level: int in range(first, last + 1):
		var local: Array[MiniGameDefinition] = ModePolicy.eligible_for(registry, config, level)
		if not filtered(local, config, level, games).is_empty():
			return games.duplicate(true)
	return {}


static func filtered(local: Array[MiniGameDefinition], config: RunConfigurationSnapshot,
		level: int, games: Dictionary) -> Array[MiniGameDefinition]:
	if games.is_empty():
		return local
	var pool: Array[MiniGameDefinition] = []
	for game: MiniGameDefinition in local:
		var rule: Dictionary = games.get(String(game.id), {})
		var modes: Array = rule.get("modes", [])
		var mode_allowed: bool = not rule.has("modes") or String(config.mode_id) in modes 			or (config.mode_id == &"zen" and "practice" in modes)
		if rule.get("enabled", true) and rule.get("weight", 100) > 0 and mode_allowed 				and level >= rule.get("min_difficulty", 1) and level <= rule.get("max_difficulty", 10) 				and (not rule.has("round_durations_ms") or config.duration_ms in rule["round_durations_ms"]):
			pool.append(game)
	return pool


static func weights(games: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for id: String in games:
		result[StringName(id)] = int(games[id].get("weight", 100))
	return result
