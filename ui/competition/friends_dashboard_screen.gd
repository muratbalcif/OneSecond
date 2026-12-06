extends SafeScreen

var _body: VBoxContainer
var _status: Label
var _tab: String = "friends"
var _sort: String = "online"
var _generation: int
var _profile_id: String
var _pending_badge: int = 0


func _ready() -> void:
	super()
	NotificationService.maybe_prompt.call_deferred(&"social", self) # OS-40 permission explainer moment
	header("OS22_FRIENDS_TITLE", SceneRouter.competition)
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
	if not OnlineService.enabled("FEATURE_FRIENDS"):
		ProgressionWidgets.text(_body, "OS19_FRIENDS_COMING")
		return
	if OnlineService.player.is_empty():
		ProgressionWidgets.text(_body, "OS10_AUTH_REQUIRED")
		ProgressionWidgets.action(_body, "OS10_SIGN_IN", _sign_in, true)
		return
	_code_card()
	_tabs()
	match _tab:
		"requests": _requests_tab()
		"leaderboard": _leaderboard_tab()
		"privacy": _privacy_tab()
		"add": _add_tab()
		"profile": _profile_tab()
		_: _friends_tab()


func _code_card() -> void:
	var card: VBoxContainer = ProgressionWidgets.card(_body, "OS22_YOUR_CODE")
	var code: String = str(OnlineService.player.get("publicCode", ""))
	ProgressionWidgets.text(card, code if not code.is_empty() else "—", DesignTokens.HEADING, DesignTokens.PRIMARY)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	card.add_child(actions)
	ProgressionWidgets.action(actions, "OS22_COPY_CODE", func() -> void:
		if not code.is_empty():
			DisplayServer.clipboard_set(code)
			_status.text = "OS22_CODE_COPIED")
	ProgressionWidgets.action(actions, "OS22_SHARE_CODE", func() -> void:
		if code.is_empty():
			return
		var text: String = tr("OS22_SHARE_TEXT") % code
		DisplayServer.clipboard_set(text)
		_status.text = "OS22_CODE_COPIED")
	ProgressionWidgets.action(card, "OS22_ADD_FRIEND", _set_tab.bind("add"), true)


func _tabs() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_body.add_child(row)
	_tab_chip(row, "friends", "OS22_TAB_FRIENDS")
	_tab_chip(row, "requests", "OS22_TAB_REQUESTS")
	_tab_chip(row, "leaderboard", "OS22_TAB_LEADERBOARD")
	_tab_chip(row, "privacy", "OS22_TAB_PRIVACY")


func _tab_chip(parent: Control, id: String, key: String) -> void:
	var chip := ArcadeButton.new()
	var label_text: String = tr(key)
	if id == "requests" and _pending_badge > 0:
		label_text = "%s (%d)" % [tr(key), _pending_badge]
	chip.text = label_text
	chip.custom_minimum_size = Vector2(0, 88)
	chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chip.primary = _tab == id
	chip.pressed.connect(_set_tab.bind(id))
	parent.add_child(chip)


func _set_tab(id: String) -> void:
	_tab = id
	_rebuild()


