extends SafeScreen

const ACHIEVEMENT_CATEGORIES: Array[String] = ["first_steps", "reflex_mastery", "correct_streaks",
	"classic_mastery", "mode_exploration", "duration_mastery", "daily_challenges",
	"weekly_challenges", "player_progression", "playing_consistency"]
const RARITIES: Array[String] = ["common", "rare", "epic", "legendary"]
const AVATARS: Array[String] = ["avatar_default", "avatar_neon", "avatar_sunrise"]
const PAGE_SIZE: int = 10

var page: StringName = &"dashboard"
var _body: VBoxContainer
var _scroll: ScrollContainer
var _duration_ms: int
var _daily_action: Button
var _daily_status: Label
var _category: int = 0
var _rarity: int = 0
var _state: int = 0
var _achievement_page: int = 0
var _achievement_detail: Dictionary
var _toast: Label
var _toast_tween: Tween
var _toast_priority: int
var _xp_meter: ProgressBar
var _xp_level: int = 0
var _toast_timeout: Timer
var _toast_chest: RewardChest
var _claiming_chest: bool


func _ready() -> void:
	super()
	_duration_ms = SaveService.store.round_duration_ms
	button("ACTION_MENU" if page == &"dashboard" else "PROG_DASHBOARD", handle_back)
	label("PROG_" + String(page).to_upper(), DesignTokens.HEADING)
	_toast = label("", DesignTokens.CAPTION, DesignTokens.REWARD)
	_toast.hide()
	_toast_chest = RewardChest.new()
	_toast_chest.hide()
	content.add_child(_toast_chest)
	_toast_timeout = Timer.new()
	_toast_timeout.one_shot = true
	_toast_timeout.timeout.connect(_clear_toast)
	add_child(_toast_timeout)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	content.add_child(_scroll)
	ProgressionService.changed.connect(_refresh)
	ProgressionService.presented.connect(_present)
	SettingsService.changed.connect(_refresh)
	_refresh()


func handle_back() -> void:
	if not _achievement_detail.is_empty():
		_achievement_detail.clear()
		_refresh()
	elif page == &"dashboard":
		SceneRouter.menu()
	else:
		SceneRouter.progression()


func _notification(what: int) -> void:
	super(what)
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_instance_valid(_scroll):
		_refresh.call_deferred()


func _refresh() -> void:
	var previous_xp: int = int(_xp_meter.value) if is_instance_valid(_xp_meter) else -1
	var previous_level: int = _xp_level
	var scroll_y: int = _scroll.scroll_vertical
	if is_instance_valid(_body):
		_scroll.remove_child(_body)
		_body.queue_free()
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 24)
	_scroll.add_child(_body)
	match page:
		&"dashboard": _dashboard()
		&"daily": _daily()
		&"weekly": _weekly()
		&"missions": _missions()
		&"achievements": _achievements()
		&"profile": _profile()
		&"rewards": _rewards()
	ButtonFeedback.attach_tree(_body, FeedbackService.ui_click, _reduce_motion)
	_scroll.set_deferred("scroll_vertical", scroll_y)
	if is_instance_valid(_xp_meter) and previous_xp >= 0 and not _reduce_motion() and (
			int(_xp_meter.value) > previous_xp or _xp_level > previous_level):
		var target: float = _xp_meter.value
		_xp_meter.value = 0 if _xp_level > previous_level else previous_xp
		_xp_meter.create_tween().tween_property(_xp_meter, "value", target, 0.3)


func _dashboard() -> void:
	_identity(_body)
	var daily: VBoxContainer = ProgressionWidgets.card(_body, "PROG_DAILY")
	ProgressionWidgets.text(daily, tr("PROG_DAILY_RULES") % DailyChallenge.ROUND_COUNT)
	ProgressionWidgets.action(daily, "PROG_OPEN_DAILY", SceneRouter.progression.bind(&"daily"), true)
	var domain: PlayerProgression = ProgressionService.progression
	var missions: Array[Dictionary] = domain.daily_missions()
	var completed: int = missions.filter(func(item: Dictionary) -> bool: return item["completed"]).size()
	var mission_card: VBoxContainer = ProgressionWidgets.card(_body, "PROG_DAILY_MISSIONS")
	ProgressionWidgets.text(mission_card, tr("PROG_COUNTER") % [completed, missions.size()])
	ProgressionWidgets.meter(mission_card, completed, missions.size())
	ProgressionWidgets.action(mission_card, "PROG_MISSIONS", SceneRouter.progression.bind(&"missions"))
	for destination: StringName in [&"weekly", &"achievements", &"rewards", &"profile"]:
		ProgressionWidgets.action(_body, "PROG_" + String(destination).to_upper(),
			SceneRouter.progression.bind(destination))


