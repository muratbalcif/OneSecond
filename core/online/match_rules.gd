class_name MatchRules
extends RefCounted

## Match setup for Quick Match, AI Battle and friend Duels (never Ranked). Mirrors backend
## competitive-runs/catalog.ts: same difficulty pools, durations and seeded round order.

const DIFFICULTIES: Array[String] = ["easy", "normal", "hard", "expert"]
const DURATIONS_MS: Array[int] = [1000, 2000, 3000, 4000, 5000]
const ROUNDS: int = 10
const DEFAULT_DIFFICULTY: String = "normal"
const DEFAULT_DURATION_MS: int = 3000

## Every pool keeps tap_target and dont_tap, so a 1 s round always has a playable game.
const POOLS: Dictionary[String, Array] = {
	"easy": ["tap_target", "dont_tap", "swipe_direction", "color_choice", "largest_shape", "smallest_shape"],
	"normal": ["tap_target", "color_choice", "odd_shape", "largest_shape", "smallest_shape", "missing_number",
		"swipe_direction", "quick_math", "color_conflict", "dont_tap"],
	"hard": ["tap_target", "dont_tap", "swipe_direction", "odd_shape", "color_conflict", "missing_number", "quick_math"],
	"expert": ["tap_target", "dont_tap", "odd_shape", "color_conflict", "missing_number", "quick_math"],
}


static func make(difficulty: String = DEFAULT_DIFFICULTY, duration_ms: int = DEFAULT_DURATION_MS) -> Dictionary:
	return {"difficulty": difficulty, "round_duration_ms": duration_ms, "rounds": ROUNDS}


## Server payload -> rules, or {} for legacy matches without match setup.
static func parse(value: Variant) -> Dictionary:
	if not value is Dictionary:
		return {}
	var difficulty: String = str(value.get("difficulty", ""))
	var duration: int = int(value.get("round_duration_ms", 0))
	if difficulty not in DIFFICULTIES or duration not in DURATIONS_MS:
		return {}
	return make(difficulty, duration)


static func games(rules: Dictionary) -> Array[String]:
	var duration: int = int(rules["round_duration_ms"])
	var out: Array[String] = []
	for id: Variant in POOLS[str(rules["difficulty"])]:
		var entry: Dictionary = RankedCatalog.COMPATIBILITY.get(str(id), {})
		if int(entry.get("minimum_duration_ms", 1 << 30)) <= duration:
			out.append(str(id))
	return out


static func challenges(seed: String, rules: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for round_id: int in range(1, ROUNDS + 1):
		out.append(RankedCatalog.challenge(seed, round_id, games(rules), int(rules["round_duration_ms"])))
	return out


## "Hard · 2 s · 10 rounds" in the current language.
static func summary(rules: Dictionary) -> String:
	return TranslationServer.translate("MATCH_SETUP_SUMMARY") % [
		TranslationServer.translate("MATCH_DIFFICULTY_" + str(rules["difficulty"]).to_upper()),
		int(rules["round_duration_ms"]) / 1000, int(rules.get("rounds", ROUNDS))]
