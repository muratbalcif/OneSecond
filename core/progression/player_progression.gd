class_name PlayerProgression
extends RefCounted

const SCHEMA_VERSION: int = 1
const MAX_TIMESTAMP: int = 253402300799
const RUN_HISTORY_LIMIT: int = 512
const CLAIMED_PERIOD_LIMIT: int = 256
const TRANSIENT_REWARD_LIMIT: int = 128
const DAILY_RECORD_DAYS: int = 180
const MINIMUM_ACTIVE_RUN_MS: int = 250
const PROFILE_COUNTERS: Array[String] = [
	"total_xp", "total_completed_runs", "total_successful_rounds", "total_failed_rounds",
	"total_active_playtime_ms", "longest_correct_streak", "current_daily_streak",
	"longest_daily_streak", "completed_daily_challenges", "completed_weekly_challenges",
]
const DICTIONARY_FIELDS: Array[String] = [
	"profile", "unlocked_achievements", "reward_ledger", "cosmetic_entitlements",
	"daily_challenges", "clock_state", "streak", "statistics", "active_missions",
	"weekly_challenge", "run_history",
]

var data: Dictionary


func _init(payload: Dictionary = {}) -> void:
	data = payload.duplicate(true)
	data["schema_version"] = SCHEMA_VERSION
	for key: String in DICTIONARY_FIELDS:
		if not data.get(key) is Dictionary:
			data[key] = {}
	var profile: Dictionary = data["profile"]
	var profile_id: Variant = profile.get("profile_id")
	if not _valid_uuid(profile_id):
		profile["profile_id"] = _uuid()
	profile["display_name"] = _clean_name(String(profile.get("display_name", ""))) \
		if profile.get("display_name") is String else ""
	profile["created_at"] = _number(profile.get("created_at"), MAX_TIMESTAMP)
	for counter: String in PROFILE_COUNTERS:
		profile[counter] = _number(profile.get(counter))
	_clean_map(data["cosmetic_entitlements"], MAX_TIMESTAMP)
	_clean_map(data["unlocked_achievements"], MAX_TIMESTAMP)
	_clean_map(data["daily_challenges"], 10)
	if not _supports_avatar(profile.get("avatar_id")):
		profile["avatar_id"] = "avatar_default"
	var clock_state: Dictionary = data["clock_state"]
	clock_state["day_index"] = maxi(-1, _number(clock_state.get("day_index"), 2932896, -1))
	clock_state["retired_run_time"] = _number(clock_state.get("retired_run_time"), MAX_TIMESTAMP, -1)
	clock_state["latest_daily_reward"] = _number(clock_state.get("latest_daily_reward"), 2932896, -1)
	clock_state["zen_rounds_rewarded"] = _number(clock_state.get("zen_rounds_rewarded"),
		ProgressionCatalog.RULES.zen_rounds_per_day)
	var streak: Dictionary = data["streak"]
	streak["last_qualified_day"] = _number(streak.get("last_qualified_day"), 2932896, -1)
	streak["total_qualified_days"] = _number(streak.get("total_qualified_days"), 2932897)
	_validate_ledger()
	_validate_rotations()
	_validate_run_history()
	_sync_profile()


func level() -> int:
	return ProgressionCatalog.level_for(int(data["profile"]["total_xp"]))


func level_progress() -> Dictionary:
	var current: int = level()
	var xp: int = data["profile"]["total_xp"]
	var required: int = 0
	var earned: int = 0
	if current < ProgressionCatalog.RULES.maximum_level:
		required = ProgressionCatalog.threshold(current + 1) - ProgressionCatalog.threshold(current)
		earned = xp - ProgressionCatalog.threshold(current)
	return {"level": current, "total_xp": xp, "earned": earned,
		"required": required, "remaining": required - earned}


