extends SafeScreen

@export var page: StringName = &"leaderboards"

const MODES: Array[String] = ["classic", "survival", "extreme"]
const PERIODS: Array[String] = ["all_time", "daily", "weekly", "monthly", "seasonal"]
const CATEGORIES: Array[String] = ["attention", "color", "direction", "logic", "memory", "reaction", "reflex", "shape"]

var _body: VBoxContainer
var _status: Label
var _scope: String = "global"
var _mode: String = "classic"
var _period: String = "all_time"
var _category: String = "attention"
var _duration: int = 1000
var _cursor: String
var _generation: int
var _boards: Dictionary = {}
var _board_time: Dictionary = {}
var _profile_code: String
var _seasons: Array = []
var _season_id: String


func _ready() -> void:
	super()
	button("ACTION_MENU", SceneRouter.menu)
	_status = label("", DesignTokens.CAPTION, DesignTokens.ACCENT)
	OnlineService.changed.connect(_update_status)
	_update_status()
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	content.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 20)
	scroll.add_child(_body)
	_open(page)


func _update_status() -> void:
	_status.text = OnlineService.status_key()
	if OnlineService.last_code == "ACCOUNT_CONFLICT":
		_status.text = "OS10_ACCOUNT_CONFLICT"


func _open(section: StringName) -> void:
	_generation += 1
	page = section
	for child: Node in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	var nav := HBoxContainer.new()
	_body.add_child(nav)
	if OnlineService.enabled("FEATURE_GLOBAL_LEADERBOARDS"):
		ProgressionWidgets.action(nav, "OS10_LEADERBOARDS", _open.bind(&"leaderboards"))
	if OnlineService.enabled("FEATURE_FRIENDS"):
		ProgressionWidgets.action(nav, "OS10_FRIENDS", _open.bind(&"friends"))
	if OnlineService.enabled("FEATURE_DUELS"):
		ProgressionWidgets.action(nav, "OS10_DUELS", _open.bind(&"duels"))
	ProgressionWidgets.action(nav, "OS10_ACCOUNT", _open.bind(&"account"))
	match section:
		&"leaderboards": _leaderboards()
		&"friends": _friends()
		&"requests": _requests()
		&"blocked": _blocked()
		&"duels": _duels()
		&"public_profile": _public_profile()
		&"ranked": _ranked()
		&"online_daily": _online_daily()
		_: _account()


func _account() -> void:
	ProgressionWidgets.text(_body, "OS10_ACCOUNT", DesignTokens.HEADING)
	if not OnlineService.enabled("FEATURE_ONLINE_AUTH"):
		ProgressionWidgets.action(_body, "OS10_REFRESH", _reconnect)
		return
	if OnlineService.player.is_empty():
		ProgressionWidgets.action(_body, "OS10_SIGN_IN", _sign_in, true)
		return
	ProgressionWidgets.text(_body, tr("OS10_PLAYER_CODE") % str(OnlineService.player.get("publicCode", "")))
	for provider: String in ["google.com", "apple.com"]:
		if OnlineService.provider_available(provider):
			ProgressionWidgets.action(_body, "OS10_LINK_GOOGLE" if provider == "google.com" else "OS10_LINK_APPLE", _link.bind(provider))
	var handle: LineEdit = _field("OS10_PUBLIC_NAME", 24)
	handle.text = str(OnlineService.player.get("displayName", ""))
	var region: LineEdit = _field("OS10_COUNTRY_CODE", 2)
	region.text = str(OnlineService.player.get("country", "")) if OnlineService.player.get("country") is String else ""
	var public_profile: CheckButton = _preference("OS10_PUBLIC_PROFILE", "publicProfile")
	var friend_requests: CheckButton = _preference("OS10_ALLOW_REQUESTS", "friendRequests")
	var duel_invites: CheckButton = _preference("OS10_ALLOW_DUELS", "duelInvites")
	ProgressionWidgets.action(_body, "PROG_SAVE_NAME", func() -> void:
		var country: String = region.text.strip_edges().to_upper()
		_mutate("/players/me", HTTPClient.METHOD_PATCH, {
			"displayName": handle.text.strip_edges(), "country": country if not country.is_empty() else null,
			"publicProfile": public_profile.button_pressed, "friendRequests": friend_requests.button_pressed,
			"duelInvites": duel_invites.button_pressed,
		}, true))
	if OnlineService.enabled("FEATURE_CLOUD_SYNC"):
		ProgressionWidgets.action(_body, "OS10_CLOUD_SYNC", _sync_cloud)
		ProgressionWidgets.action(_body, "OS10_APPLY_CLOUD", _apply_cloud)
	ProgressionWidgets.action(_body, "OS10_SIGN_OUT", _sign_out)
	ProgressionWidgets.action(_body, "OS10_EXPORT_ACCOUNT", _export_account)
	ProgressionWidgets.action(_body, "OS10_DELETE_ACCOUNT", _confirm_delete)