func _identity(parent: Container) -> void:
	var domain: PlayerProgression = ProgressionService.progression
	var profile: Dictionary = domain.data["profile"]
	var card: VBoxContainer = ProgressionWidgets.card(parent)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	card.add_child(row)
	ProgressionWidgets.avatar(row, profile["avatar_id"])
	var lines := VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lines)
	var display_name: String = profile["display_name"]
	ProgressionWidgets.text(lines, display_name if not display_name.is_empty() else tr("PROG_LOCAL_PLAYER"),
		DesignTokens.HEADING).auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var level: Dictionary = domain.level_progress()
	ProgressionWidgets.text(lines, tr("PROG_LEVEL") % level["level"])
	ProgressionWidgets.text(card, tr("PROG_XP_TOTAL") % level["total_xp"])
	_xp_meter = ProgressionWidgets.meter(card, int(level["earned"]), int(level["required"]))
	_xp_level = int(level["level"])
	ProgressionWidgets.text(card, tr("PROG_XP_REMAINING") % level["remaining"] if int(level["required"]) > 0
		else tr("PROG_LEVEL_MAX"))
	ProgressionWidgets.text(card, tr("PROG_CURRENT_STREAK") % profile["current_daily_streak"])


func _daily() -> void:
	ProgressionWidgets.text(_body, tr("PROG_DAILY_RULES") % DailyChallenge.ROUND_COUNT)
	ProgressionWidgets.text(_body, "PROG_LOCAL_RECORDS", DesignTokens.CAPTION)
	ProgressionWidgets.text(_body, "SELECT_DURATION")
	var durations := DurationSelector.new()
	durations.selected_ms = _duration_ms
	durations.duration_changed.connect(_set_duration)
	_body.add_child(durations)
	_daily_status = ProgressionWidgets.text(ProgressionWidgets.card(_body), "")
	_daily_action = ProgressionWidgets.action(_body, "ACTION_PLAY", _start_daily, true)
	_update_daily()


func _today() -> DailyChallenge:
	var now: int = ProgressionService.clock.now()
	return DailyChallenge.new(ProgressionClock.day(now), _duration_ms, not SettingsService.one_handed)


func _set_duration(value: int) -> void:
	_duration_ms = value
	_update_daily()


func _update_daily() -> void:
	var challenge: DailyChallenge = _today()
	var data: Dictionary = ProgressionService.progression.data
	var score: int = int(data["daily_challenges"].get(challenge.id, -1))
	var reset: String = ProgressionClock.day(ProgressionClock.next_day(ProgressionService.clock.now()))
	var completed: bool = data["reward_ledger"].has("daily:%s:completion" % challenge.date)
	var rolled_back: bool = ProgressionClock.day_index(ProgressionService.clock.now()) \
		< int(data["clock_state"]["day_index"])
	var lines: PackedStringArray = [
		tr("PROG_CHALLENGE_DATE") % challenge.date,
		tr("PROG_DAILY_BEST") % score if score >= 0 else tr("PROG_NO_DAILY_RECORD"),
	]
	if completed:
		lines.append(tr("PROG_DAILY_AWARDED"))
	elif rolled_back:
		lines.append(tr("PROG_CLOCK_ROLLBACK"))
	else:
		lines.append(tr("PROG_DAILY_AVAILABLE") % ProgressionCatalog.RULES.daily_completion_xp)
	lines.append(tr("PROG_UTC_RESET") % reset)
	_daily_status.text = "\n".join(lines)
	_daily_action.text = "ACTION_RESTART" if score >= 0 else "ACTION_PLAY"