func achievements() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for definition: Dictionary in ProgressionCatalog.RULES.achievements:
		var item: Dictionary = definition.duplicate()
		item["unlocked_at"] = int(data["unlocked_achievements"].get(item["id"], 0))
		item["progress"] = mini(item["target"], _achievement_value(item))
		result.append(item)
	return result


func daily_missions() -> Array[Dictionary]:
	return _objective_view(data["active_missions"].get("daily", {}))


func weekly_missions() -> Array[Dictionary]:
	return _objective_view(data["active_missions"].get("weekly", {}))


func weekly_objectives() -> Array[Dictionary]:
	return _objective_view(data["weekly_challenge"])


func set_identity(display_name: String, avatar_id: String) -> bool:
	if not _supports_avatar(avatar_id):
		return false
	var profile: Dictionary = data["profile"]
	var cleaned: String = _clean_name(display_name)
	if profile["display_name"] == cleaned and profile["avatar_id"] == avatar_id:
		return false
	profile["display_name"] = cleaned
	profile["avatar_id"] = avatar_id
	return true


func refresh(now: int) -> bool:
	if now < 0 or now > MAX_TIMESTAMP:
		return false
	var day_index: int = ProgressionClock.day_index(now)
	var clock_state: Dictionary = data["clock_state"]
	var latest: int = clock_state["day_index"]
	var active: Dictionary = data["active_missions"]
	var needs_rotation: bool = not active.has("daily") or not active.has("weekly") \
		or data["weekly_challenge"].is_empty()
	if day_index <= latest and not needs_rotation:
		return false
	if day_index > latest:
		clock_state["day_index"] = day_index
		clock_state["zen_rounds_rewarded"] = 0
	else:
		day_index = latest
		now = latest * ProgressionClock.SECONDS_PER_DAY
	var profile: Dictionary = data["profile"]
	if profile["created_at"] == 0:
		profile["created_at"] = now
	if day_index - int(data["streak"]["last_qualified_day"]) > 1:
		profile["current_daily_streak"] = 0
	var day_id: String = ProgressionClock.day(now) + ":v1"
	var week_id: String = ProgressionClock.week(now) + ":v1"
	_select_period("daily", day_id, 3)
	_select_period("weekly", week_id, 5)
	if data["weekly_challenge"].get("id") != "weekly:" + week_id:
		data["weekly_challenge"] = _rotation("weekly", week_id, ProgressionCatalog.RULES.weekly_objectives, 3, true)
	_compact_periods(day_index)
	return true


func apply(event: ProgressionEvent) -> bool:
	if not _claimed_event(event):
		return false
	refresh(event.timestamp)
	var event_day: int = ProgressionClock.day_index(event.timestamp)
	var on_current_day: bool = event_day == int(data["clock_state"]["day_index"])
	match event.kind:
		ProgressionEvent.Kind.ROUND_SUCCEEDED, ProgressionEvent.Kind.ROUND_FAILED:
			_apply_round(event, on_current_day)
		ProgressionEvent.Kind.RUN_COMPLETED:
			_apply_run(event, on_current_day)
		ProgressionEvent.Kind.DAILY_CHALLENGE_COMPLETED:
			_apply_daily(event, on_current_day)
	_compact_transient_rewards()
	_evaluate_unlocks(event.timestamp)
	return true


func claim(id: String, now: int) -> bool:
	if now < 0 or now > MAX_TIMESTAMP:
		return false
	var ledger: Dictionary = data["reward_ledger"]
	if not ledger.has(id):
		return false
	var entry: Dictionary = ledger[id]
	if int(entry["claimed_at"]) > 0:
		return false
	_redeem(entry, now)
	_evaluate_unlocks(now)
	return true