func _preference(key: String, property: String) -> CheckButton:
	var field := CheckButton.new()
	field.text = key
	field.button_pressed = OnlineService.player.get(property, false)
	field.custom_minimum_size.y = DesignTokens.TOUCH
	_body.add_child(field)
	return field


func _leaderboards() -> void:
	var scopes: Array[String] = ["global"]
	if OnlineService.enabled("FEATURE_COUNTRY_LEADERBOARDS"):
		scopes.append("country")
	if OnlineService.enabled("FEATURE_FRIENDS"):
		scopes.append("friends")
	_picker("OS10_SCOPE", scopes, "OS10_SCOPE_", _scope, _select_scope)
	_picker("GAME_MODES", MODES, "MODE_", _mode, _select_mode)
	if _mode == "category_master":
		_picker("SELECT_CATEGORY", CATEGORIES, "CATEGORY_", _category, _select_category)
	var periods: Array[String] = PERIODS.duplicate()
	if not OnlineService.enabled("FEATURE_SEASONS"):
		periods.erase("seasonal")
	_picker("OS10_PERIOD", periods, "OS10_PERIOD_", _period, _select_period)
	if _mode != "extreme":
		_selector()
	if _period == "seasonal":
		_season_controls()
	var actions := HBoxContainer.new()
	_body.add_child(actions)
	ProgressionWidgets.action(actions, "OS10_REFRESH", _open.bind(&"leaderboards"))
	if OnlineService.enabled("FEATURE_RANKED_PLAY"):
		ProgressionWidgets.action(actions, "OS10_RANKED", _open.bind(&"ranked"))
	if OnlineService.enabled("FEATURE_ONLINE_DAILY_CHALLENGES"):
		ProgressionWidgets.action(actions, "OS10_ONLINE_DAILY", _open.bind(&"online_daily"))
	if not _require_account():
		return
	var list := VBoxContainer.new()
	_body.add_child(list)
	var query: Dictionary = _partition()
	var cache_key: String = str(OnlineService.player.get("id", "")) + JSON.stringify(query)
	_cursor = ""
	if _boards.has(cache_key):
		_show_board(list, _boards[cache_key], false)
		ProgressionWidgets.text(list, tr("OS10_CACHED_AT") % _board_time[cache_key], DesignTokens.CAPTION)
	_load_board(list, query, cache_key, _generation)


func _load_board(list: VBoxContainer, query: Dictionary, cache_key: String,
		generation: int, cursor: String = "") -> void:
	var loading: Label = ProgressionWidgets.text(list, "OS10_LOADING")
	if not cursor.is_empty():
		query["cursor"] = cursor
	var path: String = "/leaderboards" + OnlineService.query(query)
	var reply: OnlineHttp.Reply = await OnlineService.call_api(path)
	if generation != _generation or not is_instance_valid(list):
		return
	loading.queue_free()
	if not reply.ok() or not reply.data is Dictionary or not reply.data.get("entries") is Array:
		ProgressionWidgets.text(list, _error_key(reply.code))
		return
	if cursor.is_empty():
		_boards[cache_key] = reply.data
		_board_time[cache_key] = Time.get_datetime_string_from_system(true)
		for child: Node in list.get_children():
			child.queue_free()
	_show_board(list, reply.data, cursor.is_empty())
	var next_cursor: String = str(reply.data.get("next_cursor", ""))
	if not next_cursor.is_empty() and next_cursor != "<null>":
		var load_more := ProgressionWidgets.action(list, "OS10_MORE", func() -> void:
			for child: Node in list.get_children():
				if child is Button and child.text == "OS10_MORE":
					child.queue_free()
			_load_board(list, query, cache_key, generation, next_cursor))
		load_more.name = "NextPage"
	if cursor.is_empty() and not OnlineService.player.is_empty():
		_load_my_rank(list, query, generation)


