extends SafeScreen

## Friends (OS-45 redesign): compact neon profile card with code copy/share, one username-or-code search,
## icon tabs with a pending badge and horizontal player cards. Secondary actions (profile, remove, block,
## report) live in a per-card overflow sheet. All data comes from the friends/social API; nothing is invented.

const T = preload("res://ui/design_system/arena_premium_theme.gd")
const ICONS: String = "res://assets/friends/"
const PAD: float = 16.0
const GAP: float = 10.0
## [id, label key, icon]
const TABS: Array = [
	["friends", "OS22_TAB_FRIENDS", "fr_tab_friends"],
	["requests", "OS22_TAB_REQUESTS", "fr_tab_requests"],
	["leaderboard", "OS45_TAB_RANKING", "fr_tab_ranking"],
	["privacy", "OS22_TAB_PRIVACY", "fr_tab_privacy"],
]
const SORTS: Array[String] = ["online", "rp", "level", "alpha"]
const SEEN_PRESENCE: Array[String] = ["ONLINE", "IN_GAME", "OFFLINE"]

var _body: VBoxContainer
var _status: Label
var _results: VBoxContainer
var _state: VBoxContainer
var _field: LineEdit
var _tab: String = "friends"
var _sort: String = "online"
var _requests_dir: String = "incoming"
var _generation: int
var _profile_id: String
var _pending_badge: int = 0
var _query: String = ""
var _signed_in: bool
var _title: Label
var _subtitle: Label


func _ready() -> void:
	super()
	NotificationService.maybe_prompt.call_deferred(&"social", self) # OS-40 permission explainer moment
	GameModesKit.neon_background(self)
	var page := MarginContainer.new()
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var side: int = maxi(0, T.px(PAD) - INSET)
	page.add_theme_constant_override("margin_left", side)
	page.add_theme_constant_override("margin_right", side)
	content.add_child(page)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", T.px(8))
	page.add_child(column)
	column.add_child(_header())
	# Feedback only (errors, "copied"): hidden while empty, no "Signed in" line.
	_status = T.label(self, "", 13.0, T.GM_ERROR, 0.6)
	_status.name = "Status"
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.visible = false
	column.add_child(_status)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	column.add_child(scroll)
	_body = VBoxContainer.new()
	_body.name = "FriendsBody"
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", T.px(GAP))
	scroll.add_child(_body)
	_signed_in = not OnlineService.player.is_empty()
	OnlineService.changed.connect(_online_changed)
	_rebuild()


func _notification(what: int) -> void:
	# OS-44: returning to the app shows requests that arrived meanwhile; a typed search is re-run, not lost.
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and is_node_ready() and _profile_id.is_empty() \
			and _tab in ["friends", "requests"]:
		_rebuild()


func _online_changed() -> void:
	var now: bool = not OnlineService.player.is_empty()
	if now != _signed_in:
		_signed_in = now
		_rebuild()


# --- Frame -----------------------------------------------------------------------------------------------

func _header() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "PageHeader"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(10))
	row.add_child(GameModesKit.back_button(_back, "ACTION_BACK"))
	var glyph: TextureRect = _icon("fr_tab_friends", 30, T.GM_MINT_LIGHT)
	glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(glyph)
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_theme_constant_override("separation", 0)
	row.add_child(lines)
	_title = T.label(self, "OS22_FRIENDS_TITLE", 24.0, T.GM_TEXT, 1.0)
	_title.name = "Title"
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lines.add_child(_title)
	_subtitle = T.label(self, "OS45_FRIENDS_SUBTITLE", 11.5, T.GM_TEXT_SECONDARY)
	_subtitle.name = "Subtitle"
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lines.add_child(_subtitle)
	return row


func _back() -> void:
	if not _profile_id.is_empty():
		_profile_id = ""
		_rebuild()
		return
	SceneRouter.competition()


func _rebuild() -> void:
	_generation += 1
	_clear(_body)
	_set_status("")
	_results = null
	_field = null
	_title.text = "OS22_FRIENDS_TITLE" if _profile_id.is_empty() else "OS10_PUBLIC_PROFILE"
	_subtitle.visible = _profile_id.is_empty()
	if not OnlineService.enabled("FEATURE_FRIENDS"):
		_notice(_body, "OS19_FRIENDS_COMING", "", Callable())
		return
	if OnlineService.player.is_empty():
		_notice(_body, "OS10_AUTH_REQUIRED", "OS10_SIGN_IN", _sign_in)
		return
	_state = VBoxContainer.new()
	_state.name = "State"
	_state.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_state.add_theme_constant_override("separation", T.px(8))
	if not _profile_id.is_empty():
		_body.add_child(_state)
		_profile_view()
		return
	_body.add_child(_profile_card())
	_body.add_child(_search_bar())
	_body.add_child(_tabs())
	_results = VBoxContainer.new()
	_results.name = "SearchResults"
	_results.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_results.add_theme_constant_override("separation", T.px(8))
	_body.add_child(_results)
	_body.add_child(_state)
	if _query.length() >= 3:
		_search(_query)
	match _tab:
		"requests": _requests_tab()
		"leaderboard": _ranking_tab()
		"privacy": _privacy_tab()
		_: _friends_tab()


# --- Profile card, search and tabs ---------------------------------------------------------------------

