extends RefCounted

## Public OS-43A publications. Version numbers identify publications, including rollbacks.
const CACHE_PREFIX: String = "user://live-ops-"
const SCHEMA: int = 1
const MAX_DOMAIN_BYTES: int = 64000
const MODES: Array[String] = ["classic", "survival", "zen", "focus", "marathon", "practice"]
const DURATIONS: Array[int] = [1000, 2000, 3000, 4000, 5000]
const DOMAINS: Array[String] = ["minigames", "ads"]
const GAME_FIELDS: Array[String] = ["enabled", "weight", "modes", "min_difficulty", "max_difficulty",
	"round_durations_ms", "tutorial_key", "guide_key", "min_client_version"]
const AD_SWITCHES: Array[String] = ["banner_enabled", "interstitial_enabled", "rewarded_continue",
	"rewarded_double_score", "shop_bonus", "daily_bonus"]
const PLACEMENTS: Array[String] = ["menu_banner", "result_interstitial", "result_continue",
	"result_double_score", "shop_bonus", "daily_bonus"]
const AD_MINIMUMS: Dictionary = {"interstitial_min_completed_runs": 3,
	"interstitial_every_n_completed_runs": 3, "interstitial_min_interval_seconds": 120,
	"first_session_grace_runs": 2, "rewarded_cooldown_seconds": 60}
const AD_MAXIMUMS: Dictionary = {"interstitial_max_per_session": 4,
	"interstitial_max_per_day": 12, "rewarded_max_per_day": 8}
const REWARD_CAPS: Dictionary = {"shop_bonus": 5, "daily_bonus": 1}
const KNOWN_FEATURES: Array[String] = [
	"FEATURE_ONLINE_AUTH", "FEATURE_GLOBAL_LEADERBOARDS", "FEATURE_COUNTRY_LEADERBOARDS",
	"FEATURE_FRIENDS", "FEATURE_DUELS", "FEATURE_CLOUD_SYNC",
	"FEATURE_RANKED_PLAY", "FEATURE_ONLINE_DAILY_CHALLENGES", "FEATURE_SEASONS",
	"FEATURE_COSMETICS", "FEATURE_THEMES", "FEATURE_SHAPE_SKINS",
	"FEATURE_EFFECT_PACKS", "FEATURE_SOUND_PACKS", "FEATURE_SOFT_CURRENCY",
	"FEATURE_COSMETIC_SHOP", "FEATURE_COSMETIC_BUNDLES", "FEATURE_ONLINE_ECONOMY",
	"FEATURE_MONETIZATION_PRODUCTS", "FEATURE_PURCHASE_VERIFICATION", "FEATURE_REWARDED_ADS",
	"FEATURE_REWARDED_CONTINUE", "FEATURE_REWARDED_DOUBLE_SCORE", "FEATURE_ADMOB_SSV",
	"FEATURE_BOT_PLAYERS", "FEATURE_BOT_LEADERBOARDS", "FEATURE_BOT_DYNAMIC_SCORES",
	"FEATURE_BOT_AUTO_REDUCTION", "FEATURE_BOT_DUELS", "FEATURE_BOT_SEASONS",
	"FEATURE_USERNAME_AUTH", "FEATURE_GUEST_ACCOUNT_UPGRADE", "FEATURE_ACCOUNT_RECOVERY",
	"FEATURE_RECOVERY_EMAIL",
	"FEATURE_QUICK_MATCH", "FEATURE_AI_BATTLE", "FEATURE_AI_MATCHMAKING_FALLBACK",
	"FEATURE_AI_ADAPTIVE_DIFFICULTY", "FEATURE_PUSH_NOTIFICATIONS", "FEATURE_NOTIFICATION_INBOX",
	"FEATURE_NOTIFICATION_PREFERENCES", "FEATURE_NOTIFICATION_LOCAL_REMINDERS", "FEATURE_NOTIFICATION_SOCIAL",
	"FEATURE_NOTIFICATION_DUELS", "FEATURE_NOTIFICATION_CHALLENGES", "FEATURE_NOTIFICATION_REWARDS",
	"FEATURE_NOTIFICATION_SEASONS", "FEATURE_NOTIFICATION_RETENTION", "FEATURE_NOTIFICATION_CAMPAIGNS",
	"FEATURE_ANALYTICS_INGESTION", "FEATURE_NOTIFICATION_ANALYTICS", "FEATURE_NOTIFICATION_ADMIN", "FEATURE_ADMIN_API",
	"FEATURE_AI_RANKED_MATCHES",
]
const DEPLOY_ONLY: Array[String] = ["FEATURE_ONLINE_AUTH", "FEATURE_ADMIN_API", "FEATURE_AI_RANKED_MATCHES"]
const DEPENDENCIES: Dictionary = {
	"FEATURE_COSMETIC_SHOP": "FEATURE_SOFT_CURRENCY",
	"FEATURE_COSMETIC_BUNDLES": "FEATURE_COSMETIC_SHOP",
	"FEATURE_ADMOB_SSV": "FEATURE_SOFT_CURRENCY",
	"FEATURE_REWARDED_CONTINUE": "FEATURE_REWARDED_ADS",
	"FEATURE_REWARDED_DOUBLE_SCORE": "FEATURE_REWARDED_ADS",
	"FEATURE_SEASONS": "FEATURE_RANKED_PLAY",
	"FEATURE_BOT_LEADERBOARDS": "FEATURE_BOT_PLAYERS",
	"FEATURE_BOT_DYNAMIC_SCORES": "FEATURE_BOT_PLAYERS",
	"FEATURE_AI_MATCHMAKING_FALLBACK": "FEATURE_QUICK_MATCH",
	"FEATURE_NOTIFICATION_CAMPAIGNS": "FEATURE_PUSH_NOTIFICATIONS",
	"FEATURE_NOTIFICATION_RETENTION": "FEATURE_PUSH_NOTIFICATIONS",
}