func _load_my_rank(list: VBoxContainer, query: Dictionary, generation: int) -> void:
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/leaderboards/me" + OnlineService.query(query))
	if generation == _generation and is_instance_valid(list) and reply.ok() and reply.data is Dictionary:
		var entries: Variant = reply.data.get("entries")
		var rank: Variant = entries[0] if entries is Array and not entries.is_empty() else null
		if rank is Dictionary and rank.has("score") and rank.has("rank"):
			var item: Label = ProgressionWidgets.text(list, tr("OS10_MY_RANK") % [str(rank["rank"]), str(rank["score"])])
			list.move_child(item, 0)


func _show_board(list: VBoxContainer, board: Dictionary, podium: bool) -> void:
	var entries: Array = board["entries"]
	if entries.is_empty():
		ProgressionWidgets.text(list, "OS10_EMPTY")
		return
	if podium:
		var top: VBoxContainer = ProgressionWidgets.card(list, "OS10_PODIUM")
		for index: int in mini(entries.size(), 3):
			if entries[index] is Dictionary:
				_board_row(top, entries[index])
	for index: int in range(3 if podium else 0, entries.size()):
		if entries[index] is Dictionary:
			_board_row(list, entries[index])


func _board_row(parent: VBoxContainer, entry: Dictionary) -> void:
	var card: VBoxContainer = ProgressionWidgets.card(parent)
	ProgressionWidgets.text(card, tr("OS10_RANK_ROW") % [str(entry.get("rank", "")),
		_display(entry.get("display_name")), str(entry.get("score", ""))])
	var code: String = str(entry.get("public_code", ""))
	if not code.is_empty():
		ProgressionWidgets.action(card, "OS10_PUBLIC_PROFILE", _inspect.bind(code))


func _partition() -> Dictionary:
	var result: Dictionary = {"scope": _scope, "mode_id": _mode,
		"duration_ms": 1000 if _mode == "extreme" else _duration, "period": _period,
		"ruleset_version": 1, "capability_partition": "one_handed", "assistance_partition": "standard"}
	if _period == "seasonal" and not _season_id.is_empty():
		result["season_id"] = _season_id
	return result


func _picker(title: String, values: Array[String], prefix: String, picked: String, callback: Callable) -> void:
	ProgressionWidgets.text(_body, title, DesignTokens.CAPTION)
	var choice := OptionButton.new()
	choice.custom_minimum_size.y = DesignTokens.TOUCH
	for value: String in values:
		choice.add_item(tr(prefix + value.to_upper()))
	choice.select(maxi(0, values.find(picked)))
	choice.item_selected.connect(func(index: int) -> void: callback.call(values[index]))
	_body.add_child(choice)


func _select_scope(value: String) -> void:
	_scope = value
	_open(page)


func _select_mode(value: String) -> void:
	_mode = value
	_open(page)


func _select_category(value: String) -> void:
	_category = value
	_open(page)


func _select_period(value: String) -> void:
	_period = value
	_open(page)


func _selector() -> void:
	var selector := DurationSelector.new()
	selector.selected_ms = _duration
	selector.duration_changed.connect(func(value: int) -> void:
		_duration = value
		if page == &"leaderboards":
			_open(page))
	_body.add_child(selector)