func _claimed_event(event: ProgressionEvent) -> bool:
	if not _valid_identifier(event.run_id) or not _valid_identifier(event.event_id) \
			or event.timestamp < 0 or event.timestamp > MAX_TIMESTAMP:
		return false
	var mode: GameModeDefinition = GameModeRegistry.by_id(event.mode_id)
	if mode == null or event.duration_ms not in RoundDuration.VALUES \
			or (not mode.untimed and event.duration_ms not in mode.supported_durations):
		return false
	var is_round: bool = event.kind in [
		ProgressionEvent.Kind.ROUND_SUCCEEDED, ProgressionEvent.Kind.ROUND_FAILED,
	]
	if is_round and event.round_id <= 0:
		return false
	if event.kind == ProgressionEvent.Kind.DAILY_CHALLENGE_COMPLETED and not _valid_daily_event(event):
		return false
	var runs: Dictionary = data["run_history"]
	var entry: Dictionary = runs.get(event.run_id, {})
	if entry.is_empty() and event.timestamp <= int(data["clock_state"]["retired_run_time"]):
		return false
	if bool(entry.get("closed", false)) or (is_round and event.round_id <= int(entry.get("round", 0))):
		return false
	entry["timestamp"] = maxi(event.timestamp, int(entry.get("timestamp", 0)))
	if is_round:
		entry["round"] = event.round_id
	else:
		entry["closed"] = true
	runs[event.run_id] = entry
	if runs.size() > RUN_HISTORY_LIMIT:
		_compact_runs(event.run_id)
	return true


func _apply_round(event: ProgressionEvent, on_current_day: bool) -> void:
	var success: bool = event.kind == ProgressionEvent.Kind.ROUND_SUCCEEDED
	var profile: Dictionary = data["profile"]
	_increment(profile, "total_successful_rounds" if success else "total_failed_rounds", 1)
	var elapsed: int = clampi(event.active_playtime_ms, 0, 86400000)
	_increment(profile, "total_active_playtime_ms", elapsed)
	var competitive: bool = not event.personalized and event.mode_id != &"zen" and event.challenge_id.is_empty()
	if competitive:
		_maximum(profile, "longest_correct_streak", event.streak)
		if success:
			_earn("round:%s:%d:success" % [event.run_id, event.round_id], "round",
				event.run_id, "xp", ProgressionCatalog.RULES.competitive_round_xp, "", event.timestamp, true)
			if ProgressionCatalog.RULES.streak_xp.has(event.streak):
				var run: Dictionary = data["run_history"][event.run_id]
				var milestones: Dictionary = run.get("milestones", {})
				var milestone: String = str(event.streak)
				if not milestones.has(milestone):
					milestones[milestone] = true
					run["milestones"] = milestones
					_earn("run:%s:streak:%d" % [event.run_id, event.streak], "run",
						event.run_id, "xp", ProgressionCatalog.RULES.streak_xp[event.streak], "", event.timestamp, true)
			if event.mode_id == &"classic":
				_maximum(data["statistics"], "classic", event.score)
				_maximum(data["statistics"], "classic:%d" % event.duration_ms, event.score)
	elif success and event.mode_id == &"zen" and on_current_day:
		var clock_state: Dictionary = data["clock_state"]
		var rewarded: int = _number(clock_state.get("zen_rounds_rewarded"))
		if rewarded < ProgressionCatalog.RULES.zen_rounds_per_day:
			clock_state["zen_rounds_rewarded"] = rewarded + 1
			_earn("round:%s:%d:zen" % [event.run_id, event.round_id], "round",
				event.run_id, "xp", ProgressionCatalog.RULES.zen_round_xp, "", event.timestamp, true)
	if on_current_day:
		_progress_objectives("play_minutes", elapsed, event.timestamp)
		if success:
			_progress_objectives("success", 1, event.timestamp)
			if not event.category_id.is_empty():
				_progress_objectives("categories", 0, event.timestamp, String(event.category_id))
			if competitive:
				_progress_objectives("streak", event.streak, event.timestamp)


