class_name MiniGameSelector
extends RefCounted

const HISTORY_SIZE: int = 5

var _recent_ids: Array[StringName] = []
var _recent_categories: Array[StringName] = []
var _misses: Dictionary[StringName, int] = {}
var _live_weights: Dictionary
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(run_seed: int, live_weights: Dictionary = {}) -> void:
	_rng.seed = run_seed
	_live_weights = live_weights.duplicate()


func pick(registry: MiniGameRegistry, level: int, allow_multitouch: bool = false, duration_ms: int = 1000,
		allow_color_only: bool = false, profile: PlayerSkillProfile = null, category: StringName = &"") -> MiniGameDefinition:
	return pick_candidates(registry.eligible(level, allow_multitouch, duration_ms, allow_color_only, category), profile)


func pick_candidates(candidates: Array[MiniGameDefinition], profile: PlayerSkillProfile = null) -> MiniGameDefinition:
	var matches: Array[MiniGameDefinition] = candidates.duplicate()
	if matches.is_empty():
		return null
	for candidate: MiniGameDefinition in matches:
		_misses[candidate.id] = _misses.get(candidate.id, 0) + 1
	# OS45: skip the last five games while the pool allows it, then never a third game in a row from one category.
	# Each filter only narrows a non-empty pool, so a small pool degrades safely and nothing loops.
	matches = _narrow(matches, func(game: MiniGameDefinition) -> bool: return not game.id in _recent_ids)
	if matches.size() > 1 and not _recent_ids.is_empty():
		matches = _narrow(matches, func(game: MiniGameDefinition) -> bool: return game.id != _recent_ids.back())
	if _recent_categories.size() >= 2 and _recent_categories[-1] == _recent_categories[-2]:
		var streak: StringName = _recent_categories[-1]
		matches = _narrow(matches, func(game: MiniGameDefinition) -> bool: return game.category != streak)
	if not _live_weights.is_empty() and matches.size() > 2:
		var diverse: Array[MiniGameDefinition] = matches.filter(func(game: MiniGameDefinition) -> bool:
			return _recent_ids.count(game.id) < 2)
		if not diverse.is_empty():
			matches = diverse
	var selected: MiniGameDefinition = _draw(matches, profile)
	remember(selected)
	return selected


func _narrow(matches: Array[MiniGameDefinition], keep: Callable) -> Array[MiniGameDefinition]:
	var kept: Array[MiniGameDefinition] = []
	for game: MiniGameDefinition in matches:
		if keep.call(game):
			kept.append(game)
	return kept if not kept.is_empty() else matches


func remember(definition: MiniGameDefinition) -> void:
	_misses[definition.id] = 0
	_recent_ids.append(definition.id)
	_recent_categories.append(definition.category)
	if _recent_ids.size() > HISTORY_SIZE:
		_recent_ids.pop_front()
		_recent_categories.pop_front()


func _draw(matches: Array[MiniGameDefinition], profile: PlayerSkillProfile) -> MiniGameDefinition:
	var weights: Array[int] = []
	var total: int = 0
	var overdue: MiniGameDefinition
	var overdue_age: int = matches.size() * 3
	for candidate: MiniGameDefinition in matches:
		var age: int = _misses[candidate.id]
		if age > overdue_age:
			overdue = candidate
			overdue_age = age
		var recent: int = 2 * _recent_ids.count(candidate.id) + _recent_categories.count(candidate.category)
		var weight: int = maxi(1, 8 - recent * 2) + mini(age, 12)
		if profile != null and profile.category_count(candidate.category) >= 4:
			# Personalization is opt-in. Keep category bias too small to defeat diversity.
			weight += roundi((1.0 - profile.category_rate(candidate.category)) * 2.0)
		weight *= int(_live_weights.get(candidate.id, 100)) if not _live_weights.is_empty() else 1
		# OS45 catalog weight: 100 is neutral, so existing games keep their exact seeded order.
		if candidate.selection_weight != 100:
			weight = maxi(1, weight * candidate.selection_weight / 100)
		weights.append(weight)
		total += weight
	if overdue != null:
		return overdue
	var slot: int = _rng.randi_range(0, total - 1)
	for index: int in range(matches.size()):
		slot -= weights[index]
		if slot < 0:
			return matches[index]
	return matches.back()


func next_seed() -> int:
	return _rng.randi()