func _profile_card() -> GradientCard:
	var me: Dictionary = OnlineService.player
	var card := GradientCard.new(T.gm_card(T.GM_CYAN, T.GM_NEON_PURPLE, 0.18, 20.0), Vector4(10, 10, 10, 10))
	card.name = "ProfileCard"
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(8))
	card.content.add_child(row)
	row.add_child(AiBattleUi.avatar(ProgressionDashboardView.avatar_texture(
		str(me.get("avatarId", me.get("avatar_id", "")))), 48, T.GM_NEON_PURPLE))
	var who := VBoxContainer.new()
	who.mouse_filter = Control.MOUSE_FILTER_IGNORE
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.alignment = BoxContainer.ALIGNMENT_CENTER
	who.add_theme_constant_override("separation", 0)
	row.add_child(who)
	var handle: String = PlayerIdentity.handle(me)
	var own_name: Label = T.label(card, handle if not handle.is_empty() else PlayerIdentity.display_name(me), 15.0, T.GM_TEXT, 1.0)
	own_name.name = "OwnName"
	own_name.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	own_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	who.add_child(own_name)
	who.add_child(T.label(card, "OS45_YOUR_PROFILE", 11.5, T.GM_TEXT_SECONDARY))
	var divider := ColorRect.new()
	divider.color = Color(T.GM_BORDER, 0.9)
	divider.custom_minimum_size = Vector2(maxi(2, T.px(0.8)), T.px(40))
	divider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(divider)
	var code: String = PlayerIdentity.clean(me.get("publicCode", me.get("public_code")))
	var code_column := VBoxContainer.new()
	code_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	code_column.add_theme_constant_override("separation", T.px(2))
	row.add_child(code_column)
	var caption_row := HBoxContainer.new()
	caption_row.add_theme_constant_override("separation", T.px(4))
	code_column.add_child(caption_row)
	caption_row.add_child(T.label(card, "OS45_FRIEND_CODE", 11.5, T.GM_CYAN, 0.6))
	var info: Button = _icon_button("CodeInfo", "fr_info", "OS45_FRIEND_CODE_INFO", 15, T.GM_TEXT_SECONDARY, _code_info)
	info.custom_minimum_size = Vector2.ONE * T.px(18)
	caption_row.add_child(info)
	var code_row := HBoxContainer.new()
	code_row.add_theme_constant_override("separation", T.px(6))
	code_column.add_child(code_row)
	var box := PanelContainer.new()
	box.name = "CodeBox"
	box.add_theme_stylebox_override("panel", _pill_style(T.GM_CYAN, 0.12, 10.0, Vector2(8, 2)))
	code_row.add_child(box)
	var box_row := HBoxContainer.new()
	box_row.add_theme_constant_override("separation", T.px(4))
	box.add_child(box_row)
	var code_label: Label = T.label(card, code if not code.is_empty() else "—", 15.0, T.GM_MINT_LIGHT, 1.0)
	code_label.name = "Code"
	code_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	code_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ArcadeTypography.use_tabular(code_label)
	box_row.add_child(code_label)
	box_row.add_child(_icon_button("CopyCode", "fr_copy", "OS22_COPY_CODE", 16, T.GM_TEXT, func() -> void:
		if not code.is_empty():
			DisplayServer.clipboard_set(code)
			_set_status("OS22_CODE_COPIED", true)))
	var share_code := func() -> void:
		if code.is_empty():
			return
		# Native share sheet; copies only the code when sharing is unavailable.
		if not ShareService.share_friend_code(code):
			DisplayServer.clipboard_set(code)
			_set_status("OS22_CODE_COPIED", true)
	code_row.add_child(_icon_button("ShareCode", "fr_share", "OS22_SHARE_CODE", 18, T.GM_MINT_LIGHT, share_code, true))
	return card


func _code_info() -> void:
	var dialog := SettingsDialog.new("OS45_FRIEND_CODE")
	dialog.message("OS45_FRIEND_CODE_INFO")
	dialog.button("OS45_GOT_IT", true, dialog.close)
	add_child(dialog)


func _search_bar() -> PanelContainer:
	var frame := PanelContainer.new()
	frame.name = "SearchBar"
	var style := _pill_style(T.GM_CYAN, 0.0, 24.0, Vector2(14, 2))
	style.bg_color = Color(T.GM_SURFACE, 0.92)
	style.border_color = Color(T.GM_CYAN, 0.75)
	style.shadow_color = Color(T.GM_NEON_PURPLE, 0.3)
	style.shadow_size = T.px(4)
	frame.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", T.px(8))
	frame.add_child(row)
	_field = LineEdit.new()
	_field.name = "SearchField"
	_field.placeholder_text = tr("OS22_SEARCH_PLACEHOLDER")
	_field.max_length = 120 # room for a pasted share message that contains the code
	_field.text = _query
	_field.clear_button_enabled = true
	_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_field.custom_minimum_size.y = T.px(44)
	_field.accessibility_name = tr("OS22_SEARCH_PLACEHOLDER")
	for state: StringName in [&"normal", &"focus", &"read_only"]:
		_field.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	_field.add_theme_font_size_override("font_size", T.px(14))
	_field.add_theme_color_override("font_color", T.GM_TEXT)
	_field.add_theme_color_override("font_placeholder_color", T.GM_TEXT_SECONDARY)
	_field.add_theme_color_override("caret_color", T.GM_MINT)
	_field.text_submitted.connect(func(_text: String) -> void: _run_search())
	_field.text_changed.connect(func(text: String) -> void:
		if text.strip_edges().is_empty() and not _query.is_empty():
			_query = ""
			_clear(_results))
	row.add_child(_icon_button("SearchGo", "fr_search", "OS10_SEARCH", 20, T.GM_CYAN, _run_search))
	row.add_child(_field)
	return frame


func _tabs() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "Tabs"
	row.add_theme_constant_override("separation", T.px(6))
	for tab: Array in TABS:
		var on: bool = tab[0] == _tab
		var button := Button.new()
		button.name = "Tab_" + tab[0]
		button.text = tr(tab[1])
		button.icon = _texture(tab[2])
		button.expand_icon = false
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		button.add_theme_constant_override("icon_max_width", T.px(22))
		button.toggle_mode = true
		button.set_pressed_no_signal(on)
		button.focus_mode = Control.FOCUS_ALL
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = T.px(58)
		button.clip_text = true
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.add_theme_font_override("font", T.font(self, 0.8))
		button.add_theme_font_size_override("font_size", T.px(12))
		var accent: Color = T.GM_MINT if on else T.GM_BORDER
		var box := _pill_style(accent, 0.16 if on else 0.0, 14.0, Vector2(4, 6))
		box.bg_color = Color(T.GM_MINT, 0.16) if on else Color(T.GM_SURFACE, 0.85)
		if on:
			box.shadow_color = Color(T.GM_MINT, 0.35)
			box.shadow_size = T.px(4)
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus"]:
			button.add_theme_stylebox_override(state, box)
		var ink: Color = T.GM_MINT_LIGHT if on else T.GM_TEXT_SECONDARY
		for state: String in ["", "_hover", "_pressed", "_hover_pressed", "_focus"]:
			button.add_theme_color_override("font%s_color" % state, ink)
			button.add_theme_color_override("icon%s_color" % (state if not state.is_empty() else "_normal"), ink)
		button.pressed.connect(_set_tab.bind(tab[0]))
		if tab[0] == "requests" and _pending_badge > 0:
			button.add_child(_badge(_pending_badge))
		row.add_child(button)
	return row