func _start_daily() -> void:
	SceneRouter.play(_today().configuration())


func _weekly() -> void:
	var now: int = ProgressionService.clock.now()
	var domain: PlayerProgression = ProgressionService.progression
	var period: Dictionary = domain.data["weekly_challenge"]
	var week_id: String = String(period.get("id", "")).get_slice(":", 1)
	var reward: VBoxContainer = ProgressionWidgets.card(_body)
	ProgressionWidgets.text(reward, tr("PROG_WEEK_ID") % week_id)
	if week_id == ProgressionClock.week(now):
		ProgressionWidgets.text(reward,
			tr("PROG_UTC_RESET") % ProgressionClock.day(ProgressionClock.next_week(now)))
	else:
		ProgressionWidgets.text(reward, "PROG_CLOCK_ROLLBACK")
	ProgressionWidgets.text(reward, tr("PROG_REWARD_XP") % ProgressionCatalog.RULES.weekly_completion_xp)
	if period.get("completed", false):
		_add_claim(reward, period["id"])
	_show_objectives(domain.weekly_objectives(), false)
	ProgressionWidgets.action(_body, "PROG_REWARDS", SceneRouter.progression.bind(&"rewards"))


func _missions() -> void:
	var domain: PlayerProgression = ProgressionService.progression
	ProgressionWidgets.text(_body, "PROG_DAILY_MISSIONS", DesignTokens.HEADING)
	_show_objectives(domain.daily_missions())
	ProgressionWidgets.text(_body, "PROG_WEEKLY_MISSIONS", DesignTokens.HEADING)
	_show_objectives(domain.weekly_missions())


func _show_objectives(objectives: Array[Dictionary], claim_separately: bool = true) -> void:
	if objectives.is_empty():
		ProgressionWidgets.text(_body, "PROG_EMPTY")
	for objective: Dictionary in objectives:
		var row: VBoxContainer = ProgressionWidgets.card(_body)
		var target: int = int(objective["target"])
		var progress: int = mini(target, int(objective["progress"]))
		var key: String = objective["description_key"]
		if key == "PROG_MISSION_DURATION":
			ProgressionWidgets.text(row, tr(key) % [floori(float(objective.get("parameter", 3000)) / 1000.0), target])
		else:
			ProgressionWidgets.text(row, tr(key) % target)
		ProgressionWidgets.meter(row, progress, target)
		var counts: Array = [progress, target, maxi(0, target - progress)]
		if claim_separately:
			counts.append(objective["xp"])
			ProgressionWidgets.text(row, tr("PROG_OBJECTIVE_META") % counts, DesignTokens.CAPTION)
		else:
			ProgressionWidgets.text(row, tr("PROG_OBJECTIVE_COUNTER") % counts, DesignTokens.CAPTION)
		if objective["completed"]:
			if claim_separately:
				_add_claim(row, objective["reward_id"])
			else:
				ProgressionWidgets.text(row, "PROG_COMPLETED", DesignTokens.CAPTION)