func _friends_tab() -> void:
	var sorts: Array[String] = ["online", "rp", "level", "alpha"]
	var sort_row := HBoxContainer.new()
	sort_row.add_theme_constant_override("separation", 8)
	_body.add_child(sort_row)
	for sort: String in sorts:
		var chip := ArcadeButton.new()
		chip.text = "OS22_SORT_%s" % sort.to_upper()
		chip.custom_minimum_size = Vector2(0, 72)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.primary = _sort == sort
		chip.pressed.connect(func() -> void:
			_sort = sort
			_rebuild())
		sort_row.add_child(chip)
	var generation: int = _generation
	var loading: Label = ProgressionWidgets.text(_body, "OS19_LOADING")
	var reply: OnlineHttp.Reply = await OnlineService.call_api(
		"/friends" + OnlineService.query({"sort": _sort}))
	if generation != _generation:
		return
	loading.queue_free()
	if not reply.ok() or not reply.data is Dictionary:
		ProgressionWidgets.text(_body, _error_key(reply.code))
		ProgressionWidgets.action(_body, "OS19_RETRY", _rebuild, true)
		return
	_pending_badge = int(reply.data.get("pending_incoming", 0))
	var items: Array = reply.data.get("items", [])
	ProgressionWidgets.text(_body, tr("OS22_FRIEND_COUNT") % int(reply.data.get("friend_count", items.size())),
		DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	if items.is_empty():
		ProgressionWidgets.text(_body, "OS22_EMPTY_FRIENDS")
		return
	for item: Variant in items:
		if item is Dictionary:
			_friend_card(item)


func _friend_card(item: Dictionary) -> void:
	var card: VBoxContainer = ProgressionWidgets.card(_body)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	ProgressionWidgets.avatar(row, str(item.get("avatar_id", item.get("avatarId", "avatar_default"))))
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(info)
	ProgressionWidgets.text(info, _name(item))
	var meta := HBoxContainer.new()
	meta.add_theme_constant_override("separation", 8)
	info.add_child(meta)
	var league: String = str(item.get("league", "bronze"))
	if not league.is_empty() and league != "<null>":
		var badge := RankedLeagueBadge.new()
		badge.league_id = league
		badge.custom_minimum_size = Vector2(36, 36)
		meta.add_child(badge)
		ProgressionWidgets.text(meta, "OS20_LEAGUE_%s" % league.to_upper(), DesignTokens.CAPTION)
	ProgressionWidgets.text(meta, tr("OS22_LEVEL") % int(item.get("level", 1)), DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	var presence: String = str(item.get("presence", "OFFLINE")).to_upper()
	var presence_color: Color = DesignTokens.PRIMARY if presence in ["ONLINE", "IN_GAME"] else DesignTokens.TEXT_SECONDARY
	ProgressionWidgets.text(info, "OS22_PRESENCE_%s" % presence, DesignTokens.CAPTION, presence_color)
	var rp: Variant = item.get("rating_points", item.get("ratingPoints", 0))
	if rp != null:
		ProgressionWidgets.text(info, tr("OS20_RP_VALUE") % int(rp), DesignTokens.CAPTION, DesignTokens.REWARD)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	card.add_child(actions)
	var id: String = str(item.get("id", ""))
	ProgressionWidgets.action(actions, "OS10_PUBLIC_PROFILE", func() -> void:
		_profile_id = id
		_set_tab("profile"))
	if not id.is_empty():
		ProgressionWidgets.action(actions, "OS10_REMOVE_FRIEND", _mutate.bind(
			"/friends/" + id.uri_encode(), HTTPClient.METHOD_DELETE, {}))
		ProgressionWidgets.action(actions, "OS10_BLOCK", _mutate.bind(
			"/friends/block", HTTPClient.METHOD_POST, {"playerId": id}))


func _add_tab() -> void:
	var field := LineEdit.new()
	field.placeholder_text = tr("OS22_SEARCH_PLACEHOLDER")
	field.max_length = 32
	field.custom_minimum_size = Vector2(0, 88)
	_body.add_child(field)
	ProgressionWidgets.action(_body, "OS10_SEARCH", func() -> void:
		_search(field.text.strip_edges()), true)


func _search(query: String) -> void:
	if query.length() < 3:
		_status.text = "OS22_SEARCH_TOO_SHORT"
		return
	var generation: int = _generation
	var loading: Label = ProgressionWidgets.text(_body, "OS19_LOADING")
	var reply: OnlineHttp.Reply = await OnlineService.call_api(
		"/friends/search" + OnlineService.query({"q": query}))
	if generation != _generation:
		return
	loading.queue_free()
	if not reply.ok() or not reply.data is Dictionary:
		ProgressionWidgets.text(_body, _error_key(reply.code))
		return
	var items: Array = reply.data.get("items", [])
	if items.is_empty() or reply.data.get("not_found", false):
		ProgressionWidgets.text(_body, "OS22_NOT_FOUND")
		return
	for item: Variant in items:
		if item is Dictionary:
			_search_result(item)


func _search_result(item: Dictionary) -> void:
	var card: VBoxContainer = ProgressionWidgets.card(_body)
	ProgressionWidgets.avatar(card, str(item.get("avatar_id", item.get("avatarId", "avatar_default"))))
	ProgressionWidgets.text(card, _name(item))
	var status: String = str(item.get("friendship_status", "NONE")).to_upper()
	ProgressionWidgets.text(card, "OS22_STATUS_%s" % status, DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	var code: String = str(item.get("public_code", item.get("publicCode", "")))
	if status == "NONE" and not code.is_empty():
		ProgressionWidgets.action(card, "OS10_ADD_FRIEND", _mutate.bind(
			"/friends/requests", HTTPClient.METHOD_POST, {"publicCode": code}), true)
	elif status == "PENDING_OUTGOING":
		ProgressionWidgets.text(card, "OS22_STATUS_PENDING_OUTGOING")
	elif status == "FRIENDS":
		ProgressionWidgets.action(card, "OS10_PUBLIC_PROFILE", func() -> void:
			_profile_id = str(item.get("id", ""))
			_set_tab("profile"))


func _requests_tab() -> void:
	var generation: int = _generation
	var incoming: VBoxContainer = ProgressionWidgets.card(_body, "OS10_INCOMING")
	var outgoing: VBoxContainer = ProgressionWidgets.card(_body, "OS10_OUTGOING")
	var in_reply: OnlineHttp.Reply = await OnlineService.call_api("/friends/requests/incoming")
	var out_reply: OnlineHttp.Reply = await OnlineService.call_api("/friends/requests/outgoing")
	if generation != _generation:
		return
	_fill_requests(incoming, in_reply, true)
	_fill_requests(outgoing, out_reply, false)
	if in_reply.ok() and in_reply.data is Dictionary and in_reply.data.get("items") is Array:
		_pending_badge = (in_reply.data["items"] as Array).size()


func _fill_requests(parent: VBoxContainer, reply: OnlineHttp.Reply, incoming: bool) -> void:
	if not reply.ok() or not reply.data is Dictionary or not reply.data.get("items") is Array:
		ProgressionWidgets.text(parent, _error_key(reply.code))
		return
	var items: Array = reply.data["items"]
	if items.is_empty():
		ProgressionWidgets.text(parent, "OS10_EMPTY")
		return
	for item: Variant in items:
		if not item is Dictionary:
			continue
		var row: VBoxContainer = ProgressionWidgets.card(parent)
		var player: Variant = item.get("player")
		if player is Dictionary:
			ProgressionWidgets.text(row, _name(player))
		var id: String = str(item.get("id", ""))
		if id.is_empty():
			continue
		var path: String = "/friends/requests/" + id.uri_encode()
		if incoming:
			ProgressionWidgets.action(row, "OS10_ACCEPT", _mutate.bind(path + "/accept", HTTPClient.METHOD_POST, {}))
			ProgressionWidgets.action(row, "OS10_DECLINE", _mutate.bind(path + "/decline", HTTPClient.METHOD_POST, {}))
		else:
			ProgressionWidgets.action(row, "OS10_CANCEL", _mutate.bind(path, HTTPClient.METHOD_DELETE, {}))


func _leaderboard_tab() -> void:
	ProgressionWidgets.text(_body, "OS22_FRIENDS_LEADERBOARD", DesignTokens.BODY)
	ProgressionWidgets.action(_body, "OS20_BOARD_RP", func() -> void:
		SceneRouter.competition_leaderboards())
	ProgressionWidgets.action(_body, "OS20_BOARD_SCORE", SceneRouter.competition_leaderboards)
	if OnlineService.enabled("FEATURE_ONLINE_DAILY_CHALLENGES"):
		ProgressionWidgets.action(_body, "OS21_DAILY_TITLE", SceneRouter.daily_dashboard)
	ProgressionWidgets.text(_body, "OS22_LEADERBOARD_HINT", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)


func _privacy_tab() -> void:
	var generation: int = _generation
	var loading: Label = ProgressionWidgets.text(_body, "OS19_LOADING")
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/social/privacy")
	if generation != _generation:
		return
	loading.queue_free()
	if not reply.ok() or not reply.data is Dictionary:
		ProgressionWidgets.text(_body, _error_key(reply.code))
		return
	var prefs: Dictionary = reply.data
	var allow_requests := _toggle("OS10_ALLOW_REQUESTS", bool(prefs.get("allow_friend_requests", true)))
	var show_online := _toggle("OS22_SHOW_ONLINE", bool(prefs.get("show_online_status", true)))
	var show_country := _toggle("OS22_SHOW_COUNTRY", bool(prefs.get("show_country", true)))
	var show_stats := _toggle("OS22_SHOW_STATS", bool(prefs.get("show_public_statistics", true)))
	ProgressionWidgets.action(_body, "PROG_SAVE_NAME", func() -> void:
		_mutate("/social/privacy", HTTPClient.METHOD_PATCH, {
			"allow_friend_requests": allow_requests.button_pressed,
			"show_online_status": show_online.button_pressed,
			"show_country": show_country.button_pressed,
			"show_public_statistics": show_stats.button_pressed,
		}), true)
	ProgressionWidgets.action(_body, "OS10_BLOCKED", _load_blocked)


func _load_blocked() -> void:
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/friends/blocked")
	if generation != _generation:
		return
	if not reply.ok() or not reply.data is Dictionary or not reply.data.get("items") is Array:
		ProgressionWidgets.text(_body, _error_key(reply.code))
		return
	var items: Array = reply.data["items"]
	if items.is_empty():
		ProgressionWidgets.text(_body, "OS10_EMPTY")
		return
	for item: Variant in items:
		if not item is Dictionary:
			continue
		var card: VBoxContainer = ProgressionWidgets.card(_body)
		ProgressionWidgets.text(card, _name(item))
		var id: String = str(item.get("id", ""))
		if not id.is_empty():
			ProgressionWidgets.action(card, "OS10_UNBLOCK", _mutate.bind(
				"/friends/block/" + id.uri_encode(), HTTPClient.METHOD_DELETE, {}))


func _profile_tab() -> void:
	if _profile_id.is_empty():
		ProgressionWidgets.text(_body, "OS22_NOT_FOUND")
		return
	var generation: int = _generation
	var loading: Label = ProgressionWidgets.text(_body, "OS19_LOADING")
	var reply: OnlineHttp.Reply = await OnlineService.call_api(
		"/players/" + _profile_id.uri_encode() + "/public-profile")
	if generation != _generation:
		return
	loading.queue_free()
	if not reply.ok() or not reply.data is Dictionary:
		ProgressionWidgets.text(_body, _error_key(reply.code))
		return
	var profile: Dictionary = reply.data
	var card: VBoxContainer = ProgressionWidgets.card(_body)
	ProgressionWidgets.avatar(card, str(profile.get("avatar_id", profile.get("avatarId", "avatar_default"))))
	ProgressionWidgets.text(card, _name(profile), DesignTokens.HEADING)
	ProgressionWidgets.text(card, tr("OS22_LEVEL") % int(profile.get("level", 1)))
	var league: String = str(profile.get("league", ""))
	if not league.is_empty() and league != "<null>":
		ProgressionWidgets.text(card, "OS20_LEAGUE_%s" % league.to_upper())
		ProgressionWidgets.text(card, tr("OS20_RP_VALUE") % int(profile.get("rating_points", 0)))
	if profile.get("ranked_games") != null:
		ProgressionWidgets.text(card, tr("OS22_RANKED_GAMES") % int(profile.get("ranked_games", 0)),
			DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	if profile.get("average_accuracy") != null:
		ProgressionWidgets.text(card, tr("OS22_ACCURACY") % (float(profile.get("average_accuracy", 0.0)) * 100.0),
			DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	var status: String = str(profile.get("friendship_status", "NONE")).to_upper()
	var code: String = str(profile.get("public_code", profile.get("publicCode", "")))
	var id: String = str(profile.get("id", ""))
	match status:
		"NONE":
			if not code.is_empty():
				ProgressionWidgets.action(card, "OS10_ADD_FRIEND", _mutate.bind(
					"/friends/requests", HTTPClient.METHOD_POST, {"publicCode": code}), true)
		"PENDING_INCOMING":
			ProgressionWidgets.text(card, "OS22_STATUS_PENDING_INCOMING")
		"PENDING_OUTGOING":
			ProgressionWidgets.text(card, "OS22_STATUS_PENDING_OUTGOING")
		"FRIENDS":
			if not id.is_empty():
				ProgressionWidgets.action(card, "OS10_REMOVE_FRIEND", _mutate.bind(
					"/friends/" + id.uri_encode(), HTTPClient.METHOD_DELETE, {}))
			if OnlineService.enabled("FEATURE_DUELS") and not code.is_empty():
				ProgressionWidgets.action(card, "OS23_CHALLENGE", _challenge.bind(code), true)
			elif not OnlineService.enabled("FEATURE_DUELS"):
				ProgressionWidgets.text(card, "OS22_DUELS_COMING", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	if not id.is_empty() and id != str(OnlineService.player.get("id", "")):
		ProgressionWidgets.action(card, "OS10_BLOCK", _mutate.bind(
			"/friends/block", HTTPClient.METHOD_POST, {"playerId": id}))
		ProgressionWidgets.action(card, "OS10_REPORT", _report.bind(id))


func _challenge(code: String) -> void:
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/duels/invite", HTTPClient.METHOD_POST, {
		"publicCode": code,
	})
	if generation != _generation:
		return
	if not reply.ok():
		_status.text = _error_key(reply.code)
		return
	SceneRouter.duels_dashboard()


func _report(id: String) -> void:
	var reason := LineEdit.new()
	reason.placeholder_text = tr("OS10_REPORT_DETAILS")
	reason.max_length = 300
	_body.add_child(reason)
	ProgressionWidgets.action(_body, "OS10_SEND_REPORT", func() -> void:
		if reason.text.strip_edges().is_empty():
			return
		_mutate("/players/" + id.uri_encode() + "/report", HTTPClient.METHOD_POST, {
			"category": "OTHER", "detail": reason.text.strip_edges(),
		}))


func _toggle(key: String, pressed: bool) -> CheckButton:
	var button := CheckButton.new()
	button.text = tr(key)
	button.button_pressed = pressed
	button.custom_minimum_size = Vector2(0, 72)
	_body.add_child(button)
	return button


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


func _error_key(code: String) -> String:
	match code:
		"OFFLINE", "NETWORK_ERROR": return "OS10_OFFLINE"
		"AUTH_REQUIRED", "UNAUTHORIZED": return "OS10_AUTH_REQUIRED"
		"FEATURE_DISABLED": return "OS19_FRIENDS_COMING"
		"SEARCH_TOO_SHORT": return "OS22_SEARCH_TOO_SHORT"
		"FRIEND_REQUEST_DAILY_LIMIT", "FRIEND_REQUEST_LIMIT": return "OS22_RATE_LIMITED"
		"FRIEND_REQUEST_COOLDOWN": return "OS22_REQUEST_COOLDOWN"
		_: return "OS10_REQUEST_FAILED"