func _apply_run(event: ProgressionEvent, on_current_day: bool) -> void:
	if event.rounds <= 0 or event.active_playtime_ms < MINIMUM_ACTIVE_RUN_MS \
			or not event.challenge_id.is_empty() or GameModeRegistry.by_id(event.mode_id) == null:
		return
	if event.personalized and event.mode_id != &"zen":
		return
	var profile: Dictionary = data["profile"]
	_increment(profile, "total_completed_runs", 1)
	_increment(data["statistics"], "mode:" + String(event.mode_id), 1)
	if not event.personalized and event.mode_id != &"zen":
		_earn("run:%s:completion" % event.run_id, "run", event.run_id, "xp",
			ProgressionCatalog.RULES.competitive_run_xp, "", event.timestamp, true)
	if not on_current_day:
		return
	_qualify(ProgressionClock.day_index(event.timestamp), event.timestamp)
	_progress_objectives("runs", 1, event.timestamp)
	_progress_objectives("modes", 0, event.timestamp, String(event.mode_id))
	if event.mode_id in [&"survival", &"marathon", &"category_master"]:
		_progress_objectives(String(event.mode_id), 1, event.timestamp)
	if event.duration_ms == ProgressionCatalog.RULES.mission_duration_ms \
			and not event.personalized and event.mode_id != &"zen":
		_progress_objectives("duration", 1, event.timestamp)
	if event.personal_best and not event.personalized:
		_progress_objectives("personal_best", 1, event.timestamp)


func _apply_daily(event: ProgressionEvent, on_current_day: bool) -> void:
	var records: Dictionary = data["daily_challenges"]
	var previous: int = records.get(event.challenge_id, -1)
	records[event.challenge_id] = maxi(previous, event.score)
	_maximum(data["statistics"], "daily_perfect", event.score)
	var date: String = event.challenge_id.get_slice(":", 1)
	var pinned_day: int = ProgressionClock.day_index(Time.get_unix_time_from_datetime_string(date))
	var clock_state: Dictionary = data["clock_state"]
	var id: String = "daily:%s:completion" % date
	var last_day: int = clock_state["latest_daily_reward"]
	# Allow a run pinned just before midnight to finish afterwards. Older dates
	# stay retired after a large clock jump, even when compacted ledger rows expire.
	if not on_current_day or data["reward_ledger"].has(id) or pinned_day <= last_day \
			or pinned_day < int(clock_state["day_index"]) - 1 or pinned_day > int(clock_state["day_index"]):
		return
	clock_state["latest_daily_reward"] = pinned_day
	_increment(data["profile"], "completed_daily_challenges", 1)
	_earn(id, "daily", date, "xp", ProgressionCatalog.RULES.daily_completion_xp, "", event.timestamp, true)
	_qualify(pinned_day, event.timestamp)
	if on_current_day and pinned_day == int(clock_state["day_index"]):
		_progress_objectives("daily", 1, event.timestamp)


func _valid_daily_event(event: ProgressionEvent) -> bool:
	var parts: PackedStringArray = event.challenge_id.split(":")
	return event.rounds == DailyChallenge.ROUND_COUNT and event.score >= 0 \
		and event.score <= DailyChallenge.ROUND_COUNT and parts.size() == 6 \
		and parts[0] == "daily" and DailyChallenge.is_canonical_date(parts[1]) \
		and parts[2] == "v%d" % DailyChallenge.GENERATOR_VERSION \
		and parts[3] == str(event.duration_ms) and event.duration_ms in RoundDuration.VALUES \
		and parts[4] in ["one_handed", "one_handed_color", "multi_touch", "multi_touch_color"] \
		and parts[5] == "r%d" % DailyChallenge.RULESET_VERSION


func _qualify(day_index: int, now: int) -> void:
	var streak: Dictionary = data["streak"]
	var previous: int = streak["last_qualified_day"]
	if day_index <= previous:
		return
	var profile: Dictionary = data["profile"]
	var current: int = int(profile["current_daily_streak"]) + 1 if day_index == previous + 1 else 1
	profile["current_daily_streak"] = current
	_maximum(profile, "longest_daily_streak", current)
	_increment(streak, "total_qualified_days", 1)
	streak["last_qualified_day"] = day_index
	if ProgressionCatalog.RULES.streak_entitlements.has(current):
		_entitlement("streak", current, ProgressionCatalog.RULES.streak_entitlements[current], now)