func _achievements() -> void:
	var definitions: Array[Dictionary] = ProgressionService.progression.achievements()
	var unlocked: int = definitions.filter(func(item: Dictionary) -> bool: return int(item["unlocked_at"]) > 0).size()
	var percent: int = roundi(100.0 * unlocked / maxf(1.0, definitions.size()))
	ProgressionWidgets.text(_body, tr("PROG_ACHIEVEMENT_COUNT") % [unlocked, definitions.size(), percent])
	if not _achievement_detail.is_empty():
		var detail := AchievementCard.new()
		_body.add_child(detail)
		detail.configure(_achievement_detail, true)
		ProgressionWidgets.action(_body, "PROG_BACK_LIST", handle_back)
		return

	var categories: Array[String] = ["PROG_ALL_CATEGORIES"]
	for category: String in ACHIEVEMENT_CATEGORIES:
		categories.append("PROG_CATEGORY_" + category.to_upper())
	var rarities: Array[String] = ["PROG_ALL_RARITIES"]
	for rarity: String in RARITIES:
		rarities.append("PROG_RARITY_" + rarity.to_upper())
	_filter(categories, _category, _select_category)
	_filter(rarities, _rarity, _select_rarity)
	_filter(["PROG_ALL_STATES", "PROG_LOCKED", "PROG_UNLOCKED"], _state, _select_state)

	var matches: Array[Dictionary] = definitions.filter(_matches)
	if matches.is_empty():
		ProgressionWidgets.text(_body, "PROG_EMPTY_FILTER")
		return
	var last: int = ceili(float(matches.size()) / PAGE_SIZE) - 1
	_achievement_page = clampi(_achievement_page, 0, last)
	var start: int = _achievement_page * PAGE_SIZE
	for index: int in range(start, mini(start + PAGE_SIZE, matches.size())):
		var card := AchievementCard.new()
		_body.add_child(card)
		card.configure(matches[index])
		card.inspected.connect(_inspect)
	var navigation := HBoxContainer.new()
	navigation.add_theme_constant_override("separation", 16)
	_body.add_child(navigation)
	ProgressionWidgets.action(navigation, "PROG_PREVIOUS", _change_page.bind(-1)).disabled = _achievement_page == 0
	ProgressionWidgets.action(navigation, "PROG_NEXT", _change_page.bind(1)).disabled = _achievement_page == last
	ProgressionWidgets.text(_body, tr("PROG_PAGE_COUNT") % [_achievement_page + 1, last + 1])


func _inspect(definition: Dictionary) -> void:
	_achievement_detail = definition.duplicate()
	_scroll.scroll_vertical = 0
	_refresh()


func _change_page(direction: int) -> void:
	_achievement_page += direction
	_scroll.scroll_vertical = 0
	_refresh()


func _filter(keys: Array[String], selected: int, action: Callable) -> void:
	var options := OptionButton.new()
	options.custom_minimum_size.y = DesignTokens.TOUCH
	options.fit_to_longest_item = false
	for key: String in keys:
		options.add_item(key)
	options.select(selected)
	options.item_selected.connect(action)
	_body.add_child(options)


func _select_category(index: int) -> void:
	_category = index
	_change_page(-_achievement_page)


func _select_rarity(index: int) -> void:
	_rarity = index
	_change_page(-_achievement_page)


func _select_state(index: int) -> void:
	_state = index
	_change_page(-_achievement_page)


func _matches(definition: Dictionary) -> bool:
	if _category > 0 and definition["category"] != ACHIEVEMENT_CATEGORIES[_category - 1]:
		return false
	if _rarity > 0 and definition["rarity"] != RARITIES[_rarity - 1]:
		return false
	var unlocked: bool = int(definition["unlocked_at"]) > 0
	return _state == 0 or unlocked == (_state == 2)


func _profile() -> void:
	_identity(_body)
	var data: Dictionary = ProgressionService.progression.data
	var profile: Dictionary = data["profile"]
	var identity: VBoxContainer = ProgressionWidgets.card(_body, "PROG_DISPLAY_NAME")
	var edit := LineEdit.new()
	edit.placeholder_text = tr("PROG_OPTIONAL_NAME")
	edit.text = profile["display_name"]
	edit.max_length = 32
	edit.custom_minimum_size.y = DesignTokens.TOUCH
	identity.add_child(edit)
	var save: Button = ProgressionWidgets.action(identity, "PROG_SAVE_NAME", _save_name.bind(edit))
	save.disabled = true
	edit.text_changed.connect(func(value: String) -> void: save.disabled = value == profile["display_name"])
	edit.text_submitted.connect(func(value: String) -> void:
		if value != profile["display_name"]:
			_save_name(edit))
	ProgressionWidgets.text(_body, "PROG_AVATAR", DesignTokens.HEADING)
	for id: String in AVATARS:
		if id != "avatar_default" and not data["cosmetic_entitlements"].has(id):
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		_body.add_child(row)
		ProgressionWidgets.avatar(row, id)
		var selected: bool = id == profile["avatar_id"]
		var key: String = "PROG_REWARD_" + id.to_upper()
		var choose: Button = ProgressionWidgets.action(row,
			tr("PROG_SELECTED_AVATAR") % tr(key) if selected else key, _select_avatar.bind(id))
		choose.disabled = selected
	var summary: VBoxContainer = ProgressionWidgets.card(_body, "PROG_PROFILE_STATS")
	for key: String in ["total_completed_runs", "total_successful_rounds", "total_failed_rounds",
			"longest_correct_streak", "longest_daily_streak", "completed_daily_challenges",
			"completed_weekly_challenges"]:
		ProgressionWidgets.text(summary, tr("PROG_PROFILE_" + key.to_upper()) % profile[key])
	var elapsed: int = floori(float(profile["total_active_playtime_ms"]) / 1000.0)
	ProgressionWidgets.text(summary, tr("PROG_PLAYTIME") % [floori(float(elapsed) / 60.0), elapsed % 60])
	ProgressionWidgets.text(summary, tr("PROG_ACHIEVEMENT_TOTAL") % data["unlocked_achievements"].size())
	_records()


