class_name RankedCatalog
extends RefCounted

const VERSION: int = 2
const ROUND_COUNT: int = 10
const SESSION_DURATION_MS: int = 3000
const ABANDON_PENALTY_RP: int = 15

const GAMES: Array[Dictionary] = [
	{"id": "tap_target", "input_kind": "tap", "duration_ms": 2000, "min_human_reaction_ms": 80, "prompt_key": "TARGET_TAP"},
	{"id": "color_choice", "input_kind": "choice", "duration_ms": 2500, "min_human_reaction_ms": 120, "prompt_key": "CHOOSE_COLOR"},
	{"id": "odd_shape", "input_kind": "choice", "duration_ms": 2500, "min_human_reaction_ms": 140, "prompt_key": "CHOOSE_ODD"},
	{"id": "largest_shape", "input_kind": "choice", "duration_ms": 2500, "min_human_reaction_ms": 140, "prompt_key": "CHOOSE_LARGEST"},
	{"id": "smallest_shape", "input_kind": "choice", "duration_ms": 2500, "min_human_reaction_ms": 140, "prompt_key": "CHOOSE_SMALLEST"},
	{"id": "missing_number", "input_kind": "choice", "duration_ms": 3000, "min_human_reaction_ms": 160, "prompt_key": "FIND_MISSING_NUMBER"},
	{"id": "swipe_direction", "input_kind": "swipe", "duration_ms": 2000, "min_human_reaction_ms": 100, "prompt_key": "SWIPE_DIRECTION"},
	{"id": "quick_math", "input_kind": "choice", "duration_ms": 3000, "min_human_reaction_ms": 180, "prompt_key": "QUICK_MATH"},
	{"id": "color_conflict", "input_kind": "choice", "duration_ms": 2500, "min_human_reaction_ms": 160, "prompt_key": "CHOOSE_TEXT_COLOR"},
	{"id": "dont_tap", "input_kind": "none", "duration_ms": 2000, "min_human_reaction_ms": 0, "prompt_key": "DONT_TAP"},
]


static func contract(id: String) -> Dictionary:
	for game: Dictionary in GAMES:
		if str(game["id"]) == id:
			return game
	return {}


static func _hex(digest: String, start: int, length: int) -> int:
	return digest.substr(start, length).hex_to_int()


static func round_order(seed: String) -> Array[String]:
	var items: Array[Dictionary] = []
	for index: int in GAMES.size():
		items.append({"id": str(GAMES[index]["id"]), "key": ("%s:order:%d" % [seed, index]).sha256_text()})
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a["key"]) < str(b["key"]) if str(a["key"]) != str(b["key"]) else str(a["id"]) < str(b["id"]))
	var ids: Array[String] = []
	for item: Dictionary in items:
		ids.append(str(item["id"]))
	return ids