func _select_period(kind: String, period: String, count: int) -> void:
	var active: Dictionary = data["active_missions"]
	if active.get(kind, {}).get("id") != kind + ":" + period:
		active[kind] = _rotation(kind, period, ProgressionCatalog.RULES.missions, count)


func _rotation(kind: String, period: String, pool: Array[Dictionary], slots: int,
		weekly_challenge: bool = false) -> Dictionary:
	var id: String = kind + ":" + period
	var hash_key: String = ("challenge:" if weekly_challenge else "mission:") + id
	var items: Array[Dictionary] = []
	for rule: Dictionary in ProgressionCatalog.rotation(hash_key, pool, slots):
		var item: Dictionary = rule.duplicate()
		item["target"] = int(rule["target"] if weekly_challenge else rule[kind + "_target"])
		item["xp"] = int(rule["xp"] if weekly_challenge else rule[kind + "_xp"])
		item["id"] = id + ":" + String(rule["id"])
		item["reward_id"] = "weekly:" + period if weekly_challenge else "mission:" + String(item["id"])
		item["progress"] = 0
		item["amount"] = 0
		item["values"] = {}
		item["completed"] = false
		if item["metric"] == "duration":
			item["parameter"] = ProgressionCatalog.RULES.mission_duration_ms
		items.append(item)
	return {"id": id, "items": items, "completed": false}


