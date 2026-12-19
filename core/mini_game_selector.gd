class_name MiniGameSelector
extends RefCounted

## OS46 rotation: a weighted shuffle-bag over the eligible pool. Every rule only narrows a non-empty list, so a
## pick is bounded (a fixed number of passes, no retries) and always returns a game when the pool has one.
## Competitive rounds never come here; their sequences are fixed by the server or by the daily seed.

## Why a rule could not be kept, in the order the rules are given up.
const KEPT: StringName = &"none"
const SMALL_POOL: StringName = &"small_pool"
const FAMILY_LIMIT: StringName = &"family"
const MECHANIC_LIMIT: StringName = &"mechanic"
const MAX_FAMILY_STREAK: int = 2

var history: RotationHistory
## Result of the last pick: the first rule that had to give way and a 0-100 diversity score.
var relaxed: StringName = KEPT
var diversity_score: int = 0
## Games recommended for the player's experience profile; a preference, never a restriction.
var preferred: Array[StringName] = []
var day: String = ProgressionClock.day(int(Time.get_unix_time_from_system()))
var _live_weights: Dictionary
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(run_seed: int, live_weights: Dictionary = {}, exposure: RotationHistory = null) -> void:
	_rng.seed = run_seed
	_live_weights = live_weights.duplicate()
	history = exposure if exposure != null else RotationHistory.new()


func pick(registry: MiniGameRegistry, level: int, allow_multitouch: bool = false, duration_ms: int = 1000,
		allow_color_only: bool = false, profile: PlayerSkillProfile = null, category: StringName = &"") -> MiniGameDefinition:
	return pick_candidates(registry.eligible(level, allow_multitouch, duration_ms, allow_color_only, category), profile)


func pick_candidates(candidates: Array[MiniGameDefinition], profile: PlayerSkillProfile = null) -> MiniGameDefinition:
	relaxed = KEPT
	diversity_score = 0
	if candidates.is_empty():
		return null
	var window: int = window_for(candidates.size())
	var recent: Array[StringName] = history.ids.slice(maxi(0, history.ids.size() - window))
	var matches: Array[MiniGameDefinition] = _narrow(candidates, SMALL_POOL,
		func(game: MiniGameDefinition) -> bool: return game.id not in recent)
	if window < RotationHistory.WINDOW:
		relaxed = SMALL_POOL
	var families: Array[StringName] = history.families
	if families.size() >= MAX_FAMILY_STREAK and families[-1] == families[-2]:
		matches = _narrow(matches, FAMILY_LIMIT,
			func(game: MiniGameDefinition) -> bool: return game.family_id() != families[-1])
	if not history.mechanics.is_empty():
		matches = _narrow(matches, MECHANIC_LIMIT,
			func(game: MiniGameDefinition) -> bool: return game.mechanic_id() != history.mechanics[-1])
	var selected: MiniGameDefinition = _draw(matches, candidates, profile)
	remember(selected)
	return selected


## Full ten-round window when the pool is larger than it. A smaller pool blocks two thirds of itself, so the next
## game is still not predictable.
@warning_ignore("integer_division")
static func window_for(pool_size: int) -> int:
	return RotationHistory.WINDOW if pool_size > RotationHistory.WINDOW else pool_size * 2 / 3


func _narrow(matches: Array[MiniGameDefinition], rule: StringName, keep: Callable) -> Array[MiniGameDefinition]:
	var kept: Array[MiniGameDefinition] = matches.filter(keep)
	if not kept.is_empty():
		return kept
	if relaxed == KEPT:
		relaxed = rule
	return matches


func remember(definition: MiniGameDefinition) -> void:
	history.remember(definition, day)


func _draw(matches: Array[MiniGameDefinition], pool: Array[MiniGameDefinition], profile: PlayerSkillProfile) -> MiniGameDefinition:
	var family_sizes: Dictionary = {}
	for game: MiniGameDefinition in pool:
		family_sizes[game.family_id()] = true
	var fair_share: float = 1.0 / family_sizes.size()
	var weights: Array[int] = []
	var scores: Array[int] = []
	var sum: int = 0
	for game: MiniGameDefinition in matches:
		var score: int = _diversity(game, pool.size(), fair_share)
		var weight: int = maxi(1, score * score)
		if profile != null and profile.category_count(game.category) >= 4:
			# Personalization is opt-in. Keep category bias too small to defeat diversity.
			weight = roundi(weight * (1.0 + (1.0 - profile.category_rate(game.category)) * 0.2))
		if game.id in preferred:
			weight = weight * 3 / 2
		@warning_ignore("integer_division")
		weight = maxi(1, weight * int(_live_weights.get(game.id, 100)) * game.selection_weight / 10000)
		weights.append(weight)
		scores.append(score)
		sum += weight
	var slot: int = _rng.randi_range(0, sum - 1)
	for index: int in matches.size():
		slot -= weights[index]
		if slot < 0:
			diversity_score = scores[index]
			return matches[index]
	return matches.back()


## 0-100: how long the game has been away, how under-shown its family is, and how rare its mechanic was lately.
func _diversity(game: MiniGameDefinition, pool_size: int, fair_share: float) -> int:
	var away: float = minf(1.0, history.age(game.id) / float(pool_size * 2))
	away = maxf(0.0, away - 0.1 * history.shown_on(day, game.id) / (1.0 + history.total / float(pool_size)))
	var shown: int = maxi(1, history.families.size())
	var share: float = history.families.count(game.family_id()) / float(shown)
	var need: float = clampf(1.0 - share / (fair_share * 2.0), 0.0, 1.0)
	var mechanic: float = 1.0 - history.mechanics.count(game.mechanic_id()) / float(RotationHistory.WINDOW)
	return clampi(roundi(45.0 * away + 40.0 * need + 15.0 * mechanic), 1, 100)


func next_seed() -> int:
	return _rng.randi()
