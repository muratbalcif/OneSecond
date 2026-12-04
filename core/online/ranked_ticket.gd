class_name RankedTicket
extends RefCounted

const SUPPORTED_MODES: Array[String] = ["classic", "survival", "extreme", "daily", "duel", "ranked"]
const MAX_ROUNDS: int = 2048

var id: String
var seed: String
var proof: String
var mode: String
var duration: int
var expires_at: int
var deadline_usec: int


static func parse(data: Dictionary) -> RankedTicket:
	var config: Variant = data.get("config")
	if not config is Dictionary or data.get("ruleset_version") != 1 or data.get("generator_version") != 1:
		return null
	var result := RankedTicket.new()
	result.id = str(data.get("run_id", ""))
	result.seed = str(data.get("seed", ""))
	result.proof = str(data.get("ticket", ""))
	result.mode = str(config.get("mode_id", ""))
	result.duration = int(config.get("duration_ms", 0))
	if result.id.length() != 36 or not result.id.replace("-", "").is_valid_hex_number() \
			or result.seed.length() != 32 or not result.seed.is_valid_hex_number() \
			or result.proof.length() != 64 or not result.proof.is_valid_hex_number() \
			or result.mode not in SUPPORTED_MODES or result.duration not in RoundDuration.VALUES \
			or (result.mode == "extreme" and result.duration != 1000) \
			or config.get("capability_partition") != "one_handed" or config.get("assistance_partition") != "standard":
		return null
	var issued: int = Time.get_unix_time_from_datetime_string(str(data.get("issued_at", "")).get_slice(".", 0))
	result.expires_at = Time.get_unix_time_from_datetime_string(str(data.get("expires_at", "")).get_slice(".", 0))
	var ttl: int = result.expires_at - issued
	if ttl < 1 or ttl > 3600:
		return null
	result.deadline_usec = Time.get_ticks_usec() + ttl * 1000000
	return result


func manifest(round_id: int) -> Dictionary:
	var prefix: String = "%s:%d" % [seed, round_id]
	var key: String = prefix.sha256_text()
	var x: int = 200 + key.substr(0, 4).hex_to_int() % 601
	var y: int = 200 + key.substr(4, 4).hex_to_int() % 601
	return {"x": x, "y": y, "digest": ("%s:%d:%d:120" % [prefix, x, y]).sha256_text()}


func uses_fixed_round_count() -> bool:
	return mode in ["daily", "duel", "ranked"]