func _friends() -> void:
	if not _require_account():
		return
	var field: LineEdit = _field("OS10_PLAYER_CODE_FIELD", 32)
	ProgressionWidgets.action(_body, "OS10_SEARCH", _search.bind(field))
	ProgressionWidgets.action(_body, "OS10_FRIEND_REQUESTS", _open.bind(&"requests"))
	ProgressionWidgets.action(_body, "OS10_BLOCKED", _open.bind(&"blocked"))
	_list("/friends", _friend_row)


func _friend_row(row: VBoxContainer, item: Dictionary) -> void:
	var id: String = str(item.get("id", ""))
	var code: String = str(item.get("publicCode", ""))
	var title := HBoxContainer.new()
	row.add_child(title)
	ProgressionWidgets.avatar(title, str(item.get("avatarId", "avatar_default")))
	ProgressionWidgets.text(title, _display(item.get("displayName")))
	if not code.is_empty():
		ProgressionWidgets.action(row, "OS10_PUBLIC_PROFILE", _inspect.bind(code))
		if OnlineService.enabled("FEATURE_DUELS"):
			ProgressionWidgets.action(row, "OS10_CHALLENGE", _duel_setup.bind(code))
	if not id.is_empty():
		ProgressionWidgets.action(row, "OS10_REMOVE_FRIEND", _mutate.bind("/friends/" + id.uri_encode(), HTTPClient.METHOD_DELETE, {}))
		ProgressionWidgets.action(row, "OS10_BLOCK", _mutate.bind("/players/" + id.uri_encode() + "/block", HTTPClient.METHOD_POST, {}))


func _search(field: LineEdit) -> void:
	var code: String = field.text.strip_edges()
	if not code.is_empty():
		_inspect(code)


func _inspect(code: String) -> void:
	_profile_code = code
	_open(&"public_profile")


func _public_profile() -> void:
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/players/" + _profile_code.uri_encode(),
		HTTPClient.METHOD_GET, {}, not OnlineService.player.is_empty())
	if generation != _generation:
		return
	if not reply.ok() or not reply.data is Dictionary:
		ProgressionWidgets.text(_body, _error_key(reply.code))
		return
	var profile: Dictionary = reply.data
	var card: VBoxContainer = ProgressionWidgets.card(_body)
	ProgressionWidgets.avatar(card, str(profile.get("avatarId", "avatar_default")))
	ProgressionWidgets.text(card, _display(profile.get("displayName")))
	ProgressionWidgets.text(card, tr("OS10_PLAYER_CODE") % _profile_code)
	if not OnlineService.player.is_empty() and OnlineService.enabled("FEATURE_FRIENDS"):
		ProgressionWidgets.action(card, "OS10_ADD_FRIEND",
			_mutate.bind("/friends/requests", HTTPClient.METHOD_POST, {"publicCode": _profile_code}))
		var id: String = str(profile.get("id", ""))
		if not id.is_empty() and id != OnlineService.player.get("id"):
			ProgressionWidgets.action(card, "OS10_BLOCK", _mutate.bind("/players/" + id.uri_encode() + "/block", HTTPClient.METHOD_POST, {}))
			ProgressionWidgets.action(card, "OS10_REPORT", _report_setup.bind(id))


func _report_setup(id: String) -> void:
	var reason: LineEdit = _field("OS10_REPORT_DETAILS", 300)
	ProgressionWidgets.action(_body, "OS10_SEND_REPORT", func() -> void:
		if not reason.text.strip_edges().is_empty():
			_mutate("/players/" + id.uri_encode() + "/report", HTTPClient.METHOD_POST,
				{"reason": "OTHER", "details": reason.text.strip_edges()}))


func _requests() -> void:
	if not _require_account():
		return
	var incoming: VBoxContainer = ProgressionWidgets.card(_body, "OS10_INCOMING")
	var outgoing: VBoxContainer = ProgressionWidgets.card(_body, "OS10_OUTGOING")
	_list("/friends/requests/incoming", _request_row.bind(true), incoming)
	_list("/friends/requests/outgoing", _request_row.bind(false), outgoing)


