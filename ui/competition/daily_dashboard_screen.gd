extends SafeScreen

var _body: VBoxContainer
var _status: Label
var _generation: int
var _profile: Dictionary = {}


func _ready() -> void:
	super()
	OnlineService.track_analytics("challenge", {"mode":"daily","stage":"viewed"})
	header("OS21_DAILY_TITLE", SceneRouter.competition)
	_status = label("", DesignTokens.CAPTION, DesignTokens.ACCENT)
	OnlineService.changed.connect(_refresh_status)
	_refresh_status()
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	content.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 20)
	scroll.add_child(_body)
	_load()


func _refresh_status() -> void:
	_status.text = OnlineService.status_key()


func _load() -> void:
	_generation += 1
	for child: Node in _body.get_children():
		child.queue_free()
	if not OnlineService.enabled("FEATURE_ONLINE_DAILY_CHALLENGES"):
		ProgressionWidgets.text(_body, "OS19_DAILY_COMING")
		ProgressionWidgets.action(_body, "OS19_LOCAL_CHALLENGES", SceneRouter.progression.bind(&"daily"), true)
		return
	if OnlineService.player.is_empty():
		ProgressionWidgets.text(_body, "OS10_AUTH_REQUIRED")
		ProgressionWidgets.action(_body, "OS10_SIGN_IN", _sign_in, true)
		return
	var loading: Label = ProgressionWidgets.text(_body, "OS19_LOADING")
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/challenges/daily/me")
	if generation != _generation:
		return
	loading.queue_free()
	if not reply.ok() or not reply.data is Dictionary:
		ProgressionWidgets.text(_body, _error_key(reply.code))
		ProgressionWidgets.action(_body, "OS19_RETRY", _load, true)
		return
	_profile = reply.data
	_render()


func _render() -> void:
	for child: Node in _body.get_children():
		child.queue_free()
	_challenge_card()
	_streak_card()
	_actions()
	_history()