func _badge(count: int) -> PanelContainer:
	var badge := PanelContainer.new()
	badge.name = "PendingBadge"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = T.GM_ERROR
	style.set_corner_radius_all(T.px(10))
	style.content_margin_left = T.px(5)
	style.content_margin_right = T.px(5)
	badge.add_theme_stylebox_override("panel", style)
	var text: Label = T.label(badge, str(mini(count, 99)), 11.0, Color.WHITE, 1.0)
	text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.add_child(text)
	badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	badge.position = Vector2(-T.px(22), T.px(3))
	badge.accessibility_name = tr("OS45_PENDING_COUNT") % count
	return badge


func _set_tab(id: String) -> void:
	_tab = id
	_rebuild()


# --- Search ----------------------------------------------------------------------------------------------

func _run_search() -> void:
	if _field == null:
		return
	_query = _field.text.strip_edges()
	_search(_query)


func _search(query: String) -> void:
	if _results == null:
		return
	_clear(_results)
	if query.is_empty():
		return
	if query.length() < 3:
		_set_status("OS22_SEARCH_TOO_SHORT")
		return
	_set_status("")
	var generation: int = _generation
	var section: VBoxContainer = _section(_results, "fr_search", "OS45_SEARCH_RESULTS")
	var loading: Label = _loading(section)
	var reply: OnlineHttp.Reply = await OnlineService.call_api(
		"/friends/search" + OnlineService.query({"q": query}))
	if generation != _generation or not is_instance_valid(section):
		return
	loading.queue_free()
	if not reply.ok() or not reply.data is Dictionary:
		_inline(section, _error_key(reply.code))
		return
	if reply.data.get("self", false):
		_inline(section, "OS44_SEARCH_SELF")
		return
	var items: Array = reply.data.get("items", []) if reply.data.get("items") is Array else []
	if items.is_empty() or reply.data.get("not_found", false):
		_inline(section, "OS22_NOT_FOUND")
		_inline(section, "OS44_SEARCH_HINT", T.GM_TEXT_SECONDARY)
		return
	for item: Variant in items:
		if item is Dictionary:
			_player_card(section, item, "search")


# --- Tabs ------------------------------------------------------------------------------------------------

func _friends_tab() -> void:
	var generation: int = _generation
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", T.px(6))
	_state.add_child(head)
	head.add_child(_icon("fr_tab_friends", 20, T.GM_CYAN))
	var title: Label = T.label(_state, "OS45_MY_FRIENDS", 16.0, T.GM_TEXT, 1.0)
	head.add_child(title)
	var count: Label = T.label(_state, "", 14.0, T.GM_TEXT_SECONDARY)
	count.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(count)
	head.add_child(_sort_picker())
	var loading: Label = _loading(_state)
	var reply: OnlineHttp.Reply = await OnlineService.call_api(
		"/friends" + OnlineService.query({"sort": _sort}))
	if generation != _generation:
		return
	loading.queue_free()
	if not reply.ok() or not reply.data is Dictionary:
		_notice(_state, _error_key(reply.code), "OS19_RETRY", _rebuild)
		return
	var items: Array = reply.data.get("items", []) if reply.data.get("items") is Array else []
	count.text = "(%d)" % int(reply.data.get("friend_count", items.size()))
	_update_badge(int(reply.data.get("pending_incoming", 0)))
	if items.is_empty():
		_empty(_state, "fr_tab_friends", "OS22_EMPTY_FRIENDS", "OS45_EMPTY_FRIENDS_HINT")
		return
	for item: Variant in items:
		if item is Dictionary:
			_player_card(_state, item, "friend")


func _sort_picker() -> OptionButton:
	var picker := OptionButton.new()
	picker.name = "SortPicker"
	picker.focus_mode = Control.FOCUS_ALL
	picker.custom_minimum_size.y = T.px(34)
	picker.add_theme_font_size_override("font_size", T.px(12))
	picker.add_theme_color_override("font_color", T.GM_TEXT)
	var style := _pill_style(T.GM_BORDER, 0.0, 10.0, Vector2(10, 2))
	style.bg_color = Color(T.GM_SURFACE, 0.9)
	style.content_margin_right = T.px(28) # room for the dropdown arrow
	for state: StringName in [&"normal", &"hover", &"pressed", &"focus"]:
		picker.add_theme_stylebox_override(state, style)
	for index: int in SORTS.size():
		picker.add_item(tr("OS22_SORT_%s" % SORTS[index].to_upper()), index)
	picker.select(maxi(0, SORTS.find(_sort)))
	picker.item_selected.connect(func(index: int) -> void:
		_sort = SORTS[index]
		_rebuild())
	return picker