func _request_row(row: VBoxContainer, item: Dictionary, incoming: bool) -> void:
	var player: Variant = item.get("player")
	if player is Dictionary:
		ProgressionWidgets.text(row, _display(player.get("displayName")))
	var id: String = str(item.get("id", ""))
	if id.is_empty():
		return
	var path: String = "/friends/requests/" + id.uri_encode()
	if incoming:
		ProgressionWidgets.action(row, "OS10_ACCEPT", _mutate.bind(path + "/accept", HTTPClient.METHOD_POST, {}))
		ProgressionWidgets.action(row, "OS10_DECLINE", _mutate.bind(path + "/decline", HTTPClient.METHOD_POST, {}))
	else:
		ProgressionWidgets.action(row, "OS10_CANCEL", _mutate.bind(path, HTTPClient.METHOD_DELETE, {}))


func _blocked() -> void:
	if _require_account():
		_list("/players/me/blocks", _blocked_row)


func _blocked_row(row: VBoxContainer, item: Dictionary) -> void:
	var id: String = str(item.get("id", ""))
	ProgressionWidgets.text(row, _display(item.get("displayName")))
	if not id.is_empty():
		ProgressionWidgets.action(row, "OS10_UNBLOCK", _mutate.bind("/players/" + id.uri_encode() + "/block", HTTPClient.METHOD_DELETE, {}))


func _duels() -> void:
	if _require_account():
		_list("/duels", _duel_row)


func _duel_setup(code: String) -> void:
	_generation += 1
	for child: Node in _body.get_children():
		child.queue_free()
	ProgressionWidgets.text(_body, "OS10_CHALLENGE", DesignTokens.HEADING)
	_selector()
	ProgressionWidgets.action(_body, "OS10_SEND_CHALLENGE", func() -> void:
		_mutate("/duels", HTTPClient.METHOD_POST, {
			"publicCode": code, "durationMs": _duration, "capability": "one_handed",
		}, false, &"duels"))
	ProgressionWidgets.action(_body, "OS10_CANCEL", _open.bind(&"friends"))


func _duel_row(row: VBoxContainer, item: Dictionary) -> void:
	var id: String = str(item.get("id", ""))
	var opponent: Variant = item.get("opponent")
	if opponent is Dictionary:
		ProgressionWidgets.text(row, _display(opponent.get("displayName")))
	var duel_state: String = str(item.get("state", "")).to_upper()
	var state_key: String = "OS10_DUEL_" + duel_state
	var state_text: String = tr(state_key)
	ProgressionWidgets.text(row, state_text if state_text != state_key else tr("OS10_DUEL_UNAVAILABLE"))
	ProgressionWidgets.text(row, tr("ROUND_DURATION") % tr(RoundDuration.label_key(int(item.get("durationMs", 1000)))))
	if id.is_empty():
		return
	var path: String = "/duels/" + id.uri_encode()
	match duel_state:
		"INVITED", "PENDING":
			if item.get("incoming", false):
				ProgressionWidgets.action(row, "OS10_ACCEPT", _mutate.bind(path + "/accept", HTTPClient.METHOD_POST, {}))
				ProgressionWidgets.action(row, "OS10_DECLINE", _mutate.bind(path + "/decline", HTTPClient.METHOD_POST, {}))
			else:
				ProgressionWidgets.action(row, "OS10_CANCEL", _mutate.bind(path + "/cancel", HTTPClient.METHOD_POST, {}))
		"ACCEPTED", "IN_PROGRESS":
			ProgressionWidgets.action(row, "OS10_START_DUEL", _start_ticket.bind(path + "/start", {}))
		"COMPLETED":
			ProgressionWidgets.action(row, "OS10_RESULT", _duel_result.bind(path, item))


