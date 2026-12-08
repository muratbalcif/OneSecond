class_name RankedTicket
extends RefCounted

const SUPPORTED_MODES: Array[String] = ["classic", "survival", "extreme", "daily", "duel", "ranked"]
const MAX_ROUNDS: int = 2048

var id: String
var seed: String
var proof: String
var mode: String
var duration: int
var ruleset_version: int = 1
var generator_version: int = 1
var expires_at: int
var deadline_usec: int
var challenges: Array[Dictionary] = []
var abandon_penalty_rp: int = RankedCatalog.ABANDON_PENALTY_RP
var network_grace_ms: int = 600_000
var begun: bool = false
var practice: bool = false
var challenge_id: String = ""
## OS-37 AI Battle: bot difficulty and, for online bot sessions, the server session id ("" offline).
var difficulty: String = ""
var session_id: String = ""
## Match setup the server locked for this match; empty for legacy matches and Ranked.
var rules: Dictionary = {}


static func parse(data: Dictionary) -> RankedTicket:
	var config: Variant = data.get("config")
	if not config is Dictionary:
		return null
	var ruleset: int = int(data.get("ruleset_version", 0))
	var generator: int = int(data.get("generator_version", 0))
	var mode_id: String = str(config.get("mode_id", ""))
	var catalog_mode: bool = mode_id == "ranked" or mode_id == "duel" \
		or (mode_id == "daily" and ruleset == RankedCatalog.VERSION)
	if catalog_mode:
		if ruleset != RankedCatalog.VERSION or generator != RankedCatalog.VERSION:
			return null
	elif ruleset != 1 or generator != 1:
		return null
	var result := RankedTicket.new()
	result.id = str(data.get("run_id", ""))
	result.seed = str(data.get("seed", ""))
	result.proof = str(data.get("ticket", ""))
	result.mode = mode_id
	result.duration = int(config.get("duration_ms", 0))
	result.ruleset_version = ruleset
	result.generator_version = generator
	result.practice = bool(data.get("practice", false)) or str(config.get("category_id", "")) == "practice"
	result.challenge_id = str(config.get("challenge_id", ""))
	if result.id.length() != 36 or not result.id.replace("-", "").is_valid_hex_number() \
			or result.seed.length() != 32 or not result.seed.is_valid_hex_number() \
			or result.proof.length() != 64 or not result.proof.is_valid_hex_number() \
			or result.mode not in SUPPORTED_MODES or result.duration not in RoundDuration.VALUES \
			or (result.mode == "extreme" and result.duration != 1000) \
			or (catalog_mode and result.duration != RankedCatalog.SESSION_DURATION_MS) \
			or config.get("capability_partition") != "one_handed" or config.get("assistance_partition") != "standard":
		return null
	if catalog_mode:
		var rounds: Variant = data.get("rounds")
		if rounds is Array and rounds.size() == RankedCatalog.ROUND_COUNT:
			for item: Variant in rounds:
				if item is Dictionary:
					result.challenges.append((item as Dictionary).duplicate(true))
		if result.challenges.size() != RankedCatalog.ROUND_COUNT:
			for round_id: int in range(1, RankedCatalog.ROUND_COUNT + 1):
				result.challenges.append(RankedCatalog.challenge(result.seed, round_id))
		result.rules = MatchRules.parse(data.get("match_rules"))
		result.abandon_penalty_rp = int(data.get("abandon_penalty_rp", RankedCatalog.ABANDON_PENALTY_RP))
		result.network_grace_ms = int(data.get("network_grace_ms", 600_000))
	var issued: int = Time.get_unix_time_from_datetime_string(str(data.get("issued_at", "")).get_slice(".", 0))
	result.expires_at = Time.get_unix_time_from_datetime_string(str(data.get("expires_at", "")).get_slice(".", 0))
	var ttl: int = result.expires_at - issued
	if ttl < 1 or ttl > 3600:
		return null
	result.deadline_usec = Time.get_ticks_usec() + ttl * 1000000
	return result


## OS-37: a local AI Battle runs the same 10-round catalog sequence and timing as ranked and duels.
## Nothing here is signed or submitted; the seed comes from the server session or from the device.
static func local_ai(battle_seed: String, bot_difficulty: String, server_session: String = "",
		match_rules: Dictionary = {}) -> RankedTicket:
	if battle_seed.length() != 32 or not battle_seed.is_valid_hex_number() or bot_difficulty not in AiBots.DIFFICULTIES:
		return null
	var result := RankedTicket.new()
	result.id = server_session if not server_session.is_empty() else "ai-" + battle_seed.substr(0, 12)
	result.seed = battle_seed
	result.mode = "ai_battle"
	result.duration = RankedCatalog.SESSION_DURATION_MS
	result.ruleset_version = RankedCatalog.VERSION
	result.generator_version = RankedCatalog.VERSION
	result.difficulty = bot_difficulty
	result.session_id = server_session
	result.rules = match_rules
	if not match_rules.is_empty():
		result.challenges = MatchRules.challenges(battle_seed, match_rules)
	else:
		for round_id: int in range(1, RankedCatalog.ROUND_COUNT + 1):
			result.challenges.append(RankedCatalog.challenge(battle_seed, round_id))
	result.deadline_usec = Time.get_ticks_usec() + 3600 * 1000000
	return result


func is_ai_battle() -> bool:
	return mode == "ai_battle"


func uses_catalog() -> bool:
	return mode == "ranked" or mode == "duel" or mode == "ai_battle" \
		or (mode == "daily" and ruleset_version == RankedCatalog.VERSION)


func challenge_for(round_id: int) -> Dictionary:
	if uses_catalog() and round_id >= 1 and round_id <= challenges.size():
		return challenges[round_id - 1]
	return RankedCatalog.challenge(seed, round_id) if uses_catalog() else {}


func manifest(round_id: int) -> Dictionary:
	if uses_catalog():
		var challenge: Dictionary = challenge_for(round_id)
		return {
			"x": int(challenge.get("x", 500)),
			"y": int(challenge.get("y", 500)),
			"digest": str(challenge.get("challenge_digest", "")),
			"challenge": challenge,
		}
	var prefix: String = "%s:%d" % [seed, round_id]
	var key: String = prefix.sha256_text()
	var x: int = 200 + key.substr(0, 4).hex_to_int() % 601
	var y: int = 200 + key.substr(4, 4).hex_to_int() % 601
	return {"x": x, "y": y, "digest": ("%s:%d:%d:120" % [prefix, x, y]).sha256_text()}


func round_duration(round_id: int) -> int:
	if not uses_catalog():
		return duration
	var challenge: Dictionary = challenge_for(round_id)
	return int(challenge.get("duration_ms", duration))


func uses_fixed_round_count() -> bool:
	return mode in ["daily", "duel", "ranked", "ai_battle"]