var _publications: Dictionary = {}
var _sources: Dictionary = {}
var _ids: Dictionary = {}
var _client_version: String
var _semver: RegEx = RegEx.create_from_string("^[0-9]{1,3}\\.[0-9]{1,3}\\.[0-9]{1,3}$")
var _translation: RegEx = RegEx.create_from_string("^[A-Z0-9_]{3,64}$")
var _published_at: RegEx = RegEx.create_from_string("^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}(\\.\\d{3})?Z$")
var errors: Dictionary = {}
var features: Dictionary = {}
var feature_source: String = "bundled"
var last_fetch_unix: int = 0


func _init(registry: MiniGameRegistry, client_version: String) -> void:
	_client_version = client_version
	if registry != null:
		for game: MiniGameDefinition in registry.definitions:
			if game != null:
				_ids[String(game.id)] = true


func ingest(document: Dictionary, input_source: String) -> bool:
	errors.clear()
	if not _integer(document.get("schema_version", SCHEMA), SCHEMA, SCHEMA):
		errors["response"] = "OS43D_SCHEMA"
		return false
	var raw_flags: Variant = document.get("features")
	if not raw_flags is Dictionary or (input_source == "network" and not raw_flags.get("FEATURE_ONLINE_AUTH") is bool):
		errors["flags"] = "OS43D_INVALID_FLAGS"
		return false
	var next_flags: Dictionary = {}
	for key: Variant in raw_flags:
		if key in KNOWN_FEATURES:
			if not raw_flags[key] is bool:
				errors["flags"] = "OS43D_INVALID_FLAGS"
				return false
			if input_source == "network" or (raw_flags[key] == false and key not in DEPLOY_ONLY):
				next_flags[key] = raw_flags[key]
	if input_source == "network":
		# Missing optional flags in a partial response cannot relax an earlier kill switch.
		for key: String in features:
			if features[key] == false and not next_flags.has(key) and key not in DEPLOY_ONLY:
				next_flags[key] = false
		next_flags["FEATURE_AI_RANKED_MATCHES"] = false
		last_fetch_unix = int(Time.get_unix_time_from_system())
	features = _dependencies(next_flags)
	feature_source = input_source
	var live: Variant = document.get("live", {})
	if not live is Dictionary:
		errors["response"] = "OS43D_INVALID_DOMAIN"
		return true
	for domain: String in DOMAINS:
		if live.has(domain):
			_accept(domain, live[domain], input_source)
	return true