func _save_name(edit: LineEdit) -> void:
	if not ProgressionService.rename_profile(edit.text):
		_show_notice(tr("PROG_UPDATE_FAILED"), 3)


func _select_avatar(id: String) -> void:
	if not ProgressionService.select_avatar(id):
		_show_notice(tr("PROG_UPDATE_FAILED"), 3)


func _records() -> void:
	var registry: MiniGameRegistry = (load("res://data/game_rules.tres") as GameRules).registry
	var records: VBoxContainer = ProgressionWidgets.card(_body, "PROG_MODE_RECORDS")
	for definition: GameModeDefinition in GameModeRegistry.CATALOG:
		if not definition.record_eligible:
			continue
		var mode: StringName = definition.id
		ProgressionWidgets.text(records, String(definition.name_key), DesignTokens.HEADING)
		for duration: int in definition.supported_durations:
			var duration_label: String = tr(RoundDuration.label_key(duration))
			if definition.category_required:
				for category: StringName in GameModeRegistry.categories(registry):
					var best: int = SaveService.store.best_for_mode(mode, duration, category)
					if best > 0:
						ProgressionWidgets.text(records, tr("PROG_CATEGORY_RECORD") % [
							tr(ModePresentation.category_key(category)), duration_label, best,
						], DesignTokens.CAPTION)
			else:
				ProgressionWidgets.text(records, tr("BEST_FOR_DURATION") % [
					duration_label, SaveService.store.best_for_mode(mode, duration),
				], DesignTokens.CAPTION)


func _rewards() -> void:
	var data: Dictionary = ProgressionService.progression.data
	var ledger: Dictionary = data["reward_ledger"]
	var available: Array[String] = []
	var claimed: Array[String] = []
	for id: String in ledger:
		var transaction: Dictionary = ledger[id]
		if int(transaction.get("claimed_at", 0)) <= 0:
			available.append(id)
		elif transaction.get("source_type", "") in ["level", "streak", "mission", "weekly", "achievement", "daily"]:
			claimed.append(id)
	available.sort()
	claimed.sort_custom(func(a: String, b: String) -> bool:
		return int(ledger[a]["claimed_at"]) > int(ledger[b]["claimed_at"]))
	ProgressionWidgets.text(_body, "PROG_AVAILABLE", DesignTokens.HEADING)
	ProgressionWidgets.action(_body, "PROG_CLAIM_ALL", _claim_all).disabled = available.is_empty()
	if available.is_empty():
		ProgressionWidgets.text(_body, "PROG_EMPTY")
	for id: String in available:
		_reward(ledger, id)
	ProgressionWidgets.text(_body, "PROG_ENTITLEMENTS", DesignTokens.HEADING)
	var entitlements: Dictionary = data["cosmetic_entitlements"]
	if entitlements.is_empty():
		ProgressionWidgets.text(_body, "PROG_EMPTY")
	for id: String in entitlements:
		ProgressionWidgets.text(_body, "PROG_REWARD_" + id.to_upper())
	ProgressionWidgets.text(_body, "PROG_MILESTONES", DesignTokens.HEADING)
	for level: int in ProgressionCatalog.RULES.level_entitlements:
		var entitlement: String = ProgressionCatalog.RULES.level_entitlements[level]
		ProgressionWidgets.text(_body, tr("PROG_LEVEL_MILESTONE") % [level,
			tr("PROG_REWARD_" + entitlement.to_upper())])
	for days: int in ProgressionCatalog.RULES.streak_entitlements:
		var entitlement: String = ProgressionCatalog.RULES.streak_entitlements[days]
		ProgressionWidgets.text(_body, tr("PROG_STREAK_REWARD") % [days,
			tr("PROG_REWARD_" + entitlement.to_upper())])
	ProgressionWidgets.text(_body, "PROG_RECENT_CLAIMS", DesignTokens.HEADING)
	if claimed.is_empty():
		ProgressionWidgets.text(_body, "PROG_EMPTY")
	for index: int in range(mini(claimed.size(), 10)):
		_reward(ledger, claimed[index])