func _requests_tab() -> void:
	var generation: int = _generation
	var segment := HBoxContainer.new()
	segment.name = "RequestsSegment"
	segment.add_theme_constant_override("separation", T.px(6))
	_state.add_child(segment)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", T.px(8))
	_state.add_child(list)
	var loading: Label = _loading(list)
	var in_reply: OnlineHttp.Reply = await OnlineService.call_api("/friends/requests/incoming")
	var out_reply: OnlineHttp.Reply = await OnlineService.call_api("/friends/requests/outgoing")
	if generation != _generation:
		return
	loading.queue_free()
	var incoming: Array = _items(in_reply)
	var outgoing: Array = _items(out_reply)
	if in_reply.ok():
		_update_badge(incoming.size())
	for side: Array in [["incoming", "OS10_INCOMING", incoming.size()], ["outgoing", "OS10_OUTGOING", outgoing.size()]]:
		var chip := Button.new()
		chip.name = "Segment_" + side[0]
		chip.text = "%s (%d)" % [tr(side[1]), side[2]]
		chip.toggle_mode = true
		chip.set_pressed_no_signal(side[0] == _requests_dir)
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.custom_minimum_size.y = T.px(36)
		chip.add_theme_font_size_override("font_size", T.px(13))
		var on: bool = side[0] == _requests_dir
		var style := _pill_style(T.GM_NEON_PURPLE if on else T.GM_BORDER, 0.2 if on else 0.0, 12.0, Vector2(8, 2))
		if not on:
			style.bg_color = Color(T.GM_SURFACE, 0.85)
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus"]:
			chip.add_theme_stylebox_override(state, style)
		for state: String in ["", "_hover", "_pressed", "_hover_pressed", "_focus"]:
			chip.add_theme_color_override("font%s_color" % state, T.GM_TEXT if on else T.GM_TEXT_SECONDARY)
		chip.pressed.connect(func() -> void:
			_requests_dir = side[0]
			_rebuild())
		segment.add_child(chip)
	var reply: OnlineHttp.Reply = in_reply if _requests_dir == "incoming" else out_reply
	if not reply.ok():
		_notice(list, _error_key(reply.code), "OS19_RETRY", _rebuild)
		return
	var items: Array = incoming if _requests_dir == "incoming" else outgoing
	if items.is_empty():
		_empty(list, "fr_tab_requests", "OS45_EMPTY_INCOMING" if _requests_dir == "incoming" else "OS45_EMPTY_OUTGOING",
			"OS45_EMPTY_REQUESTS_HINT")
		return
	for item: Variant in items:
		if not item is Dictionary:
			continue
		var player: Dictionary = (item.get("player") as Dictionary).duplicate() if item.get("player") is Dictionary else {}
		player["request_id"] = PlayerIdentity.clean(item.get("request_id", item.get("id")))
		_player_card(list, player, _requests_dir)


func _ranking_tab() -> void:
	var generation: int = _generation
	_section(_state, "fr_tab_ranking", "OS45_FRIENDS_RANKING")
	var loading: Label = _loading(_state)
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/friends" + OnlineService.query({"sort": "rp"}))
	if generation != _generation:
		return
	loading.queue_free()
	if not reply.ok() or not reply.data is Dictionary:
		_notice(_state, _error_key(reply.code), "OS19_RETRY", _rebuild)
		return
	var items: Array = _items(reply)
	if items.is_empty():
		_empty(_state, "fr_tab_ranking", "OS22_EMPTY_FRIENDS", "OS45_EMPTY_FRIENDS_HINT")
	var rank: int = 0
	for item: Variant in items:
		if item is Dictionary:
			rank += 1
			var row: Dictionary = item.duplicate()
			row["_rank"] = rank
			_player_card(_state, row, "ranking")
	var full: NeonButton = _button("OS45_FULL_LEADERBOARD", false, SceneRouter.competition_leaderboards, 40)
	full.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_state.add_child(full)


func _privacy_tab() -> void:
	var generation: int = _generation
	_section(_state, "fr_tab_privacy", "OS22_TAB_PRIVACY")
	var loading: Label = _loading(_state)
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/social/privacy")
	if generation != _generation:
		return
	loading.queue_free()
	if not reply.ok() or not reply.data is Dictionary:
		_notice(_state, _error_key(reply.code), "OS19_RETRY", _rebuild)
		return
	var prefs: Dictionary = reply.data
	var card := GradientCard.new(T.gm_card(T.GM_BORDER, T.GM_NEON_PURPLE, 0.0, 16.0), Vector4(6, 4, 6, 4))
	card.name = "PrivacyCard"
	_state.add_child(card)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 0)
	card.content.add_child(rows)
	# Each switch saves on its own (partial PATCH); a failed save restores the switch.
	for spec: Array in [
		["allow_friend_requests", "OS10_ALLOW_REQUESTS", "player"],
		["show_online_status", "OS22_SHOW_ONLINE", "eye"],
		["show_country", "OS22_SHOW_COUNTRY", "globe"],
		["show_public_statistics", "OS22_SHOW_STATS", "bar_chart"],
	]:
		var row := SettingsRow.new(spec[2], spec[1], SettingsRow.Kind.TOGGLE, bool(prefs.get(spec[0], true)))
		rows.add_child(row)
		row.switched.connect(func(on: bool) -> void: _save_privacy(row, spec[0], on))
	_section(_state, "fr_close", "OS10_BLOCKED")
	_load_blocked()


func _save_privacy(row: SettingsRow, field: String, on: bool) -> void:
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/social/privacy", HTTPClient.METHOD_PATCH, {field: on})
	if generation != _generation or not is_instance_valid(row):
		return
	if not reply.ok():
		row.set_on(not on)
		_set_status(_error_key(reply.code))
		return
	_set_status("OS45_SAVED", true)


func _load_blocked() -> void:
	var generation: int = _generation
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", T.px(8))
	_state.add_child(list)
	var loading: Label = _loading(list)
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/friends/blocked")
	if generation != _generation:
		return
	loading.queue_free()
	if not reply.ok() or not reply.data is Dictionary:
		_inline(list, _error_key(reply.code))
		return
	var items: Array = _items(reply)
	if items.is_empty():
		_inline(list, "OS45_NO_BLOCKED", T.GM_TEXT_SECONDARY)
		return
	for item: Variant in items:
		if item is Dictionary:
			_player_card(list, item, "blocked")


# --- Player card -----------------------------------------------------------------------------------------