func _accept(domain: String, envelope: Variant, input_source: String) -> void:
	if not envelope is Dictionary or not envelope.get("payload") is Dictionary 			or not _integer(envelope.get("version"), 0, 2147483647):
		errors[domain] = "OS43D_INVALID_DOMAIN"
		return
	if not _integer(envelope.get("schema_version", SCHEMA), SCHEMA, SCHEMA):
		errors[domain] = "OS43D_SCHEMA"
		return
	var next_version: int = int(envelope["version"])
	var minimum: Variant = envelope.get("min_client_version")
	var stamp: Variant = envelope.get("published_at")
	if (minimum != null and (not minimum is String or _semver.search(minimum) == null)) 			or (next_version > 0 and (not stamp is String or _published_at.search(stamp) == null)) 			or (next_version == 0 and stamp != null):
		errors[domain] = "OS43D_INVALID_DOMAIN"
		return
	if minimum != null and not _compatible(minimum):
		errors[domain] = "OS43D_CLIENT_VERSION"
		return
	if next_version < version(domain):
		errors[domain] = "OS43D_STALE_VERSION"
		return
	var payload: Dictionary = envelope["payload"]
	if JSON.stringify(payload).to_utf8_buffer().size() > MAX_DOMAIN_BYTES:
		errors[domain] = "OS43D_INVALID_DOMAIN"
		return
	var error_key: String = _validate_games(payload) if domain == "minigames" else _validate_ads(payload)
	if next_version == 0 and payload != ({"games": {}} if domain == "minigames" else {}):
		error_key = "OS43D_INVALID_DOMAIN"
	if not error_key.is_empty():
		errors[domain] = error_key
		return
	var normalized: Dictionary = {"version": next_version, "payload": payload.duplicate(true),
		"min_client_version": minimum, "published_at": stamp}
	if _publications.has(domain) and next_version == version(domain) and normalized != _publications[domain]:
		errors[domain] = "OS43D_STALE_VERSION"
		return
	_publications[domain] = normalized
	_sources[domain] = "bundled" if next_version == 0 else input_source


func version(domain: String) -> int:
	return int(_publications.get(domain, {}).get("version", 0))


func source(domain: String) -> String:
	return str(_sources.get(domain, "bundled"))


func games_snapshot() -> Dictionary:
	var games: Dictionary = _publications.get("minigames", {}).get("payload", {}).get("games", {})
	var result: Dictionary = {}
	for id: String in games:
		var game: Dictionary = games[id]
		if not game.has("min_client_version") or _compatible(game["min_client_version"]):
			result[id] = game.duplicate(true)
	return result


func ad_policy() -> Dictionary:
	var policy: Dictionary = _publications.get("ads", {}).get("payload", {})
	return policy.duplicate(true)


func ad_allowed(toggle: String, placement: String) -> bool:
	var policy: Dictionary = _publications.get("ads", {}).get("payload", {})
	return policy.get(toggle, true) and (not policy.has("placements") or placement in policy["placements"])


func ad_reward_cap(reward_type: String, local_cap: int) -> int:
	var policy: Dictionary = _publications.get("ads", {}).get("payload", {})
	return mini(local_cap, int(policy.get("rewarded_daily_limits", {}).get(reward_type, local_cap)))


static func cache_path(origin: String) -> String:
	return CACHE_PREFIX + origin.sha256_text() + ".json"


func save_cache(path: String, origin: String) -> bool:
	var disabled: Dictionary = {}
	for key: String in features:
		if features[key] == false and key not in DEPLOY_ONLY:
			disabled[key] = false
	var temporary: String = path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify({"schema_version": SCHEMA, "origin": origin,
		"last_fetch_unix": last_fetch_unix, "live": _publications, "features": disabled}))
	file.flush()
	var error: Error = file.get_error()
	file.close()
	return error == OK and DirAccess.rename_absolute(temporary, path) == OK