func _duel_result(path: String, item: Dictionary) -> void:
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api(path + "/result")
	if generation != _generation:
		return
	if not reply.ok() or not reply.data is Dictionary:
		_status.text = _error_key(reply.code)
		return
	var result: Dictionary = reply.data
	var own_value: Variant = result.get("ownScore", item.get("ownScore"))
	var other_value: Variant = result.get("opponentScore", item.get("opponentScore"))
	if not (own_value is int or own_value is float) or not (other_value is int or other_value is float):
		_status.text = "OS10_DUEL_UNAVAILABLE"
		return
	var own: int = int(own_value)
	var other: int = int(other_value)
	var card: VBoxContainer = ProgressionWidgets.card(_body, "OS10_RESULT")
	ProgressionWidgets.text(card, tr("OS10_DUEL_SCORE") % [own, other])
	ProgressionWidgets.text(card, "OS10_DRAW" if own == other else ("OS10_WON" if own > other else "OS10_LOST"))
	var opponent: Variant = item.get("opponent")
	if opponent is Dictionary and opponent.get("publicCode") is String:
		ProgressionWidgets.action(card, "OS10_REMATCH", _duel_setup.bind(opponent["publicCode"]))


func _ranked() -> void:
	if not _require_account():
		return
	ProgressionWidgets.text(_body, "OS10_RANKED_RULES")
	_picker("GAME_MODES", ["classic", "survival", "extreme"], "MODE_", _mode, _select_mode)
	if _mode != "extreme":
		_selector()
	ProgressionWidgets.action(_body, "OS10_RANKED", _ranked_start, true)


func _ranked_start() -> void:
	var payload: Dictionary = _partition()
	payload.erase("scope")
	payload.erase("period")
	payload.erase("season_id")
	payload["client_version"] = str(ProjectSettings.get_setting("application/config/version", "1.0"))
	_start_ticket("/competitive-runs/start", payload)


func _start_ticket(path: String, payload: Dictionary) -> void:
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api(path, HTTPClient.METHOD_POST, payload)
	if generation != _generation:
		return
	if not reply.ok() or not reply.data is Dictionary:
		_status.text = _error_key(reply.code)
		ProgressionWidgets.action(_body, "OS10_LOCAL_PLAY", func() -> void: SceneRouter.play())
		return
	if not SceneRouter.ranked(reply.data):
		_status.text = "OS10_TICKET_INVALID"


func _list(path: String, render: Callable, target: VBoxContainer = null) -> void:
	var container: VBoxContainer = target if target != null else _body
	var generation: int = _generation
	var pending: Label = ProgressionWidgets.text(container, "OS10_LOADING")
	var reply: OnlineHttp.Reply = await OnlineService.call_api(path)
	if generation != _generation or not is_instance_valid(container):
		return
	pending.queue_free()
	if not reply.ok() or not reply.data is Dictionary or not reply.data.get("items") is Array:
		ProgressionWidgets.text(container, _error_key(reply.code))
		return
	if reply.data["items"].is_empty():
		ProgressionWidgets.text(container, "OS10_EMPTY")
		return
	for entry: Variant in reply.data["items"]:
		if entry is Dictionary:
			render.call(ProgressionWidgets.card(container), entry)


func _mutate(path: String, method: HTTPClient.Method, payload: Dictionary,
		update_player: bool = false, destination: StringName = &"") -> void:
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api(path, method, payload)
	if generation != _generation:
		return
	if not reply.ok():
		_status.text = _error_key(reply.code)
		return
	if update_player and reply.data is Dictionary:
		OnlineService.player = reply.data
	_open(page if destination.is_empty() else destination)


func _field(placeholder: String, max_length: int) -> LineEdit:
	var field := LineEdit.new()
	field.placeholder_text = placeholder
	field.max_length = max_length
	field.custom_minimum_size.y = DesignTokens.TOUCH
	_body.add_child(field)
	return field


func _display(value: Variant) -> String:
	return value if value is String and not value.is_empty() else tr("OS10_ANONYMOUS")


func _require_account() -> bool:
	if not OnlineService.player.is_empty():
		return true
	ProgressionWidgets.text(_body, "OS10_AUTH_REQUIRED")
	ProgressionWidgets.action(_body, "OS10_ACCOUNT", _open.bind(&"account"))
	return false


func _reconnect() -> void:
	var generation: int = _generation
	await OnlineService.discover()
	if generation == _generation:
		_open(page)


func _sign_in() -> void:
	var generation: int = _generation
	if await OnlineService.sign_in() and generation == _generation:
		_open(page)