## One horizontal card for every list. `mode`: search, friend, incoming, outgoing, ranking, blocked.
func _player_card(parent: Container, item: Dictionary, mode: String) -> GradientCard:
	var status: String = _relation(item, mode)
	var league: String = PlayerIdentity.clean(item.get("league"))
	var ring: Color = T.league_color(league) if not league.is_empty() else T.GM_NEON_PURPLE
	var accent: Color = T.GM_MINT if status == "FRIENDS" else (T.GM_NEON_PURPLE if status.begins_with("PENDING") else T.GM_BORDER)
	var card := GradientCard.new(T.gm_card(Color(accent, 0.55), T.GM_BORDER, 0.06, 16.0), Vector4(10, 8, 6, 8))
	card.name = "PlayerCard"
	parent.add_child(card)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(8))
	card.content.add_child(row)
	if item.has("_rank"):
		var rank: Label = T.label(card, "#%d" % int(item["_rank"]), 15.0, T.GM_GOLD if int(item["_rank"]) <= 3 else T.GM_TEXT_SECONDARY, 1.0)
		rank.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		rank.custom_minimum_size.x = T.px(28)
		rank.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		ArcadeTypography.use_tabular(rank)
		row.add_child(rank)
	row.add_child(AiBattleUi.avatar(ProgressionDashboardView.avatar_texture(
		str(item.get("avatar_id", item.get("avatarId", "")))), 44, ring))
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_theme_constant_override("separation", 0)
	row.add_child(lines)
	var name_label: Label = T.label(card, _name(item), 15.0, T.GM_TEXT, 1.0)
	name_label.name = "PlayerName"
	name_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lines.add_child(name_label)
	var meta: PackedStringArray = []
	var handle: String = PlayerIdentity.handle(item)
	if not handle.is_empty():
		meta.append(handle)
	meta.append(tr("OS45_LEVEL_SHORT") % int(item.get("level", 1)))
	var meta_label: Label = T.label(card, " • ".join(meta), 12.0, T.GM_TEXT_SECONDARY)
	meta_label.name = "Meta"
	meta_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	meta_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lines.add_child(meta_label)
	if not league.is_empty():
		lines.add_child(_league_line(card, item, league))
	var presence: Control = _presence(card, item) if mode == "friend" else null
	if presence != null:
		lines.add_child(presence)
	var action: Control = _primary_action(item, status, mode)
	if action != null:
		action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(action)
	if mode != "blocked":
		var more: Button = _icon_button("More", "fr_more", "OS45_MORE_ACTIONS", 18, T.GM_TEXT_SECONDARY,
			_overflow.bind(item, status))
		more.custom_minimum_size = Vector2(T.px(30), T.px(44))
		row.add_child(more)
	return card


func _league_line(host: Control, item: Dictionary, league: String) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.name = "League"
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", T.px(4))
	var badge := TextureRect.new()
	badge.texture = T.league_texture(league)
	badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	badge.custom_minimum_size = Vector2.ONE * T.px(16)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(badge)
	var text: String = tr("OS20_LEAGUE_%s" % league.to_upper())
	var rp: Variant = item.get("rating_points")
	if rp != null:
		text += " • " + tr("OS20_RP_VALUE") % int(rp)
	var label: Label = T.label(host, text, 12.0, T.league_color(league), 0.6)
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.add_child(label)
	return line


## Online state is shown only when the server revealed it (privacy hides it as UNKNOWN).
func _presence(host: Control, item: Dictionary) -> HBoxContainer:
	var state: String = str(item.get("presence", "UNKNOWN")).to_upper()
	if not state in SEEN_PRESENCE:
		return null
	var online: bool = state != "OFFLINE"
	var line := HBoxContainer.new()
	line.name = "Presence"
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_theme_constant_override("separation", T.px(3))
	line.add_child(_icon("fr_dot", 12, T.GM_MINT if online else T.GM_TEXT_SECONDARY))
	var key: String = "OS22_PRESENCE_%s" % state
	var seen: String = PlayerIdentity.clean(item.get("last_seen_at"))
	var text: String = tr(key) if online or seen.is_empty() else tr("OS45_LAST_SEEN") % _ago(seen)
	var label: Label = T.label(host, text, 11.5, T.GM_MINT if online else T.GM_TEXT_SECONDARY)
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	line.add_child(label)
	return line


func _relation(item: Dictionary, mode: String) -> String:
	match mode:
		"friend", "ranking": return "FRIENDS"
		"incoming": return "PENDING_INCOMING"
		"outgoing": return "PENDING_OUTGOING"
		"blocked": return "BLOCKED"
	return str(item.get("friendship_status", "NONE")).to_upper()


func _primary_action(item: Dictionary, status: String, mode: String) -> Control:
	var id: String = PlayerIdentity.clean(item.get("id", item.get("player_id")))
	var request_id: String = PlayerIdentity.clean(item.get("request_id"))
	if id.is_empty():
		return null
	match status:
		"NONE":
			return _button("OS10_ADD_FRIEND", true, _mutate.bind("/friends/requests", HTTPClient.METHOD_POST, {"player_id": id}))
		"PENDING_INCOMING":
			if request_id.is_empty():
				return null
			var pair := HBoxContainer.new()
			pair.add_theme_constant_override("separation", T.px(4))
			pair.add_child(_icon_button("Decline", "fr_close", "OS10_DECLINE", 16, T.GM_TEXT_SECONDARY,
				_mutate.bind(_request_path(request_id) + "/decline", HTTPClient.METHOD_POST, {}), true))
			pair.add_child(_button("OS10_ACCEPT", true, _mutate.bind(_request_path(request_id) + "/accept", HTTPClient.METHOD_POST, {})))
			return pair
		"PENDING_OUTGOING":
			if mode == "outgoing" and not request_id.is_empty():
				return _button("OS10_CANCEL", false, _mutate.bind(_request_path(request_id), HTTPClient.METHOD_DELETE, {}))
			return _state_pill("OS45_REQUEST_SENT")
		"FRIENDS":
			if OnlineService.enabled("FEATURE_DUELS"):
				var challenge: NeonButton = _button("OS23_CHALLENGE", false, _challenge.bind(id))
				challenge.icon = _texture("duel_swords", "res://assets/arena/")
				challenge.expand_icon = true
				challenge.add_theme_constant_override("icon_max_width", T.px(18))
				challenge.set_ink(T.GM_MINT_LIGHT)
				return challenge
		"BLOCKED":
			return _button("OS10_UNBLOCK", false, _mutate.bind("/friends/block/" + id.uri_encode(), HTTPClient.METHOD_DELETE, {}))
	return null