func load_cache(path: String, origin: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return
	if file.get_length() > OnlineHttp.MAX_RESPONSE_BYTES:
		errors["response"] = "OS43D_INVALID_CACHE"
		return
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or not json.data is Dictionary:
		errors["response"] = "OS43D_INVALID_CACHE"
		return
	var data: Dictionary = json.data
	if data.get("origin") != origin:
		return
	if not data.has("schema_version"):
		errors["response"] = "OS43D_SCHEMA"
		return
	if ingest(data, "cache") and _integer(data.get("last_fetch_unix"), 0, 4102444800):
		last_fetch_unix = int(data["last_fetch_unix"])


func _validate_games(payload: Dictionary) -> String:
	if not _keys_allowed(payload, ["games"]) or not payload.get("games") is Dictionary:
		return "OS43D_INVALID_GAMES"
	var games: Dictionary = payload["games"]
	for id: Variant in games:
		if not _ids.has(id) or not games[id] is Dictionary:
			return "OS43D_INVALID_GAMES"
		var game: Dictionary = games[id]
		var minimum: Variant = game.get("min_difficulty", 1)
		var maximum: Variant = game.get("max_difficulty", 10)
		if not _keys_allowed(game, GAME_FIELDS) or not game.get("enabled", true) is bool 				or not _integer(game.get("weight", 100), 0, 100) 				or not _integer(minimum, 1, 10) or not _integer(maximum, 1, 10) or minimum > maximum:
			return "OS43D_INVALID_GAMES"
		if not _subset(game.get("modes", MODES), MODES):
			return "OS43D_INVALID_GAMES"
		var times: Variant = game.get("round_durations_ms", DURATIONS)
		if not _subset(times, DURATIONS) or times.is_empty():
			return "OS43D_INVALID_GAMES"
		for key: String in ["tutorial_key", "guide_key"]:
			if game.has(key) and (not game[key] is String or _translation.search(game[key]) == null):
				return "OS43D_INVALID_GAMES"
		if game.has("min_client_version") and (not game["min_client_version"] is String 				or _semver.search(game["min_client_version"]) == null):
			return "OS43D_CLIENT_VERSION"
	if games.is_empty():
		return ""
	for mode: String in MODES:
		var playable: int = 0
		for id: String in _ids:
			var game: Dictionary = games.get(id, {})
			if game.has("min_client_version") and not _compatible(game["min_client_version"]):
				game = {}
			if game.get("enabled", true) and game.get("weight", 100) != 0 and mode in game.get("modes", MODES):
				playable += 1
		if playable < 4:
			return "OS43D_EMPTY_CATALOG"
	return ""


func _validate_ads(payload: Dictionary) -> String:
	if not _keys_allowed(payload, AD_SWITCHES + AD_MINIMUMS.keys() + AD_MAXIMUMS.keys() + ["placements", "rewarded_daily_limits"]):
		return "OS43D_INVALID_ADS"
	for key: String in AD_SWITCHES:
		if not payload.get(key, true) is bool:
			return "OS43D_INVALID_ADS"
	for key: String in AD_MINIMUMS:
		if not _integer(payload.get(key, AD_MINIMUMS[key]), AD_MINIMUMS[key], 100000):
			return "OS43D_INVALID_ADS"
	for key: String in AD_MAXIMUMS:
		if not _integer(payload.get(key, AD_MAXIMUMS[key]), 0, AD_MAXIMUMS[key]):
			return "OS43D_INVALID_ADS"
	var limits: Variant = payload.get("rewarded_daily_limits", {})
	if not limits is Dictionary or not _keys_allowed(limits, REWARD_CAPS.keys()):
		return "OS43D_INVALID_ADS"
	for key: String in limits:
		if not _integer(limits[key], 0, REWARD_CAPS[key]):
			return "OS43D_INVALID_ADS"
	return "" if _subset(payload.get("placements", PLACEMENTS), PLACEMENTS) else "OS43D_INVALID_ADS"


func _compatible(minimum: String) -> bool:
	if _semver.search(_client_version) == null:
		return false
	var required: PackedStringArray = minimum.split(".")
	var current: PackedStringArray = _client_version.split(".")
	for index: int in range(3):
		if int(required[index]) != int(current[index]):
			return int(required[index]) < int(current[index])
	return true


static func _dependencies(flags: Dictionary) -> Dictionary:
	var result: Dictionary = flags.duplicate()
	# Unknown prerequisites grant no authority. Cached disables also propagate.
	for _pass: int in range(DEPENDENCIES.size()):
		var changed: bool = false
		for feature: String in DEPENDENCIES:
			var requirement: String = DEPENDENCIES[feature]
			if result.get(requirement) == false and result.get(feature) != false 					or result.get(feature) == true and result.get(requirement) != true:
				result[feature] = false
				changed = true
		if not changed:
			break
	return result


static func _integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and value >= low and value <= high and floorf(float(value)) == value


static func _keys_allowed(fields: Dictionary, allowed: Array) -> bool:
	for key: Variant in fields:
		if key not in allowed:
			return false
	return true


static func _subset(values: Variant, allowed: Array) -> bool:
	if not values is Array or values.size() > allowed.size():
		return false
	for value: Variant in values:
		if value not in allowed:
			return false
	return true
