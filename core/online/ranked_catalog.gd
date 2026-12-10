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

## Competitive compatibility: which Classic scene renders each catalog game, the shortest round it is
## solvable in, and a kill switch. A disabled or too-short game is never shown; its round is voided.
## Minimums: 1 s simple reflex, 2 s shape/colour/direction, 3 s arithmetic and sequences.
const COMPATIBILITY: Dictionary[String, Dictionary] = {
	"tap_target": {"enabled": true, "minimum_duration_ms": 1000},
	"dont_tap": {"enabled": true, "minimum_duration_ms": 1000},
	"swipe_direction": {"enabled": true, "minimum_duration_ms": 2000},
	"color_choice": {"enabled": true, "minimum_duration_ms": 2000},
	"odd_shape": {"enabled": true, "minimum_duration_ms": 2000},
	"largest_shape": {"enabled": true, "minimum_duration_ms": 2000},
	"smallest_shape": {"enabled": true, "minimum_duration_ms": 2000},
	"color_conflict": {"enabled": true, "minimum_duration_ms": 2000},
	"missing_number": {"enabled": true, "minimum_duration_ms": 3000},
	"quick_math": {"enabled": true, "minimum_duration_ms": 3000},
}
const DIRECTION_LABELS: Array[String] = ["UP", "DOWN", "LEFT", "RIGHT"]


static func supports(id: String, duration_ms: int) -> bool:
	var entry: Dictionary = COMPATIBILITY.get(id, {})
	return bool(entry.get("enabled", false)) and duration_ms >= int(entry.get("minimum_duration_ms", 1 << 30))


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


## `games` narrows the seeded order and `duration_ms` fixes the round time (match setup); both match the server.
static func challenge(seed: String, round_id: int, games: Array[String] = [], duration_ms: int = 0) -> Dictionary:
	var order: Array[String] = []
	for id: String in round_order(seed):
		if games.is_empty() or id in games:
			order.append(id)
	var microgame_id: String = order[(round_id - 1) % order.size()]
	var game: Dictionary = contract(microgame_id)
	if duration_ms > 0:
		game = game.duplicate()
		game["duration_ms"] = duration_ms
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


## Display payload for a catalog round (server-issued or local). Adds only fields the server never hashes, so
## digests and verification are unchanged: the visible question is rebuilt from the same seed derivation.
static func present(seed: String, round_challenge: Dictionary) -> Dictionary:
	var shown: Dictionary = round_challenge.duplicate(true)
	var microgame_id: String = str(shown.get("microgame_id", ""))
	var digest: String = ("%s:%d:%s" % [seed, int(shown.get("round_id", 0)), microgame_id]).sha256_text()
	var tail: String = str(shown.get("challenge_digest", ""))
	var expected: int = int(shown.get("expected", -1))
	match microgame_id:
		"missing_number":
			var step: int = 1 + _hex(digest, 0, 2) % 3
			var first: int = 1 + _hex(digest, 2, 2) % 6
			var sequence: Array[int] = []
			for index: int in range(4):
				sequence.append(first + index * step)
			shown["sequence"] = sequence
			shown["missing_index"] = 1 + _hex(digest, 4, 2) % 2
			shown["answer"] = sequence[int(shown["missing_index"])]
		"quick_math":
			var parts: PackedStringArray = str(shown.get("expression", "")).split(" ")
			if parts.size() == 3 and parts[0].is_valid_int() and parts[2].is_valid_int():
				var a: int = int(parts[0])
				var b: int = int(parts[2])
				shown["operands"] = [a, b]
				shown["symbol"] = parts[1]
				match parts[1]:
					"+":
						shown["answer"] = a + b
					"−":
						shown["answer"] = a - b
					"×":
						shown["answer"] = a * b
		"color_conflict":
			if expected >= 0 and tail.length() >= 2:
				shown["word_index"] = (expected + 1 + _hex(tail, 0, 2) % 3) % 4
		"color_choice", "odd_shape", "largest_shape", "smallest_shape":
			if tail.length() >= 4:
				shown["tint"] = _hex(tail, 2, 2) % 4
	return shown


## Empty when the presented round is fair: content present, exactly one correct answer among unique options,
## a duration the game supports, and the payload the server will grade against. Otherwise the failure name.
static func validate(shown: Dictionary) -> String:
	var microgame_id: String = str(shown.get("microgame_id", ""))
	var game: Dictionary = contract(microgame_id)
	if game.is_empty():
		return "unknown_game"
	var duration: int = int(shown.get("duration_ms", 0))
	# Match setup rounds may run 1-5 s; anything else must be the catalog time.
	if (duration != int(game["duration_ms"]) and duration not in MatchRules.DURATIONS_MS) or not supports(microgame_id, duration):
		return "unsupported_duration"
	if str(shown.get("prompt_key", "")).is_empty() or str(shown.get("challenge_digest", "")).length() != 64:
		return "missing_content"
	if str(shown.get("input_kind", "")) != str(game["input_kind"]):
		return "input_mismatch"
	var expected: int = int(shown.get("expected", -2))
	match microgame_id:
		"tap_target":
			var radius: int = int(shown.get("radius", 0))
			for axis: String in ["x", "y"]:
				var value: int = int(shown.get(axis, -1))
				if radius <= 0 or value - radius < 0 or value + radius > 1000:
					return "invalid_visual"
			return ""
		"dont_tap":
			return "" if expected == -1 else "invalid_answer"
		"swipe_direction":
			var labels: Array = Array(shown.get("labels", []))
			if expected < 0 or expected > 3 or labels.size() != 1 or str(labels[0]) != DIRECTION_LABELS[expected]:
				return "invalid_answer"
			return ""
	var options: Array = Array(shown.get("labels", []))
	if options.size() != 4:
		return "invalid_answers"
	if expected < 0 or expected > 3:
		return "missing_correct_answer"
	var seen: Dictionary = {}
	for option: Variant in options:
		if str(option).is_empty() or seen.has(str(option)):
			return "duplicate_answers"
		seen[str(option)] = true
	match microgame_id:
		"missing_number", "quick_math":
			if not shown.has("answer"):
				return "missing_content"
			var answer: String = str(shown["answer"])
			if options.count(answer) != 1:
				return "multiple_correct_answers" if options.count(answer) > 1 else "missing_correct_answer"
			if str(options[expected]) != answer:
				return "missing_correct_answer"
			if microgame_id == "missing_number":
				var sequence: Array = shown.get("sequence", [])
				var missing: int = int(shown.get("missing_index", -1))
				if sequence.size() != 4 or missing < 1 or missing > 2:
					return "missing_content"
				var step: int = int(sequence[1]) - int(sequence[0])
				for index: int in range(1, 4):
					if int(sequence[index]) - int(sequence[index - 1]) != step:
						return "ambiguous_sequence"
				if step == 0:
					return "ambiguous_sequence"
		"color_conflict":
			var word: int = int(shown.get("word_index", -1))
			if word < 0 or word > 3 or word == expected:
				return "invalid_visual"
		_:
			if int(shown.get("tint", -1)) < 0:
				return "invalid_visual"
	return ""