func _state_pill(key: String) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.name = "StatePill"
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_theme_stylebox_override("panel", _pill_style(T.GM_NEON_PURPLE, 0.18, 16.0, Vector2(10, 5)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", T.px(4))
	pill.add_child(row)
	row.add_child(_icon("fr_check", 14, T.GM_TEXT))
	row.add_child(T.label(pill, key, 12.0, T.GM_TEXT, 0.6))
	return pill


## Secondary actions for one player: a modal sheet (reuses the settings dialog).
func _overflow(item: Dictionary, status: String) -> void:
	var id: String = PlayerIdentity.clean(item.get("id", item.get("player_id")))
	if id.is_empty():
		return
	var request_id: String = PlayerIdentity.clean(item.get("request_id"))
	var dialog := SettingsDialog.new("")
	dialog.name = "PlayerMenu"
	dialog.message(_name(item), T.TEXT, false)
	dialog.button("OS10_PUBLIC_PROFILE", true, func() -> void:
		dialog.close()
		_open_profile(id))
	if status == "PENDING_OUTGOING" and not request_id.is_empty():
		dialog.button("OS10_CANCEL", false, func() -> void:
			dialog.close()
			_mutate(_request_path(request_id), HTTPClient.METHOD_DELETE, {}))
	if status == "FRIENDS":
		dialog.button("OS10_REMOVE_FRIEND", false, func() -> void:
			dialog.close()
			_confirm("OS45_CONFIRM_REMOVE", item, "OS10_REMOVE_FRIEND", _mutate.bind("/friends/" + id.uri_encode(), HTTPClient.METHOD_DELETE, {})))
	var block := func() -> void:
		dialog.close()
		_confirm("OS45_CONFIRM_BLOCK", item, "OS10_BLOCK", _mutate.bind("/friends/block", HTTPClient.METHOD_POST, {"player_id": id}))
	dialog.button("OS10_BLOCK", false, block, true)
	var report := func() -> void:
		dialog.close()
		_report(item)
	dialog.button("OS10_REPORT", false, report, true)
	dialog.button("OS10_CANCEL", false, dialog.close)
	add_child(dialog)


func _confirm(message_key: String, item: Dictionary, action_key: String, run: Callable) -> void:
	var dialog := SettingsDialog.new(action_key)
	dialog.message(tr(message_key) % _name(item), T.TEXT_SECONDARY, false)
	var accept := func() -> void:
		dialog.close()
		run.call()
	dialog.button(action_key, true, accept, true)
	dialog.button("OS10_CANCEL", false, dialog.close)
	add_child(dialog)


func _report(item: Dictionary) -> void:
	var id: String = PlayerIdentity.clean(item.get("id", item.get("player_id")))
	var dialog := SettingsDialog.new("OS10_REPORT")
	dialog.message(tr("OS45_REPORT_PROMPT") % _name(item), T.TEXT_SECONDARY, false)
	var reason := LineEdit.new()
	reason.name = "ReportReason"
	reason.placeholder_text = tr("OS10_REPORT_DETAILS")
	reason.max_length = 300
	reason.custom_minimum_size.y = T.px(44)
	dialog.body.add_child(reason)
	dialog.button("OS10_SEND_REPORT", true, func() -> void:
		var detail: String = reason.text.strip_edges()
		if detail.is_empty():
			return
		dialog.close()
		_mutate("/players/" + id.uri_encode() + "/report", HTTPClient.METHOD_POST, {"category": "OTHER", "detail": detail},
			"OS45_REPORT_SENT"))
	dialog.button("OS10_CANCEL", false, dialog.close)
	add_child(dialog)


# --- Public profile --------------------------------------------------------------------------------------

func _open_profile(id: String) -> void:
	_profile_id = id
	_rebuild()


func _profile_view() -> void:
	var generation: int = _generation
	var loading: Label = _loading(_state)
	var reply: OnlineHttp.Reply = await OnlineService.call_api(
		"/players/" + _profile_id.uri_encode() + "/public-profile")
	if generation != _generation:
		return
	loading.queue_free()
	if not reply.ok() or not reply.data is Dictionary:
		_notice(_state, _error_key(reply.code), "OS19_RETRY", _rebuild)
		return
	render_profile(reply.data)


func render_profile(profile: Dictionary) -> void:
	var status: String = str(profile.get("friendship_status", "NONE")).to_upper()
	var league: String = PlayerIdentity.clean(profile.get("league"))
	var ring: Color = T.league_color(league) if not league.is_empty() else T.GM_NEON_PURPLE
	var hero := GradientCard.new(T.gm_card(T.GM_CYAN, T.GM_NEON_PURPLE, 0.18, 20.0), Vector4(12, 12, 8, 12))
	hero.name = "ProfileHeader"
	_state.add_child(hero)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(12))
	hero.content.add_child(row)
	row.add_child(AiBattleUi.avatar(ProgressionDashboardView.avatar_texture(
		str(profile.get("avatar_id", profile.get("avatarId", "")))), 68, ring))
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_theme_constant_override("separation", T.px(1))
	row.add_child(lines)
	var title: Label = T.label(hero, _name(profile), 19.0, T.GM_TEXT, 1.0)
	title.name = "ProfileName"
	title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lines.add_child(title)
	var meta: PackedStringArray = []
	var handle: String = PlayerIdentity.handle(profile)
	if not handle.is_empty():
		meta.append(handle)
	meta.append(tr("OS45_LEVEL_SHORT") % int(profile.get("level", 1)))
	var meta_label: Label = T.label(hero, " • ".join(meta), 12.5, T.GM_TEXT_SECONDARY)
	meta_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	lines.add_child(meta_label)
	if not league.is_empty():
		lines.add_child(_league_line(hero, profile, league))
	var presence: HBoxContainer = _presence(hero, profile)
	if presence != null:
		lines.add_child(presence)
	var more: Button = _icon_button("More", "fr_more", "OS45_MORE_ACTIONS", 18, T.GM_TEXT_SECONDARY, _overflow.bind(profile, status))
	more.custom_minimum_size = Vector2(T.px(30), T.px(44))
	more.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(more)
	_profile_stats(profile)
	var actions := HBoxContainer.new()
	actions.name = "ProfileActions"
	actions.add_theme_constant_override("separation", T.px(8))
	_state.add_child(actions)
	var id: String = PlayerIdentity.clean(profile.get("id"))
	var request_id: String = PlayerIdentity.clean(profile.get("request_id"))
	var wide := func(button: Control) -> void:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		actions.add_child(button)
	match status:
		"NONE":
			wide.call(_button("OS10_ADD_FRIEND", true, _mutate.bind("/friends/requests", HTTPClient.METHOD_POST, {"player_id": id}), 44))
		"PENDING_INCOMING":
			if not request_id.is_empty():
				wide.call(_button("OS10_DECLINE", false, _mutate.bind(_request_path(request_id) + "/decline", HTTPClient.METHOD_POST, {}), 44))
				wide.call(_button("OS10_ACCEPT", true, _mutate.bind(_request_path(request_id) + "/accept", HTTPClient.METHOD_POST, {}), 44))
		"PENDING_OUTGOING":
			wide.call(_state_pill("OS45_REQUEST_SENT"))
			if not request_id.is_empty():
				wide.call(_button("OS10_CANCEL", false, _mutate.bind(_request_path(request_id), HTTPClient.METHOD_DELETE, {}), 44))
		"FRIENDS":
			if bool(profile.get("duel_available", OnlineService.enabled("FEATURE_DUELS"))):
				wide.call(_button("OS23_CHALLENGE", true, _challenge.bind(id), 44))
			else:
				_inline(_state, "OS22_DUELS_COMING", T.GM_TEXT_SECONDARY)


func _profile_stats(profile: Dictionary) -> void:
	var stats: Array = []
	if profile.get("ranked_games") != null:
		stats.append(["st_gamepad", "OS45_STAT_RANKED_GAMES", str(int(profile["ranked_games"]))])
	if profile.get("average_accuracy") != null:
		stats.append(["st_target", "OS45_STAT_ACCURACY", "%d%%" % roundi(float(profile["average_accuracy"]) * 100.0)])
	if profile.get("best_competitive_score") != null:
		stats.append(["st_star", "OS45_STAT_BEST_SCORE", str(int(profile["best_competitive_score"]))])
	var highest: String = PlayerIdentity.clean(profile.get("highest_league"))
	if not highest.is_empty():
		stats.append(["st_crown", "OS45_STAT_HIGHEST_LEAGUE", tr("OS20_LEAGUE_%s" % highest.to_upper())])
	if stats.is_empty():
		_inline(_state, "OS45_STATS_HIDDEN", T.GM_TEXT_SECONDARY)
		return
	var grid := GridContainer.new()
	grid.name = "ProfileStats"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", T.px(8))
	grid.add_theme_constant_override("v_separation", T.px(8))
	_state.add_child(grid)
	for stat: Array in stats:
		var tile := GradientCard.new(T.gm_card(Color(T.GM_NEON_PURPLE, 0.6), T.GM_BORDER, 0.06, 14.0), Vector4(10, 8, 10, 8))
		tile.name = "Stat_" + stat[1]
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.accessibility_name = "%s %s" % [tr(stat[1]), stat[2]]
		grid.add_child(tile)
		var line := HBoxContainer.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_theme_constant_override("separation", T.px(8))
		tile.content.add_child(line)
		var art := TextureRect.new()
		art.texture = _texture(stat[0], "res://assets/statistics/")
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.custom_minimum_size = Vector2.ONE * T.px(26)
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_child(art)
		var column := VBoxContainer.new()
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 0)
		line.add_child(column)
		var value: Label = T.label(tile, stat[2], 17.0, T.GM_TEXT, 1.0)
		value.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		ArcadeTypography.use_tabular(value)
		column.add_child(value)
		var caption: Label = T.label(tile, stat[1], 11.0, T.GM_TEXT_SECONDARY)
		caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(caption)