func _sign_out() -> void:
	OnlineService.sign_out()
	_open(&"account")


func _link(provider: String) -> void:
	var generation: int = _generation
	if await OnlineService.link(provider) and generation == _generation:
		_open(page)


func _export_account() -> void:
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/players/me/export", HTTPClient.METHOD_POST)
	if generation != _generation:
		return
	if reply.ok() and reply.data is Dictionary:
		var selection := TextEdit.new()
		selection.editable = false
		selection.custom_minimum_size.y = 300
		selection.text = JSON.stringify(reply.data, "  ")
		_body.add_child(selection)
	else:
		_status.text = _error_key(reply.code)


func _confirm_delete() -> void:
	var confirmation: VBoxContainer = ProgressionWidgets.card(_body, "OS10_CONFIRM_DELETE")
	var confirm: Button = ProgressionWidgets.action(confirmation, "OS10_DELETE_ACCOUNT", _delete_account)
	ProgressionWidgets.action(confirmation, "OS10_CANCEL", confirmation.queue_free)
	confirm.grab_focus()


func _delete_account() -> void:
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/players/me", HTTPClient.METHOD_DELETE)
	if generation != _generation:
		return
	if reply.ok():
		_sign_out()
	else:
		_status.text = _error_key(reply.code)


static func _error_key(code: String) -> String:
	match code:
		"OFFLINE", "NETWORK_ERROR": return "OS10_OFFLINE"
		"AUTH_REQUIRED", "UNAUTHORIZED": return "OS10_AUTH_REQUIRED"
		"FEATURE_DISABLED": return "OS10_DISABLED"
		"ACCOUNT_CONFLICT": return "OS10_ACCOUNT_CONFLICT"
		"SYNC_REVISION_CONFLICT": return "OS10_SYNC_CONFLICT"
	return "OS10_REQUEST_FAILED"


func _online_daily() -> void:
	if not _require_account():
		return
	ProgressionWidgets.text(_body, "OS10_ONLINE_DAILY", DesignTokens.HEADING)
	_selector()
	ProgressionWidgets.action(_body, "OS10_RANKED", _daily_start, true)


func _daily_start() -> void:
	var generation: int = _generation
	var selected: int = _duration
	var daily: OnlineHttp.Reply = await OnlineService.call_api("/challenges/daily" + OnlineService.query({"duration_ms": selected}))
	if generation != _generation or selected != _duration:
		return
	if not daily.ok() or not daily.data is Dictionary or not daily.data.get("challenge_id") is String:
		_status.text = _error_key(daily.code)
		return
	_start_ticket("/competitive-runs/start", {"mode_id": "daily", "challenge_id": daily.data["challenge_id"],
		"duration_ms": selected, "ruleset_version": 1, "client_version": "1.0",
		"capability_partition": "one_handed", "assistance_partition": "standard"})


func _season_controls() -> void:
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/seasons")
	if generation != _generation or not reply.ok() or not reply.data is Array:
		return
	var choice := OptionButton.new()
	choice.custom_minimum_size.y = DesignTokens.TOUCH
	choice.add_item(tr("OS10_CURRENT_SEASON"))
	var ids: Array[String] = [""]
	for season: Variant in reply.data:
		if not season is Dictionary or not season.get("id") is String:
			continue
		ids.append(season["id"])
		choice.add_item(str(season.get("name", season.get("startsAt", ""))))
	choice.select(maxi(0, ids.find(_season_id)))
	choice.item_selected.connect(func(index: int) -> void:
		_season_id = ids[index]
		_open(page))
	_body.add_child(choice)
	_body.move_child(choice, 1)


func _sync_cloud() -> void:
	var generation: int = _generation
	var code: String = await OnlineService.sync_cloud()
	if generation == _generation:
		_status.text = "OS10_SYNCED" if code.is_empty() else _error_key(code)


func _apply_cloud() -> void:
	_status.text = "OS10_SYNCED" if OnlineService.apply_cloud_preferences() else "OS10_EMPTY"
