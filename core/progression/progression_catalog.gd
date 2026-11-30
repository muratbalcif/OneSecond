class_name ProgressionCatalog
extends RefCounted

const RULES: ProgressionRules = preload("res://data/progression/progression_rules.tres")
# JSON numbers remain exact under this cap, including after repeated reloads.
const MAX_XP: int = 9007199254740991


static func threshold(level: int) -> int:
	var total: int = 0
	for index: int in range(clampi(level, 1, RULES.maximum_level) - 1):
		var incremental: int = RULES.base_level_xp + RULES.linear_level_xp * index \
			+ RULES.quadratic_level_xp * index * index
		total = mini(MAX_XP, total + incremental)
	return total


static func level_for(xp: int) -> int:
	var total: int = 0
	for index: int in range(RULES.maximum_level - 1):
		total += RULES.base_level_xp + RULES.linear_level_xp * index \
			+ RULES.quadratic_level_xp * index * index
		if xp < total:
			return index + 1
	return RULES.maximum_level


static func rotation(period: String, pool: Array[Dictionary], count: int) -> Array[Dictionary]:
	var ordered: Array[Dictionary] = pool.duplicate()
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (period + ":" + String(a["id"])).sha256_text() \
			< (period + ":" + String(b["id"])).sha256_text())
	var chosen: Array[Dictionary] = []
	var metrics: Dictionary = {}
	for rule: Dictionary in ordered:
		var metric: String = rule["metric"]
		if metrics.has(metric):
			continue
		chosen.append(rule)
		metrics[metric] = true
		if chosen.size() == count:
			break
	return chosen