# --- Actions ---------------------------------------------------------------------------------------------

## Select Friend -> Match Setup -> Send Invitation.
func _challenge(player_id: String) -> void:
	MatchSetupSheet.present(self, MatchSetupSheet.Kind.DUEL).confirmed.connect(_send_challenge.bind(player_id))


func _send_challenge(rules: Dictionary, player_id: String) -> void:
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/duels/invite", HTTPClient.METHOD_POST, {
		"player_id": player_id, "rules": rules,
	})
	if generation != _generation:
		return
	if not reply.ok():
		_set_status(_error_key(reply.code))
		return
	SceneRouter.duels_dashboard()


func _mutate(path: String, method: HTTPClient.Method, payload: Dictionary, success_key: String = "") -> void:
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api(path, method, payload)
	if generation != _generation:
		return
	if not reply.ok():
		_set_status(_error_key(reply.code))
		return
	_rebuild()
	if not success_key.is_empty():
		_set_status(success_key, true)


func _sign_in() -> void:
	if OnlineService.enabled("FEATURE_USERNAME_AUTH"):
		SceneRouter.auth(&"sign_in")
		return
	var generation: int = _generation
	if await OnlineService.sign_in() and generation == _generation:
		_rebuild()


# --- Small building blocks -------------------------------------------------------------------------------

func _button(key: String, primary: bool, run: Callable, height: float = 36.0) -> NeonButton:
	var button := NeonButton.new(key, T.gm_mint_button() if primary else T.gm_secondary_button(), height)
	button.name = "Action_" + key
	button.set_ink(T.GM_INK if primary else T.GM_TEXT)
	button.pressed.connect(run)
	button.ready.connect(func() -> void: button.add_theme_font_size_override("font_size", T.px(13)), CONNECT_ONE_SHOT)
	return button


func _icon_button(node_name: String, icon_id: String, key: String, edge: float, tint: Color, run: Callable,
		framed: bool = false) -> Button:
	var button := Button.new()
	button.name = node_name
	button.flat = not framed
	button.focus_mode = Control.FOCUS_ALL
	button.icon = _texture(icon_id)
	button.expand_icon = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.add_theme_constant_override("icon_max_width", T.px(edge))
	button.custom_minimum_size = Vector2.ONE * T.px(36 if framed else 28)
	if not framed:
		# The app theme pads buttons generously; a bare icon button needs none or the glyph shrinks to a dot.
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus", &"disabled"]:
			button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	button.tooltip_text = key
	button.accessibility_name = tr(key)
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		button.add_theme_color_override("icon_%s_color" % state, tint)
	if framed:
		var style := _pill_style(tint, 0.14, 12.0, Vector2(4, 4))
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus"]:
			button.add_theme_stylebox_override(state, style)
	button.pressed.connect(run)
	return button