func _reward(ledger: Dictionary, id: String) -> void:
	var transaction: Dictionary = ledger[id]
	var entitlement: String = transaction.get("entitlement_id", "")
	var row: VBoxContainer = ProgressionWidgets.card(_body)
	if entitlement.is_empty():
		ProgressionWidgets.text(row, tr("PROG_REWARD_XP") % int(transaction.get("amount", 0)))
	else:
		var key: String = "PROG_REWARD_" + entitlement.to_upper()
		if _is_chest(id):
			var chest := RewardChest.new()
			chest.openness = 1.0 if int(transaction["claimed_at"]) > 0 else 0.0
			row.add_child(chest)
			ProgressionWidgets.text(row, tr("PROG_CHEST_CONTENTS") % tr(key))
		else:
			ProgressionWidgets.text(row, key)
	_add_claim(row, id)


func _add_claim(row: VBoxContainer, id: String) -> void:
	var transaction: Dictionary = ProgressionService.progression.data["reward_ledger"].get(id, {})
	if transaction.is_empty():
		ProgressionWidgets.text(row, "PROG_COMPLETED", DesignTokens.CAPTION)
	elif int(transaction.get("claimed_at", 0)) > 0:
		ProgressionWidgets.text(row, "PROG_CLAIMED", DesignTokens.CAPTION)
	else:
		ProgressionWidgets.action(row, "PROG_CLAIM", _claim.bind(id), true)


func _is_chest(id: String) -> bool:
	return id in ["level:25:reward", "level:50:reward", "level:100:reward", "streak:100:reward"]


func _claim(id: String) -> void:
	_claiming_chest = _is_chest(id)
	if not ProgressionService.claim(id):
		_show_notice(tr("PROG_UPDATE_FAILED"), 3)
	_claiming_chest = false


func _claim_all() -> void:
	var ledger: Dictionary = ProgressionService.progression.data["reward_ledger"]
	for id: String in ledger:
		if _is_chest(id) and int(ledger[id]["claimed_at"]) == 0:
			_claiming_chest = true
			break
	if not ProgressionService.claim_all():
		_show_notice(tr("PROG_UPDATE_FAILED"), 3)
	_claiming_chest = false


func _present(kind: StringName, amount: int) -> void:
	var priority: int = 1
	match kind:
		&"ACHIEVEMENT_UNLOCKED", &"MISSION_COMPLETE": priority = 2
		&"PLAYER_LEVEL_UP", &"REWARD_CLAIMED", &"STREAK_MILESTONE": priority = 3
	_show_notice(tr("PROG_EVENT_" + String(kind)) % amount, priority)
	if kind == &"REWARD_CLAIMED" and _claiming_chest:
		_toast_chest.show()
		_toast_chest.reveal(_reduce_motion())


func _show_notice(message: String, priority: int) -> void:
	if priority < _toast_priority:
		return
	_toast_priority = priority
	_toast.text = message
	_toast.show()
	_toast_timeout.start(2.4)
	if _toast_tween != null:
		_toast_tween.kill()
	_toast.modulate.a = 1.0
	if not _reduce_motion():
		_toast.modulate.a = 0.25
		_toast_tween = create_tween()
		_toast_tween.tween_property(_toast, "modulate:a", 1.0, 0.24)


func _clear_toast() -> void:
	_toast_priority = 0
	_toast.hide()
	_toast_chest.hide()


func _reduce_motion() -> bool:
	return SettingsService.reduced_motion or SaveService.store.effect_intensity == SaveStore.EffectIntensity.MINIMAL
