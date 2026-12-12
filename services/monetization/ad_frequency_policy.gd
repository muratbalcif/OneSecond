class_name AdFrequencyPolicy
extends RefCounted

const SCHEMA_VERSION: int = 1

var _config: Resource
var _live_policy: Dictionary = {}
var _last_interstitial_run: int
var _day: String = ""
var _daily_interstitials: int
var _daily_rewarded: int
var _session_interstitials: int
var _completed_runs: int
var _last_interstitial_msec: int = -1
var _last_rewarded_msec: int = -1


func _init(config: Resource, payload: Dictionary = {}) -> void:
	_config = config
	_restore(payload)


func apply_live_policy(policy: Dictionary) -> void:
	_live_policy = policy.duplicate()


func _minimum(key: String) -> int:
	var bundled: int = int(_config.get(key))
	return maxi(bundled, int(_live_policy.get(key, bundled)))


func _maximum(key: String) -> int:
	var bundled: int = int(_config.get(key))
	return clampi(int(_live_policy.get(key, bundled)), 0, bundled)


func record_completed_run(utc_day: String, game_mode: String, eligible: bool) -> void:
	_roll_day(utc_day)
	if not eligible or not game_mode in AdPlacementPolicy.INTERSTITIAL_MODES:
		return
	_completed_runs += 1


func completed_runs() -> int:
	return _completed_runs


func can_show_interstitial(context: AdRequestContext, utc_day: String, monotonic_msec: int) -> bool:
	if not _roll_day(utc_day) or context == null:
		return false
	if not context.foreground or context.round_active or context.purchase_active or context.owns_remove_ads \
			or not context.consent_permits_ads or not context.ad_ready or context.fullscreen_active \
			or not context.result_presented or not context.natural_game_over or context.abandoned \
			or context.technical_error or context.game_mode in ["zen", "ranked", "ranked_duel", "duel", "practice"]:
		return false
	var grace: int = _minimum("first_session_grace_runs")
	var minimum_runs: int = maxi(_minimum("interstitial_min_completed_runs"), grace + 1 if grace > 0 else 0)
	if _completed_runs < minimum_runs:
		return false
	# A missed slot stays due, so the next eligible game over can still show it.
	if _completed_runs - _last_interstitial_run < _minimum("interstitial_every_n_completed_runs"):
		return false
	if _session_interstitials >= _maximum("interstitial_max_per_session"):
		return false
	if _daily_interstitials >= _maximum("interstitial_max_per_day"):
		return false
	if _within_cooldown(_last_interstitial_msec, monotonic_msec, _minimum("interstitial_min_interval_seconds")):
		return false
	# OS-27: never follow a rewarded ad with an interstitial sooner than 120s
	# (or the configured interstitial interval when longer).
	var after_rewarded: int = maxi(120, _minimum("interstitial_min_interval_seconds"))
	if _within_cooldown(_last_rewarded_msec, monotonic_msec, after_rewarded):
		return false
	return true


func record_interstitial_shown(utc_day: String, monotonic_msec: int) -> void:
	if not _roll_day(utc_day):
		return
	_daily_interstitials += 1
	_session_interstitials += 1
	_last_interstitial_run = _completed_runs
	_last_interstitial_msec = monotonic_msec


func can_show_rewarded(utc_day: String, monotonic_msec: int) -> bool:
	if not _roll_day(utc_day):
		return false
	if _daily_rewarded >= _maximum("rewarded_max_per_day"):
		return false
	return not _within_cooldown(_last_rewarded_msec, monotonic_msec, _minimum("rewarded_cooldown_seconds"))


func record_rewarded_shown(utc_day: String, monotonic_msec: int) -> void:
	if not _roll_day(utc_day):
		return
	_daily_rewarded += 1
	_last_rewarded_msec = monotonic_msec


func export_data() -> Dictionary:
	return {"schema_version": SCHEMA_VERSION, "utc_day": _day, "daily_interstitials": _daily_interstitials,
		"daily_rewarded": _daily_rewarded, "runs_since_interstitial": _completed_runs - _last_interstitial_run}


func daily_rewarded_remaining(utc_day: String) -> int:
	if not _roll_day(utc_day):
		return 0
	return maxi(0, _maximum("rewarded_max_per_day") - _daily_rewarded)


func _roll_day(utc_day: String) -> bool:
	if not _valid_day(utc_day):
		return false
	if _day.is_empty():
		_day = utc_day
	elif utc_day < _day:
		return false
	elif utc_day > _day:
		_day = utc_day
		_daily_interstitials = 0
		_daily_rewarded = 0
		# Session limits and the interstitial cooldown don't reset on a clock-only day change.
	return true


func _restore(payload: Dictionary) -> void:
	if payload.get("schema_version") != SCHEMA_VERSION or not _valid_day(str(payload.get("utc_day", ""))):
		return
	_day = str(payload["utc_day"])
	_daily_interstitials = clampi(int(payload.get("daily_interstitials", 0)), 0, 100)
	_daily_rewarded = clampi(int(payload.get("daily_rewarded", 0)), 0, 100)
	# Absent in saves from before the counter was kept.
	_completed_runs = clampi(int(payload.get("runs_since_interstitial", 0)), 0, 1000)


func _within_cooldown(last_msec: int, now_msec: int, seconds: int) -> bool:
	return last_msec >= 0 and now_msec - last_msec < seconds * 1000


func _valid_day(value: String) -> bool:
	if not value.is_valid_filename() or value.length() != 10 or value[4] != "-" or value[7] != "-":
		return false
	return value.substr(0, 4).is_valid_int() and value.substr(5, 2).is_valid_int() and value.substr(8, 2).is_valid_int()