func _pill_style(accent: Color, fill_alpha: float, radius: float, margins: Vector2) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(accent, fill_alpha)
	style.border_color = accent
	style.set_border_width_all(maxi(2, T.px(0.8)))
	style.set_corner_radius_all(T.px(radius))
	style.content_margin_left = T.px(margins.x)
	style.content_margin_right = T.px(margins.x)
	style.content_margin_top = T.px(margins.y)
	style.content_margin_bottom = T.px(margins.y)
	style.anti_aliasing = true
	return style


func _section(parent: Container, icon_id: String, key: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.name = "Section_" + key
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", T.px(8))
	parent.add_child(box)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", T.px(6))
	box.add_child(head)
	head.add_child(_icon(icon_id, 18, T.GM_CYAN))
	head.add_child(T.label(box, key, 15.0, T.GM_TEXT, 1.0))
	return box


func _loading(parent: Container) -> Label:
	var label: Label = T.label(parent, "OS19_LOADING", 13.0, T.GM_TEXT_SECONDARY)
	label.name = "Loading"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(label)
	return label


func _inline(parent: Container, key: String, color: Color = T.GM_TEXT) -> Label:
	var label: Label = T.label(parent, key, 13.0, color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func _empty(parent: Container, icon_id: String, title_key: String, body_key: String) -> void:
	var card := GradientCard.new(T.gm_card(T.GM_BORDER, T.GM_NEON_PURPLE, 0.0, 16.0), Vector4(14, 14, 14, 14))
	card.name = "EmptyState"
	parent.add_child(card)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", T.px(6))
	card.content.add_child(column)
	var art: TextureRect = _icon(icon_id, 36, T.GM_TEXT_SECONDARY)
	art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(art)
	for line: Array in [[title_key, 15.0, T.GM_TEXT, 1.0], [body_key, 12.5, T.GM_TEXT_SECONDARY, 0.0]]:
		var text: Label = T.label(card, line[0], line[1], line[2], line[3])
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(text)


func _notice(parent: Container, key: String, action_key: String, action: Callable) -> void:
	var card := GradientCard.new(T.gm_card(T.GM_BORDER, T.GM_NEON_PURPLE, 0.0, 16.0), Vector4(14, 14, 14, 14))
	card.name = "Notice"
	parent.add_child(card)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", T.px(10))
	card.content.add_child(column)
	var text: Label = T.label(card, key, 14.0, T.GM_TEXT, 0.6)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(text)
	if action.is_valid():
		var button: NeonButton = _button(action_key, true, action, 40)
		button.name = "NoticeAction"
		button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		button.custom_minimum_size.x = T.px(140)
		column.add_child(button)


func _icon(id: String, edge: float, tint: Color = Color.WHITE) -> TextureRect:
	var art := TextureRect.new()
	art.texture = _texture(id)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.custom_minimum_size = Vector2.ONE * T.px(edge)
	art.modulate = tint
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return art


func _texture(id: String, folder: String = ICONS) -> Texture2D:
	var path: String = folder + id + ".svg"
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


func _clear(box: Container) -> void:
	if box == null:
		return
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _set_status(key: String, success: bool = false) -> void:
	_status.text = key
	_status.add_theme_color_override("font_color", T.GM_MINT if success else T.GM_ERROR)
	_status.visible = not key.is_empty()


func _update_badge(count: int) -> void:
	if count == _pending_badge:
		return
	_pending_badge = count
	var tab: Node = _body.find_child("Tab_requests", true, false)
	if tab == null:
		return
	var old: Node = tab.get_node_or_null("PendingBadge")
	if old != null:
		old.queue_free()
	if count > 0:
		tab.add_child(_badge(count))


func _items(reply: OnlineHttp.Reply) -> Array:
	if reply.ok() and reply.data is Dictionary and reply.data.get("items") is Array:
		return reply.data["items"]
	return []


func _request_path(request_id: String) -> String:
	return "/friends/requests/" + request_id.uri_encode()


func _ago(iso: String) -> String:
	var then: int = Time.get_unix_time_from_datetime_string(iso)
	var minutes: int = maxi(1, int((Time.get_unix_time_from_system() - then) / 60.0))
	if minutes < 60:
		return tr("OS45_MINUTES_SHORT") % minutes
	if minutes < 1440:
		return tr("OS45_HOURS_SHORT") % (minutes / 60)
	return tr("OS45_DAYS_SHORT") % (minutes / 1440)


func _name(item: Dictionary) -> String:
	return PlayerIdentity.display_name(item)


func _error_key(code: String) -> String:
	match code:
		"OFFLINE", "NETWORK_ERROR": return "OS10_OFFLINE"
		"AUTH_REQUIRED", "UNAUTHORIZED": return "OS10_AUTH_REQUIRED"
		"FEATURE_DISABLED": return "OS19_FRIENDS_COMING"
		"SEARCH_TOO_SHORT": return "OS22_SEARCH_TOO_SHORT"
		"FRIEND_REQUEST_DAILY_LIMIT", "FRIEND_REQUEST_LIMIT": return "OS22_RATE_LIMITED"
		"FRIEND_REQUEST_COOLDOWN": return "OS22_REQUEST_COOLDOWN"
		"PLAYER_UNAVAILABLE", "PLAYER_NOT_FOUND", "INVALID_PLAYER_CODE": return "OS22_NOT_FOUND"
		"ALREADY_FRIENDS": return "OS44_ALREADY_FRIENDS"
		"DUEL_ALREADY_ACTIVE": return "OS44_DUEL_ALREADY_ACTIVE"
		"RATE_LIMITED": return "OS22_RATE_LIMITED"
		_: return "OS10_REQUEST_FAILED"
