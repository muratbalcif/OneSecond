extends SafeScreen

var _body: VBoxContainer
var _status: Label
var _generation: int
var _select_mode: bool = false


func _ready() -> void:
	super()
	header("OS23_DUELS_TITLE", SceneRouter.competition)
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
	_body.add_theme_constant_override("separation", 16)
	scroll.add_child(_body)
	_rebuild()


func _refresh_status() -> void:
	_status.text = OnlineService.status_key()


func _rebuild() -> void:
	_generation += 1
	for child: Node in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	if not OnlineService.enabled("FEATURE_DUELS"):
		ProgressionWidgets.text(_body, "OS19_DUELS_COMING")
		return
	if not OnlineService.enabled("FEATURE_FRIENDS"):
		ProgressionWidgets.text(_body, "OS23_FRIENDS_REQUIRED")
		return
	if OnlineService.player.is_empty():
		ProgressionWidgets.text(_body, "OS10_AUTH_REQUIRED")
		ProgressionWidgets.action(_body, "OS10_SIGN_IN", _sign_in, true)
		return
	if _select_mode:
		_friend_select()
		return
	_load_dashboard()


func _load_dashboard() -> void:
	var generation: int = _generation
	var loading: Label = ProgressionWidgets.text(_body, "OS19_LOADING")
	var stats_reply: OnlineHttp.Reply = await OnlineService.call_api("/duels/stats")
	var list_reply: OnlineHttp.Reply = await OnlineService.call_api("/duels")
	var summary_reply: OnlineHttp.Reply = await OnlineService.call_api("/duels/summary")
	if generation != _generation:
		return
	loading.queue_free()
	if not stats_reply.ok() or not list_reply.ok():
		ProgressionWidgets.text(_body, _error_key(list_reply.code if not list_reply.ok() else stats_reply.code))
		ProgressionWidgets.action(_body, "OS19_RETRY", _rebuild, true)
		return
	_stats_row(stats_reply.data if stats_reply.data is Dictionary else {})
	ProgressionWidgets.action(_body, "OS23_NEW_DUEL", func() -> void:
		_select_mode = true
		_rebuild(), true)
	var items: Array = list_reply.data.get("items", []) if list_reply.data is Dictionary else []
	var active: Array = []
	var incoming: Array = []
	var recent: Array = []
	for item: Variant in items:
		if not item is Dictionary:
			continue
		var state: String = str(item.get("state", "")).to_upper()
		if state == "INVITED" and bool(item.get("incoming", false)):
			incoming.append(item)
		elif state in ["ACCEPTED", "IN_PROGRESS", "WAITING_FOR_OPPONENT"]:
			active.append(item)
		elif state in ["COMPLETED", "FORFEITED"]:
			recent.append(item)
	if summary_reply.ok() and summary_reply.data is Dictionary:
		ProgressionWidgets.text(_body, tr("OS23_HUB_BADGE") % [
			int(summary_reply.data.get("pending_invitations", 0)),
			int(summary_reply.data.get("active_duels", 0)),
		], DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	if not active.is_empty():
		ProgressionWidgets.text(_body, "OS23_ACTIVE", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
		for item: Variant in active:
			_active_card(item)
	if not incoming.is_empty():
		ProgressionWidgets.text(_body, "OS23_INCOMING", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
		for item: Variant in incoming:
			_invite_card(item)
	if not recent.is_empty():
		ProgressionWidgets.text(_body, "OS23_RECENT", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
		for index: int in mini(recent.size(), 8):
			_recent_card(recent[index])
	if active.is_empty() and incoming.is_empty() and recent.is_empty():
		ProgressionWidgets.text(_body, "OS23_EMPTY")


func _stats_row(stats: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_body.add_child(row)
	_stat_chip(row, int(stats.get("wins", 0)), "OS23_WINS", DesignTokens.PRIMARY)
	_stat_chip(row, int(stats.get("losses", 0)), "OS23_LOSSES", Color("#FF4D8D"))
	_stat_chip(row, int(stats.get("draws", 0)), "OS23_DRAWS", DesignTokens.TEXT_SECONDARY)
	ProgressionWidgets.text(_body, tr("OS23_STREAK") % int(stats.get("current_win_streak", 0)),
		DesignTokens.CAPTION, DesignTokens.REWARD)


func _stat_chip(parent: Control, value: int, key: String, color: Color) -> void:
	var card := ArcadeCard.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(card)
	var column := VBoxContainer.new()
	card.add_child(column)
	ProgressionWidgets.text(column, str(value), DesignTokens.HEADING, color)
	ProgressionWidgets.text(column, key, DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)


func _active_card(item: Dictionary) -> void:
	var card: VBoxContainer = ProgressionWidgets.card(_body)
	var opponent: Dictionary = item.get("opponent", {}) if item.get("opponent") is Dictionary else {}
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	var you := VBoxContainer.new()
	you.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(you)
	ProgressionWidgets.text(you, "OS23_YOU", DesignTokens.CAPTION, DesignTokens.PRIMARY)
	var own: Variant = item.get("own_score", item.get("ownScore"))
	ProgressionWidgets.text(you, str(own) if own != null else "—", DesignTokens.HEADING)
	ProgressionWidgets.text(row, "OS23_VS", DesignTokens.HEADING, Color("#FF4D8D"))
	var them := VBoxContainer.new()
	them.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(them)
	ProgressionWidgets.text(them, _name(opponent), DesignTokens.CAPTION, Color("#FF4D8D"))
	if bool(item.get("opponent_pending", false)):
		ProgressionWidgets.text(them, "?", DesignTokens.HEADING)
		ProgressionWidgets.text(card, "OS23_WAITING_OPPONENT", DesignTokens.CAPTION, DesignTokens.REWARD)
	elif item.get("opponent_score", item.get("opponentScore")) != null:
		ProgressionWidgets.text(them, str(item.get("opponent_score", item.get("opponentScore"))), DesignTokens.HEADING)
	else:
		ProgressionWidgets.text(them, "—", DesignTokens.HEADING)
	ProgressionWidgets.text(card, tr("OS23_ROUNDS_LEFT") % [
		10, _remain(str(item.get("play_expires_at", item.get("expires_at", "")))),
	], DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	var id: String = str(item.get("id", ""))
	if bool(item.get("can_start", false)):
		ProgressionWidgets.action(card, "OS23_PLAY_NOW", _start_duel.bind(id), true)
	ProgressionWidgets.action(card, "OS23_VIEW", _open_duel.bind(id))


func _invite_card(item: Dictionary) -> void:
	var card: VBoxContainer = ProgressionWidgets.card(_body)
	var opponent: Dictionary = item.get("opponent", {}) if item.get("opponent") is Dictionary else {}
	ProgressionWidgets.text(card, tr("OS23_CHALLENGING") % _name(opponent))
	var id: String = str(item.get("id", ""))
	var path: String = "/duels/" + id.uri_encode()
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	card.add_child(actions)
	ProgressionWidgets.action(actions, "OS10_ACCEPT", _mutate.bind(path + "/accept", HTTPClient.METHOD_POST, {}))
	ProgressionWidgets.action(actions, "OS10_DECLINE", _mutate.bind(path + "/decline", HTTPClient.METHOD_POST, {}))


func _recent_card(item: Dictionary) -> void:
	var card: VBoxContainer = ProgressionWidgets.card(_body)
	var opponent: Dictionary = item.get("opponent", {}) if item.get("opponent") is Dictionary else {}
	var own: Variant = item.get("own_score", item.get("ownScore"))
	var other: Variant = item.get("opponent_score", item.get("opponentScore"))
	ProgressionWidgets.text(card, _name(opponent))
	if own != null and other != null:
		ProgressionWidgets.text(card, "%s — %s" % [str(own), str(other)], DesignTokens.BODY)
	var outcome: String = str(item.get("outcome", "")).to_upper()
	var winner: String = str(item.get("winner_id", ""))
	var me: String = str(OnlineService.player.get("id", ""))
	var label_key: String = "OS23_DRAW"
	var color: Color = DesignTokens.TEXT_PRIMARY
	if outcome == "FORFEIT_WIN" or outcome == "WIN":
		if winner == me:
			label_key = "OS23_VICTORY"
			color = DesignTokens.PRIMARY
		else:
			label_key = "OS23_DEFEAT"
			color = Color("#FF4D8D")
	ProgressionWidgets.text(card, label_key, DesignTokens.CAPTION, color)
	ProgressionWidgets.action(card, "OS23_VIEW", _open_duel.bind(str(item.get("id", ""))))


func _friend_select() -> void:
	ProgressionWidgets.text(_body, "OS23_SELECT_FRIEND", DesignTokens.HEADING)
	ProgressionWidgets.action(_body, "OS10_CANCEL", func() -> void:
		_select_mode = false
		_rebuild())
	var generation: int = _generation
	var loading: Label = ProgressionWidgets.text(_body, "OS19_LOADING")
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/friends" + OnlineService.query({"sort": "online"}))
	if generation != _generation:
		return
	loading.queue_free()
	if not reply.ok() or not reply.data is Dictionary:
		ProgressionWidgets.text(_body, _error_key(reply.code))
		return
	var items: Array = reply.data.get("items", [])
	if items.is_empty():
		ProgressionWidgets.text(_body, "OS22_EMPTY_FRIENDS")
		return
	for item: Variant in items:
		if not item is Dictionary:
			continue
		var card: VBoxContainer = ProgressionWidgets.card(_body)
		ProgressionWidgets.avatar(card, str(item.get("avatar_id", item.get("avatarId", "avatar_default"))))
		ProgressionWidgets.text(card, _name(item))
		ProgressionWidgets.text(card, tr("OS22_LEVEL") % int(item.get("level", 1)),
			DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
		var code: String = str(item.get("public_code", item.get("publicCode", "")))
		if not code.is_empty():
			ProgressionWidgets.action(card, "OS23_CHALLENGE", _invite.bind(code), true)


func _invite(code: String) -> void:
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/duels/invite", HTTPClient.METHOD_POST, {
		"publicCode": code,
	})
	if generation != _generation:
		return
	if not reply.ok():
		_status.text = _error_key(reply.code)
		return
	_select_mode = false
	_rebuild()


func _start_duel(id: String) -> void:
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api(
		"/duels/" + id.uri_encode() + "/start", HTTPClient.METHOD_POST, {})
	if generation != _generation:
		return
	if not reply.ok() or not reply.data is Dictionary:
		_status.text = _error_key(reply.code)
		return
	if not SceneRouter.ranked(reply.data):
		_status.text = "OS10_TICKET_INVALID"


func _open_duel(id: String) -> void:
	if id.is_empty():
		return
	SceneRouter.duel_result(id)


func _mutate(path: String, method: HTTPClient.Method, payload: Dictionary) -> void:
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api(path, method, payload)
	if generation != _generation:
		return
	if not reply.ok():
		_status.text = _error_key(reply.code)
		return
	_rebuild()


func _sign_in() -> void:
	if OnlineService.enabled("FEATURE_USERNAME_AUTH"):
		SceneRouter.auth(&"sign_in")
		return
	var generation: int = _generation
	if await OnlineService.sign_in() and generation == _generation:
		_rebuild()


func _name(item: Dictionary) -> String:
	var value: Variant = item.get("display_name", item.get("displayName", ""))
	return value if value is String and not value.is_empty() else tr("OS10_ANONYMOUS")


func _remain(iso: String) -> String:
	if iso.is_empty():
		return "--"
	var ends: int = Time.get_unix_time_from_datetime_string(iso.get_slice(".", 0))
	var remain: int = maxi(0, ends - Time.get_unix_time_from_system())
	@warning_ignore("integer_division")
	var hours: int = remain / 3600
	return "%d h" % hours


func _error_key(code: String) -> String:
	match code:
		"OFFLINE", "NETWORK_ERROR": return "OS10_OFFLINE"
		"AUTH_REQUIRED", "UNAUTHORIZED": return "OS10_AUTH_REQUIRED"
		"FEATURE_DISABLED": return "OS19_DUELS_COMING"
		"DUEL_FRIEND_REQUIRED": return "OS23_FRIENDS_REQUIRED"
		"DUEL_ALREADY_ACTIVE", "DUEL_ACTIVE_LIMIT": return "OS23_LIMIT"
		"DUEL_DAILY_LIMIT", "DUEL_COOLDOWN": return "OS23_RATE_LIMIT"
		_: return "OS10_REQUEST_FAILED"