func _objective_view(period: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item: Dictionary in period.get("items", []):
		result.append(item.duplicate(true))
	return result


func _progress_objectives(metric: String, value: int, now: int, distinct: String = "") -> void:
	_progress_period(data["active_missions"].get("daily", {}), metric, value, now, distinct, false)
	_progress_period(data["active_missions"].get("weekly", {}), metric, value, now, distinct, false)
	_progress_period(data["weekly_challenge"], metric, value, now, distinct, true)


func _progress_period(period: Dictionary, metric: String, value: int, now: int,
		distinct: String, weekly_challenge: bool) -> void:
	if period.is_empty() or bool(period["completed"]):
		return
	var complete: bool = true
	for item: Dictionary in period["items"]:
		if item["metric"] == metric and not bool(item["completed"]):
			var target: int = item["target"]
			var progress: int = item["progress"]
			if not distinct.is_empty():
				item["values"][distinct] = true
				progress = item["values"].size()
			elif metric == "streak":
				progress = maxi(progress, value)
			elif metric == "play_minutes":
				_increment(item, "amount", value)
				progress = floori(float(item["amount"]) / 60000.0)
			else:
				progress += value
			item["progress"] = mini(target, progress)
			if progress >= target:
				item["completed"] = true
				if not weekly_challenge:
					_earn(item["reward_id"], "mission", item["id"], "xp", item["xp"], "", now)
		complete = complete and bool(item["completed"])
	if complete:
		period["completed"] = true
		if weekly_challenge:
			_increment(data["profile"], "completed_weekly_challenges", 1)
			_earn(period["id"], "weekly", period["id"], "xp", ProgressionCatalog.RULES.weekly_completion_xp, "", now)


func _achievement_value(item: Dictionary) -> int:
	if data["unlocked_achievements"].has(item["id"]):
		return item["target"]
	var profile: Dictionary = data["profile"]
	var stats: Dictionary = data["statistics"]
	match item["metric"]:
		"success": return profile["total_successful_rounds"]
		"runs": return profile["total_completed_runs"]
		"streak": return profile["longest_correct_streak"]
		"daily_streak": return profile["longest_daily_streak"]
		"daily": return profile["completed_daily_challenges"]
		"weekly": return profile["completed_weekly_challenges"]
		"level": return level()
		"classic_duration": return _number(stats.get("classic:" + String(item["parameter"])))
		"mode": return _number(stats.get("mode:" + String(item["parameter"])))
		_: return _number(stats.get(item["metric"]))


func _evaluate_unlocks(now: int) -> void:
	var definitions: Array[Dictionary] = ProgressionCatalog.RULES.achievements
	var unlocked: Dictionary = data["unlocked_achievements"]
	# A second pass can observe XP from a later rule. New unlocks advance this
	# fixed set monotonically, requiring at most one pass per definition.
	var pass_count: int = definitions.size()
	for iteration: int in pass_count:
		var new_unlock: bool = false
		var current_level: int = level()
		for item: Dictionary in definitions:
			var id: String = item["id"]
			if unlocked.has(id):
				continue
			var value: int = current_level if item["metric"] == "level" else _achievement_value(item)
			if value >= int(item["target"]):
				unlocked[id] = maxi(1, now)
				_earn("achievement:" + id, "achievement", id, "xp", item["xp"], "", now, true)
				new_unlock = true
		if not new_unlock:
			break
	var final_level: int = level()
	for milestone: int in ProgressionCatalog.RULES.level_entitlements:
		if milestone <= final_level:
			_entitlement("level", milestone, ProgressionCatalog.RULES.level_entitlements[milestone], now)
	_sync_profile()


func _entitlement(source: String, milestone: int, entitlement_id: String, now: int) -> void:
	var type: String = entitlement_id.get_slice("_", 0)
	_earn("%s:%d:reward" % [source, milestone], source, str(milestone), type, 1, entitlement_id, now)


func _earn(id: String, source: String, source_id: String, type: String, amount: int,
		entitlement: String, now: int, auto_claim: bool = false) -> void:
	var ledger: Dictionary = data["reward_ledger"]
	if ledger.has(id):
		return
	var entry: Dictionary = {
		"transaction_id": id, "source_type": source, "source_id": source_id,
		"reward_type": type, "amount": amount, "entitlement_id": entitlement,
		"earned_at": maxi(1, now), "claimed_at": 0, "schema_version": SCHEMA_VERSION,
	}
	ledger[id] = entry
	if auto_claim:
		_redeem(entry, now)


func _redeem(entry: Dictionary, now: int) -> void:
	entry["claimed_at"] = maxi(int(entry["earned_at"]), now)
	if entry["reward_type"] == "xp":
		_add_xp(entry["amount"])
	else:
		var owned: Dictionary = data["cosmetic_entitlements"]
		if not owned.has(entry["entitlement_id"]):
			owned[entry["entitlement_id"]] = entry["claimed_at"]


func _add_xp(amount: int) -> void:
	_increment(data["profile"], "total_xp", amount)


func _sync_profile() -> void:
	var profile: Dictionary = data["profile"]
	profile["player_level"] = level()
	profile["unlocked_achievement_ids"] = data["unlocked_achievements"].keys()
	profile["unlocked_cosmetic_ids"] = data["cosmetic_entitlements"].keys()
	var claimed: Array[String] = []
	for id: String in data["reward_ledger"]:
		if int(data["reward_ledger"][id]["claimed_at"]) > 0:
			claimed.append(id)
	profile["claimed_reward_ids"] = claimed


func _compact_runs(protected_id: String = "") -> void:
	var runs: Dictionary = data["run_history"]
	var ids: Array = runs.keys()
	ids.erase(protected_id)
	ids.sort_custom(func(a: String, b: String) -> bool:
		return int(runs[a]["timestamp"]) < int(runs[b]["timestamp"]))
	for index: int in range(runs.size() - RUN_HISTORY_LIMIT):
		_maximum(data["clock_state"], "retired_run_time", runs[ids[index]]["timestamp"])
		runs.erase(ids[index])


func _compact_transient_rewards() -> void:
	var ledger: Dictionary = data["reward_ledger"]
	var transient: Array[String] = []
	for id: String in ledger:
		if ledger[id]["source_type"] in ["round", "run"]:
			transient.append(id)
	for index: int in range(transient.size() - TRANSIENT_REWARD_LIMIT):
		ledger.erase(transient[index])


func _compact_periods(day_index: int) -> void:
	var records: Dictionary = data["daily_challenges"]
	var earliest: String = ProgressionClock.day(maxi(0, day_index - DAILY_RECORD_DAYS) * 86400)
	for id: String in records.keys():
		if id.get_slice(":", 1) < earliest:
			records.erase(id)
	var ledger: Dictionary = data["reward_ledger"]
	var claimed: Array[String] = []
	for id: String in ledger:
		var entry: Dictionary = ledger[id]
		if int(entry["claimed_at"]) > 0 and entry["source_type"] in ["daily", "weekly", "mission"]:
			claimed.append(id)
	claimed.sort_custom(func(a: String, b: String) -> bool:
		return int(ledger[a]["earned_at"]) < int(ledger[b]["earned_at"]))
	var active_ids: Array[String] = [String(data["weekly_challenge"].get("id", ""))]
	for kind: String in ["daily", "weekly"]:
		var period: Dictionary = data["active_missions"].get(kind, {})
		for item: Dictionary in period.get("items", []):
			active_ids.append(item["reward_id"])
	var to_remove: int = maxi(0, claimed.size() - CLAIMED_PERIOD_LIMIT)
	for id: String in claimed:
		if to_remove == 0:
			break
		if id not in active_ids:
			ledger.erase(id)
			to_remove -= 1
	_sync_profile()


func _validate_run_history() -> void:
	var runs: Dictionary = data["run_history"]
	for id: Variant in runs.keys():
		var raw: Variant = runs[id]
		if not _valid_identifier(id) or not raw is Dictionary:
			runs.erase(id)
			continue
		var entry: Dictionary = raw
		entry["timestamp"] = _number(entry.get("timestamp"), MAX_TIMESTAMP)
		entry["round"] = _number(entry.get("round"))
		entry["closed"] = entry.get("closed") == true
		if not entry.get("milestones") is Dictionary:
			entry["milestones"] = {}
	_compact_runs()


func _validate_ledger() -> void:
	var ledger: Dictionary = data["reward_ledger"]
	for id: Variant in ledger.keys():
		var raw: Variant = ledger[id]
		if not _valid_identifier(id) or not raw is Dictionary:
			ledger.erase(id)
			continue
		var entry: Dictionary = raw
		var type: Variant = entry.get("reward_type")
		var earned: int = _number(entry.get("earned_at"), MAX_TIMESTAMP)
		var claimed: int = _number(entry.get("claimed_at"), MAX_TIMESTAMP, -1)
		var amount: int = _number(entry.get("amount"))
		if id != entry.get("transaction_id") or entry.get("schema_version") != SCHEMA_VERSION \
				or entry.get("source_type") not in [
					"daily", "weekly", "mission", "achievement", "level", "streak", "run", "round",
				] \
				or not _valid_identifier(entry.get("source_id")) \
				or type not in ["xp", "avatar", "badge", "title"] or earned <= 0 \
				or claimed < 0 or (claimed > 0 and claimed < earned) or amount <= 0 \
				or not entry.get("entitlement_id") is String \
				or (type != "xp" and not _valid_identifier(entry.get("entitlement_id"))):
			ledger.erase(id)
			continue
		entry["earned_at"] = earned
		entry["claimed_at"] = claimed
		entry["amount"] = amount


func _validate_rotations() -> void:
	var active: Dictionary = data["active_missions"]
	for kind: String in ["daily", "weekly"]:
		var period: Variant = active.get(kind, {})
		if not _valid_rotation(period, 3 if kind == "daily" else 5):
			active.erase(kind)
	var weekly: Variant = data["weekly_challenge"]
	if not _valid_rotation(weekly, 3):
		data["weekly_challenge"] = {}


func _valid_rotation(payload: Variant, expected_count: int) -> bool:
	if not payload is Dictionary or not _valid_identifier(payload.get("id")):
		return false
	var items: Variant = payload.get("items")
	if not items is Array or items.size() != expected_count:
		return false
	for raw: Variant in items:
		if not raw is Dictionary or not _valid_identifier(raw.get("id")) \
				or not _valid_identifier(raw.get("reward_id")) or not _valid_identifier(raw.get("metric")) \
				or not _valid_identifier(raw.get("description_key")) or not raw.get("values") is Dictionary \
				or not raw.get("completed") is bool:
			return false
		var item: Dictionary = raw
		item["target"] = _number(item.get("target"), 100000)
		if int(item["target"]) == 0:
			return false
		item["progress"] = _number(item.get("progress"), item["target"])
		item["amount"] = _number(item.get("amount"))
		item["xp"] = _number(item.get("xp"), 1000)
	payload["completed"] = payload.get("completed") == true
	return true


func _supports_avatar(value: Variant) -> bool:
	if value == "avatar_default":
		return true
	return value is String and String(value).begins_with("avatar_") and data["cosmetic_entitlements"].has(value)


static func _valid_identifier(value: Variant) -> bool:
	if not value is String or value.is_empty() or value.length() > 160:
		return false
	for index: int in value.length():
		var c: int = value.unicode_at(index)
		if not ((c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) \
				or c in [45, 46, 58, 95]):
			return false
	return true


static func _valid_uuid(value: Variant) -> bool:
	if not value is String or value.length() != 36:
		return false
	for index: int in value.length():
		var c: int = value.unicode_at(index)
		if index in [8, 13, 18, 23]:
			if c != 45:
				return false
		elif not ((c >= 48 and c <= 57) or (c >= 97 and c <= 102)):
			return false
	return true


static func _uuid() -> String:
	var bytes: PackedByteArray = Crypto.new().generate_random_bytes(16)
	bytes[6] = (bytes[6] & 0x0F) | 0x40
	bytes[8] = (bytes[8] & 0x3F) | 0x80
	var hex: String = bytes.hex_encode()
	return "%s-%s-%s-%s-%s" % [hex.substr(0, 8), hex.substr(8, 4), hex.substr(12, 4),
		hex.substr(16, 4), hex.substr(20)]


static func _clean_name(value: String) -> String:
	var clean: String = ""
	for index: int in mini(value.length(), 128):
		var c: int = value.unicode_at(index)
		if c < 32 or (c >= 127 and c < 160) or c in [0x200E, 0x200F] \
				or (c >= 0x2028 and c <= 0x202E) or (c >= 0x2066 and c <= 0x2069):
			continue
		clean += value[index]
	return clean.strip_edges().left(24)


static func _number(value: Variant, maximum: int = ProgressionCatalog.MAX_XP, fallback: int = 0) -> int:
	if not (value is int or value is float) or not is_finite(float(value)) \
			or value < 0 or value > maximum or floorf(float(value)) != float(value):
		return fallback
	return int(value)


static func _clean_map(map: Dictionary, maximum: int) -> void:
	for key: Variant in map.keys():
		var value: int = _number(map[key], maximum, -1)
		if not _valid_identifier(key) or value < 0:
			map.erase(key)
		else:
			map[key] = value


static func _increment(map: Dictionary, key: String, value: int) -> void:
	map[key] = _number(map.get(key)) + clampi(value, 0, ProgressionCatalog.MAX_XP - _number(map.get(key)))


static func _maximum(map: Dictionary, key: String, value: int) -> void:
	map[key] = maxi(_number(map.get(key)), clampi(value, 0, ProgressionCatalog.MAX_XP))