static func challenge(seed: String, round_id: int) -> Dictionary:
	var order: Array[String] = round_order(seed)
	var microgame_id: String = order[(round_id - 1) % order.size()]
	var game: Dictionary = contract(microgame_id)
	var digest: String = ("%s:%d:%s" % [seed, round_id, microgame_id]).sha256_text()
	match microgame_id:
		"tap_target":
			var x: int = 200 + _hex(digest, 0, 4) % 601
			var y: int = 200 + _hex(digest, 4, 4) % 601
			var radius: int = 120
			return {
				"round_id": round_id, "microgame_id": microgame_id, "duration_ms": int(game["duration_ms"]),
				"input_kind": "tap", "prompt_key": str(game["prompt_key"]), "expected": -1,
				"x": x, "y": y, "radius": radius,
				"challenge_digest": ("%s:%d:%s:%d:%d:%d" % [seed, round_id, microgame_id, x, y, radius]).sha256_text(),
			}
		"dont_tap":
			return {
				"round_id": round_id, "microgame_id": microgame_id, "duration_ms": int(game["duration_ms"]),
				"input_kind": "none", "prompt_key": str(game["prompt_key"]), "expected": -1,
				"challenge_digest": ("%s:%d:%s:hold" % [seed, round_id, microgame_id]).sha256_text(),
			}
		"swipe_direction":
			var expected: int = _hex(digest, 0, 2) % 4
			return {
				"round_id": round_id, "microgame_id": microgame_id, "duration_ms": int(game["duration_ms"]),
				"input_kind": "swipe", "prompt_key": str(game["prompt_key"]), "expected": expected,
				"labels": [["UP", "DOWN", "LEFT", "RIGHT"][expected]],
				"challenge_digest": ("%s:%d:%s:%d" % [seed, round_id, microgame_id, expected]).sha256_text(),
			}
		"quick_math":
			return _math_challenge(seed, round_id, microgame_id, game, digest)
		"missing_number":
			var step: int = 1 + _hex(digest, 0, 2) % 3
			var first: int = 1 + _hex(digest, 2, 2) % 6
			var missing: int = 1 + _hex(digest, 4, 2) % 2
			var answer: int = first + missing * step
			var expected: int = _hex(digest, 6, 2) % 4
			var labels: PackedStringArray = _choice_labels(answer, expected, digest)
			return {
				"round_id": round_id, "microgame_id": microgame_id, "duration_ms": int(game["duration_ms"]),
				"input_kind": "choice", "prompt_key": str(game["prompt_key"]), "expected": expected,
				"labels": labels,
				"challenge_digest": ("%s:%d:%s:%d:%d:%s" % [seed, round_id, microgame_id, expected, answer, ",".join(labels)]).sha256_text(),
			}
		_:
			var expected_choice: int = _hex(digest, 0, 2) % 4
			return {
				"round_id": round_id, "microgame_id": microgame_id, "duration_ms": int(game["duration_ms"]),
				"input_kind": "choice", "prompt_key": str(game["prompt_key"]), "expected": expected_choice,
				"labels": PackedStringArray(["A", "B", "C", "D"]),
				"challenge_digest": ("%s:%d:%s:%d" % [seed, round_id, microgame_id, expected_choice]).sha256_text(),
			}


static func _math_challenge(seed: String, round_id: int, microgame_id: String, game: Dictionary, digest: String) -> Dictionary:
	var op: int = _hex(digest, 0, 2) % 3
	var a: int = 2 + _hex(digest, 2, 2) % 8
	var b: int = 1 + _hex(digest, 4, 2) % 6
	var answer: int = a + b
	var symbol: String = "+"
	if op == 1:
		if a < b:
			var swap: int = a
			a = b
			b = swap
		answer = a - b
		symbol = "−"
	elif op == 2:
		a = 2 + _hex(digest, 2, 2) % 4
		b = 2 + _hex(digest, 4, 2) % 4
		answer = a * b
		symbol = "×"
	var expected: int = _hex(digest, 6, 2) % 4
	var labels: PackedStringArray = _choice_labels(answer, expected, digest)
	return {
		"round_id": round_id, "microgame_id": microgame_id, "duration_ms": int(game["duration_ms"]),
		"input_kind": "choice", "prompt_key": str(game["prompt_key"]), "expected": expected,
		"labels": labels, "expression": "%d %s %d" % [a, symbol, b],
		"challenge_digest": ("%s:%d:%s:%d:%d:%s" % [seed, round_id, microgame_id, expected, answer, ",".join(labels)]).sha256_text(),
	}


static func _choice_labels(answer: int, expected: int, digest: String) -> PackedStringArray:
	var gap: int = 1 + _hex(digest, 8, 2) % 2
	var labels := PackedStringArray()
	for index: int in range(4):
		labels.append(str(answer + (index - expected) * gap))
	var unique: Dictionary = {}
	for label: String in labels:
		unique[label] = true
	if unique.size() != 4:
		labels = PackedStringArray()
		for index: int in range(4):
			labels.append(str(answer + index - expected))
	return labels