func _challenge_card() -> void:
	var card := ArcadeCard.new()
	_body.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	card.add_child(column)
	ProgressionWidgets.text(column, "OS21_TODAY_CHALLENGE", DesignTokens.HEADING)
	ProgressionWidgets.text(column, tr("OS21_ROUND_INFO") % 10, DesignTokens.BODY, DesignTokens.TEXT_SECONDARY)
	var ends: String = str(_profile.get("ends_at", ""))
	ProgressionWidgets.text(column, tr("OS21_RESETS_AT") % _countdown_label(ends),
		DesignTokens.CAPTION, DesignTokens.ACCENT)
	ProgressionWidgets.text(column, tr("OS21_PARTICIPANTS") % int(_profile.get("participant_count", 0)),
		DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	var rewards: Dictionary = _profile.get("rewards", {}) if _profile.get("rewards") is Dictionary else {}
	ProgressionWidgets.text(column, tr("OS21_COMPLETION_REWARD") % int(rewards.get("completion_sc", 50)),
		DesignTokens.BODY, DesignTokens.REWARD)
	var status: String = str(_profile.get("participation_status", "NOT_STARTED"))
	ProgressionWidgets.text(column, "OS21_STATUS_%s" % status, DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	if bool(_profile.get("completed", false)):
		ProgressionWidgets.text(column, tr("OS21_VERIFIED_SCORE") % int(_profile.get("verified_score", 0)),
			DesignTokens.HEADING, DesignTokens.PRIMARY)


func _streak_card() -> void:
	var streak: Dictionary = _profile.get("streak", {}) if _profile.get("streak") is Dictionary else {}
	var card := ArcadeCard.new()
	_body.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	card.add_child(column)
	ProgressionWidgets.text(column, tr("OS21_STREAK_CURRENT") % int(streak.get("current", 0)),
		DesignTokens.HEADING, DesignTokens.WARNING)
	ProgressionWidgets.text(column, tr("OS21_STREAK_LONGEST") % int(streak.get("longest", 0)),
		DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	var next: Variant = streak.get("next_milestone")
	if next is Dictionary:
		ProgressionWidgets.text(column, tr("OS21_STREAK_NEXT") % [
			int(next.get("streak", 0)), int(next.get("sc", 0)),
		], DesignTokens.CAPTION, DesignTokens.REWARD)


func _actions() -> void:
	var completed: bool = bool(_profile.get("completed", false))
	var available: bool = bool(_profile.get("official_attempt_available", false))
	if completed:
		ProgressionWidgets.action(_body, "OS21_VIEW_LEADERBOARD", _open_leaderboard, true)
	elif available:
		ProgressionWidgets.action(_body, "OS21_START_CHALLENGE", _start_official, true)
	else:
		ProgressionWidgets.text(_body, "OS21_ATTEMPT_USED", DesignTokens.BODY, DesignTokens.TEXT_SECONDARY)
		ProgressionWidgets.action(_body, "OS21_VIEW_LEADERBOARD", _open_leaderboard, true)
	_body.add_child(QuickHelpSheet.pre_match_button(self))
	ProgressionWidgets.action(_body, "OS21_PRACTICE", _start_practice)
	ProgressionWidgets.action(_body, "OS19_LOCAL_CHALLENGES", SceneRouter.progression.bind(&"daily"))


func _history() -> void:
	ProgressionWidgets.text(_body, "OS21_HISTORY", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/challenges/daily/history")
	if generation != _generation:
		return
	if not reply.ok() or not reply.data is Dictionary or not reply.data.get("items") is Array:
		ProgressionWidgets.text(_body, "OS21_NO_HISTORY", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
		return
	var items: Array = reply.data["items"]
	if items.is_empty():
		ProgressionWidgets.text(_body, "OS21_NO_HISTORY", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
		return
	for index: int in mini(items.size(), 5):
		if items[index] is Dictionary:
			var item: Dictionary = items[index]
			ProgressionWidgets.text(_body, tr("OS21_HISTORY_ROW") % [
				str(item.get("utc_date", "")), int(item.get("score", 0)),
			], DesignTokens.BODY)


func _start_official() -> void:
	await _start_ticket(false)


func _start_practice() -> void:
	await _start_ticket(true)


func _start_ticket(practice: bool) -> void:
	var generation: int = _generation
	ProgressionWidgets.text(_body, "OS21_TICKET_REQUEST")
	var payload: Dictionary = {
		"mode_id": "daily",
		"duration_ms": RankedCatalog.SESSION_DURATION_MS,
		"ruleset_version": RankedCatalog.VERSION,
		"client_version": str(ProjectSettings.get_setting("application/config/version", "1.0")),
		"capability_partition": "one_handed",
		"assistance_partition": "standard",
		"challenge_id": str(_profile.get("challenge_id", "")),
	}
	if practice:
		payload["category_id"] = "practice"
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/competitive-runs/start", HTTPClient.METHOD_POST, payload)
	if generation != _generation:
		return
	if not reply.ok() or not reply.data is Dictionary:
		_status.text = _error_key(reply.code)
		ProgressionWidgets.action(_body, "OS19_RETRY", _load, true)
		return
	if not SceneRouter.ranked(reply.data):
		_status.text = "OS10_TICKET_INVALID"


func _open_leaderboard() -> void:
	var challenge_id: String = str(_profile.get("challenge_id", ""))
	if challenge_id.is_empty():
		return
	# Friends scope is available on the shared leaderboard screen when FEATURE_FRIENDS is on.
	SceneRouter.competition_leaderboards()


func _sign_in() -> void:
	if OnlineService.enabled("FEATURE_USERNAME_AUTH"):
		SceneRouter.auth(&"sign_in")
		return
	var generation: int = _generation
	if await OnlineService.sign_in() and generation == _generation:
		_load()


func _countdown_label(ends_at: String) -> String:
	if ends_at.is_empty():
		return "--:--"
	var ends: int = Time.get_unix_time_from_datetime_string(ends_at.get_slice(".", 0))
	var remain: int = maxi(0, ends - Time.get_unix_time_from_system())
	@warning_ignore("integer_division")
	var hours: int = remain / 3600
	@warning_ignore("integer_division")
	var minutes: int = (remain % 3600) / 60
	return "%02d:%02d" % [hours, minutes]


static func _error_key(code: String) -> String:
	match code:
		"OFFLINE", "NETWORK_ERROR": return "OS19_OFFLINE"
		"AUTH_REQUIRED", "UNAUTHORIZED": return "OS10_AUTH_REQUIRED"
		"FEATURE_DISABLED": return "OS19_DAILY_COMING"
		"DAILY_ALREADY_COMPLETED", "DAILY_ATTEMPT_USED": return "OS21_ATTEMPT_USED"
	return "OS19_REQUEST_FAILED"
