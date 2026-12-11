extends SafeScreen

## Duels redesign: rivals hero, Wins / Losses / Draws / Win Streak from /duels/stats, a Find Opponent CTA
## (Quick Match: real players first, the existing timeout offers a clearly labelled AI opponent), Challenge
## Friend and Play vs AI cards, and Active / Invitations / History tabs over /duels. Every number and name
## comes from the server; nothing is shown in place of missing data.

const T = preload("res://ui/design_system/arena_premium_theme.gd")
const ASSET_DIR: String = "res://assets/duels/"
const STATS_DIR: String = "res://assets/statistics/"
const PAD: float = 16.0
const GAP: float = 12.0
const TABS: Array[String] = ["DU_TAB_ACTIVE", "DU_TAB_INVITES", "DU_TAB_HISTORY"]
const ACTIVE_TAB: int = 0
const INVITES_TAB: int = 1
const HISTORY_TAB: int = 2
const HISTORY_LIMIT: int = 20

var _body: VBoxContainer
var _state: VBoxContainer
var _status: Label
var _list: VBoxContainer
var _tab_buttons: Array[Button] = []
var _generation: int
var _select_mode: bool = false
var _tab: int = ACTIVE_TAB
var _groups: Array = [[], [], []]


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
	# Errors only (no "Signed in" line): hidden while empty.
	_status = T.label(self, "", 14.0, T.GM_ERROR, 0.6)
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
	_body.name = "DuelsBody"
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", T.px(GAP))
	scroll.add_child(_body)
	_body.add_child(_hero())
	_state = VBoxContainer.new()
	_state.name = "State"
	_state.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_state.add_theme_constant_override("separation", T.px(GAP))
	_body.add_child(_state)
	_rebuild()


func _header() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "PageHeader"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(GameModesKit.back_button(_back, "ACTION_BACK"))
	var title: Label = T.label(self, "OS23_DUELS_TITLE", 28.0, T.GM_TEXT, 1.0)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(title)
	# Same width as the back button so the title stays centred.
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2.ONE * T.px(48)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)
	return row


func _back() -> void:
	if _select_mode:
		_select_mode = false
		_rebuild()
		return
	SceneRouter.competition()


func _hero() -> Control:
	var hero := Control.new()
	hero.name = "DuelHero"
	hero.custom_minimum_size.y = T.px(150)
	hero.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var art := TextureRect.new()
	art.texture = _art("duels_hero")
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero.add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var versus: Label = T.label(self, "OS23_VS", 30.0, T.GM_GOLD, 1.0)
	versus.name = "Versus"
	versus.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	versus.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	versus.add_theme_color_override("font_outline_color", Color("#3A1F00"))
	versus.add_theme_constant_override("outline_size", T.px(5))
	versus.add_theme_color_override("font_shadow_color", Color(T.GM_GOLD, 0.6))
	versus.add_theme_constant_override("shadow_outline_size", T.px(8))
	hero.add_child(versus)
	versus.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	versus.offset_bottom = -T.px(6)
	return hero


func _clear(box: Container) -> void:
	for child: Node in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _set_status(key: String) -> void:
	_status.text = key
	_status.visible = not key.is_empty()


func _rebuild() -> void:
	_generation += 1
	_set_status("")
	_clear(_state)
	_list = null
	_tab_buttons.clear()
	if not OnlineService.enabled("FEATURE_DUELS"):
		_notice("OS19_DUELS_COMING", "", Callable())
		_play_ai_card(_state)
		return
	if not OnlineService.enabled("FEATURE_FRIENDS"):
		_notice("OS23_FRIENDS_REQUIRED", "", Callable())
		_play_ai_card(_state)
		return
	if OnlineService.player.is_empty():
		_notice("OS10_AUTH_REQUIRED", "OS10_SIGN_IN", _sign_in)
		_play_ai_card(_state)
		return
	if _select_mode:
		_friend_select()
		return
	_load_dashboard()


func _load_dashboard() -> void:
	var generation: int = _generation
	var loading: Label = T.label(self, "OS19_LOADING", 14.0, T.GM_TEXT_SECONDARY)
	loading.name = "Loading"
	loading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_state.add_child(loading)
	var stats_reply: OnlineHttp.Reply = await OnlineService.call_api("/duels/stats")
	var list_reply: OnlineHttp.Reply = await OnlineService.call_api("/duels")
	if generation != _generation:
		return
	loading.queue_free()
	if not stats_reply.ok() or not list_reply.ok():
		_notice(_error_key(list_reply.code if not list_reply.ok() else stats_reply.code), "OS19_RETRY", _rebuild)
		return
	render(stats_reply.data if stats_reply.data is Dictionary else {},
		list_reply.data.get("items", []) if list_reply.data is Dictionary else [])


## Builds the signed-in dashboard from /duels/stats and /duels items (public so tests and captures can feed
## server-shaped data without a network).
func render(stats: Dictionary, items: Array) -> void:
	_generation += 1
	_clear(_state)
	_tab_buttons.clear()
	_groups = [[], [], []]
	for item: Variant in items:
		if not item is Dictionary:
			continue
		var state: String = str(item.get("state", "")).to_upper()
		if state == "INVITED":
			_groups[INVITES_TAB].append(item)
		elif state in ["ACCEPTED", "IN_PROGRESS", "WAITING_FOR_OPPONENT"]:
			_groups[ACTIVE_TAB].append(item)
		elif state in ["COMPLETED", "FORFEITED"]:
			_groups[HISTORY_TAB].append(item)
	# Incoming invitations first: those are the ones that need an answer.
	_groups[INVITES_TAB].sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return bool(a.get("incoming", false)) and not bool(b.get("incoming", false)))
	_stats_grid(stats)
	_state.add_child(_find_button())
	var row := HBoxContainer.new()
	row.name = "SecondaryActions"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(GAP))
	_state.add_child(row)
	_action_card(row, "ChallengeFriend", "du_users", "DU_CHALLENGE_FRIEND", "DU_CHALLENGE_FRIEND_DESC",
		T.GM_NEON_PURPLE, T.GM_PINK, _open_friend_select, "")
	_play_ai_card(row)
	_state.add_child(_tabs())
	_list = VBoxContainer.new()
	_list.name = "DuelList"
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.add_theme_constant_override("separation", T.px(GAP))
	_state.add_child(_list)
	_show_tab(_tab)


func _stats_grid(stats: Dictionary) -> void:
	var grid := GridContainer.new()
	grid.name = "DuelStats"
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", T.px(8))
	_state.add_child(grid)
	_stat(grid, "st_trophy", "OS23_WINS", int(stats.get("wins", 0)), T.GM_MINT)
	_stat(grid, "st_cross", "OS23_LOSSES", int(stats.get("losses", 0)), T.GM_PINK)
	_stat(grid, "du_handshake", "OS23_DRAWS", int(stats.get("draws", 0)), T.GM_NEON_PURPLE)
	_stat(grid, "st_flame", "DU_WIN_STREAK", int(stats.get("current_win_streak", 0)), T.GM_GOLD)


func _stat(parent: Container, glyph: String, key: String, value: int, accent: Color) -> void:
	var tile := GradientCard.new(T.gm_card(Color(accent, 0.85), accent.darkened(0.35), 0.14, 18.0), Vector4(4, 10, 4, 10))
	tile.name = "Stat_" + key
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.accessibility_name = "%s %d" % [tr(key), value]
	parent.add_child(tile)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", T.px(2))
	tile.content.add_child(column)
	var icon: TextureRect = _icon(glyph, 26)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(icon)
	var number: Label = T.label(tile, str(value), 28.0, T.GM_TEXT, 1.0)
	number.name = "Value"
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ArcadeTypography.use_tabular(number)
	column.add_child(number)
	var caption: Label = T.label(tile, key, 12.0, T.GM_TEXT_SECONDARY)
	caption.name = "Label"
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(caption)


## Quick Match: real players first; the matchmaking screen's timeout offers a labelled AI opponent.
func _find_button() -> Control:
	var box := VBoxContainer.new()
	box.name = "FindOpponentBox"
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", T.px(6))
	var button: NeonButton = GameModesKit.primary_button("DU_FIND_OPPONENT", 58)
	button.name = "FindOpponent"
	var glyph := button.find_child("Glyph", true, false) as TextureRect
	if glyph != null:
		glyph.texture = T.texture("ic_search")
	var quick_on: bool = OnlineService.enabled("FEATURE_QUICK_MATCH")
	button.pressed.connect(SceneRouter.quick_match.bind(self) if quick_on else _set_status.bind("OS37_QUICK_MATCH_COMING"))
	box.add_child(button)
	if quick_on and OnlineService.enabled("FEATURE_AI_MATCHMAKING_FALLBACK"):
		var hint: Label = T.label(self, "DU_AI_FALLBACK_HINT", 13.0, T.GM_TEXT_SECONDARY)
		hint.name = "FallbackHint"
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(hint)
	return box


func _play_ai_card(parent: Container) -> void:
	var ai_on: bool = AiBattleUi.available(AiBattleStore.new())
	var card: GradientCard = _action_card(parent, "PlayAi", "du_robot", "DU_PLAY_AI", "DU_PLAY_AI_DESC",
		T.GM_CYAN, Color("#329DFF"), SceneRouter.ai_battle if ai_on else _set_status.bind("OS37_AI_BATTLE_COMING"),
		"LB_AI_BADGE")
	if not ai_on:
		card.modulate.a = 0.55


func _action_card(parent: Container, node_name: String, glyph: String, title_key: String, desc_key: String,
		accent: Color, secondary: Color, action: Callable, pill: String) -> GradientCard:
	var card := GradientCard.new(T.gm_card(accent, secondary, 0.16, 18.0), Vector4(12, 12, 12, 12))
	card.name = node_name
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size.y = T.px(72)
	parent.add_child(card)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(10))
	card.content.add_child(row)
	row.add_child(_icon(glyph, 40))
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_theme_constant_override("separation", T.px(2))
	row.add_child(lines)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", T.px(6))
	lines.add_child(top)
	var title: Label = T.label(card, title_key, 15.0, T.GM_TEXT, 1.0)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.add_child(title)
	if not pill.is_empty():
		top.add_child(_pill(pill, accent))
	var desc: Label = T.label(card, desc_key, 12.0, T.GM_TEXT_SECONDARY)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lines.add_child(desc)
	card.make_pressable(title_key, 18.0)
	card.pressed.connect(action)
	return card


func _pill(key: String, accent: Color) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.name = "Pill"
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.size_flags_horizontal = Control.SIZE_SHRINK_END
	var style := StyleBoxFlat.new()
	style.bg_color = Color(accent, 0.18)
	style.border_color = accent
	style.set_border_width_all(maxi(2, T.px(1)))
	style.set_corner_radius_all(T.px(10))
	style.content_margin_left = T.px(8)
	style.content_margin_right = T.px(8)
	style.content_margin_top = T.px(2)
	style.content_margin_bottom = T.px(2)
	pill.add_theme_stylebox_override("panel", style)
	var text: Label = T.label(pill, key, 11.0, accent.lightened(0.35), 1.0)
	text.name = "PillText"
	pill.add_child(text)
	return pill


func _tabs() -> PanelContainer:
	var frame := PanelContainer.new()
	frame.name = "DuelTabs"
	var style := StyleBoxFlat.new()
	style.bg_color = T.GM_SURFACE
	style.border_color = T.GM_BORDER
	style.set_border_width_all(2)
	style.set_corner_radius_all(T.px(18))
	style.set_content_margin_all(T.px(4))
	frame.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", T.px(4))
	frame.add_child(row)
	for index: int in TABS.size():
		var button := Button.new()
		button.name = "Tab_%d" % index
		var count: int = _groups[index].size()
		button.text = tr(TABS[index]) + (" (%d)" % count if count > 0 and index != HISTORY_TAB else "")
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_ALL
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size.y = T.px(42)
		button.clip_text = true
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.add_theme_font_override("font", T.font(self, 0.9))
		button.add_theme_font_size_override("font_size", T.px(14))
		button.pressed.connect(_show_tab.bind(index))
		row.add_child(button)
		_tab_buttons.append(button)
	return frame


func _style_tabs() -> void:
	for index: int in _tab_buttons.size():
		var button: Button = _tab_buttons[index]
		var on: bool = index == _tab
		button.set_pressed_no_signal(on)
		var box := StyleBoxFlat.new()
		box.bg_color = Color(T.GM_MINT, 0.18) if on else Color.TRANSPARENT
		box.border_color = T.GM_MINT if on else Color.TRANSPARENT
		box.set_border_width_all(2 if on else 0)
		box.set_corner_radius_all(T.px(14))
		if on:
			box.shadow_color = Color(T.GM_MINT, 0.35)
			box.shadow_size = T.px(4)
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus"]:
			button.add_theme_stylebox_override(state, box)
		var ink: Color = T.GM_MINT_LIGHT if on else T.GM_TEXT_SECONDARY
		for state: String in ["", "_hover", "_pressed", "_hover_pressed", "_focus"]:
			button.add_theme_color_override("font%s_color" % state, ink)


func _show_tab(index: int) -> void:
	_tab = index
	_style_tabs()
	if _list == null:
		return
	_clear(_list)
	var items: Array = _groups[index]
	if items.is_empty():
		_empty_state(index)
		return
	for position: int in mini(items.size(), HISTORY_LIMIT):
		_duel_card(items[position], index)


func _empty_state(index: int) -> void:
	var glyph: String = ["du_swords", "du_mail", "du_history"][index]
	var title: String = ["DU_EMPTY_ACTIVE", "DU_EMPTY_INVITES", "DU_EMPTY_HISTORY"][index]
	var body: String = ["DU_EMPTY_ACTIVE_SUB", "DU_EMPTY_INVITES_SUB", "DU_EMPTY_HISTORY_SUB"][index]
	var card := GradientCard.new(T.gm_card(T.GM_BORDER, T.GM_NEON_PURPLE, 0.0, 18.0), Vector4(16, 18, 16, 18))
	card.name = "EmptyState"
	_list.add_child(card)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", T.px(8))
	card.content.add_child(column)
	var art: TextureRect = _icon(glyph, 64)
	art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(art)
	for line: Array in [[title, 17.0, T.GM_TEXT, 1.0], [body, 13.0, T.GM_TEXT_SECONDARY, 0.0]]:
		var text: Label = T.label(card, line[0], line[1], line[2], line[3])
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(text)
	# Contextual CTA: invitations start from a friend challenge, the others from Quick Match.
	var cta_key: String = "DU_CHALLENGE_FRIEND" if index == INVITES_TAB else "DU_FIND_OPPONENT"
	var cta := NeonButton.new(cta_key, T.gm_secondary_button(), 44)
	cta.name = "EmptyCta"
	cta.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cta.set_ink(T.GM_MINT_LIGHT)
	if index == INVITES_TAB:
		cta.pressed.connect(_open_friend_select)
	else:
		cta.pressed.connect((_state.find_child("FindOpponent", true, false) as Button).pressed.emit)
	column.add_child(cta)


func _duel_card(item: Dictionary, tab: int) -> void:
	var opponent: Dictionary = item.get("opponent", {}) if item.get("opponent") is Dictionary else {}
	var status: Array = _status_of(item, tab)
	var accent: Color = status[1]
	var card := GradientCard.new(T.gm_card(Color(accent, 0.7), T.GM_BORDER, 0.1, 18.0), Vector4(12, 12, 12, 12))
	card.name = "DuelCard"
	_list.add_child(card)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", T.px(10))
	card.content.add_child(column)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(10))
	column.add_child(row)
	row.add_child(AiBattleUi.avatar(ProgressionDashboardView.avatar_texture(
		str(opponent.get("avatar_id", opponent.get("avatarId", "")))), 48, accent))
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_theme_constant_override("separation", T.px(4))
	row.add_child(lines)
	var name_label: Label = T.label(card, _name(opponent), 16.0, T.GM_TEXT, 1.0)
	name_label.name = "OpponentName"
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	lines.add_child(name_label)
	var pill: PanelContainer = _pill(status[0], accent)
	pill.name = "StatusPill"
	pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	lines.add_child(pill)
	var score: Label = T.label(card, _score_text(item, tab), 22.0, T.GM_TEXT, 1.0)
	score.name = "Score"
	score.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	ArcadeTypography.use_tabular(score)
	row.add_child(score)
	var rules: Dictionary = MatchRules.parse(item.get("rules"))
	if not rules.is_empty():
		var rules_label: Label = T.label(card, MatchRules.summary(rules), 12.0, T.GM_CYAN, 0.6)
		rules_label.name = "MatchRules"
		rules_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		column.add_child(rules_label)
	if tab == ACTIVE_TAB and not str(item.get("play_expires_at", item.get("expires_at", ""))).is_empty():
		var info: Label = T.label(card, tr("OS23_ROUNDS_LEFT") % [
			int(item.get("rounds", 10)), _remain(str(item.get("play_expires_at", item.get("expires_at", "")))),
		], 12.0, T.GM_TEXT_SECONDARY)
		column.add_child(info)
	var actions := HBoxContainer.new()
	actions.name = "Actions"
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", T.px(8))
	column.add_child(actions)
	var id: String = str(item.get("id", ""))
	var path: String = "/duels/" + id.uri_encode()
	if tab == INVITES_TAB:
		if bool(item.get("incoming", false)):
			_small(actions, "DU_DECLINE", false, _mutate.bind(path + "/decline", HTTPClient.METHOD_POST, {}))
			_small(actions, "DU_ACCEPT", true, _mutate.bind(path + "/accept", HTTPClient.METHOD_POST, {}))
		else:
			actions.queue_free()
		return
	if tab == ACTIVE_TAB and bool(item.get("can_start", false)):
		_small(actions, "OS23_VIEW", false, _open_duel.bind(id))
		column.add_child(QuickHelpSheet.pre_match_button(self))
		_small(actions, "OS23_PLAY_NOW", true, _start_duel.bind(id))
	else:
		_small(actions, "OS23_VIEW", false, _open_duel.bind(id))


func _small(parent: Container, key: String, primary: bool, action: Callable) -> void:
	var button := NeonButton.new(key, T.gm_mint_button() if primary else T.gm_secondary_button(), 40)
	button.name = "Action_" + key
	button.set_ink(T.GM_INK if primary else T.GM_TEXT)
	button.pressed.connect(action)
	parent.add_child(button)


## [label key, accent] for a duel's pill.
func _status_of(item: Dictionary, tab: int) -> Array:
	if tab == INVITES_TAB:
		return ["DU_STATUS_INVITED", T.GM_PINK] if bool(item.get("incoming", false)) else ["DU_STATUS_SENT", T.GM_NEON_PURPLE]
	if tab == ACTIVE_TAB:
		if bool(item.get("can_start", false)):
			return ["DU_STATUS_YOUR_TURN", T.GM_MINT]
		return ["OS23_WAITING_OPPONENT", T.GM_GOLD]
	var outcome: String = str(item.get("outcome", "")).to_upper()
	if outcome == "WIN" or outcome == "FORFEIT_WIN":
		return ["OS23_VICTORY", T.GM_MINT] if str(item.get("winner_id", "")) == str(OnlineService.player.get("id", "")) \
			else ["OS23_DEFEAT", T.GM_PINK]
	return ["OS23_DRAW", T.GM_NEON_PURPLE]


## "own – opponent"; a score the server has not revealed shows as "?" (hidden) or "—" (not played).
func _score_text(item: Dictionary, tab: int) -> String:
	if tab == INVITES_TAB:
		return ""
	if item.get("own_score", item.get("ownScore")) == null and item.get("opponent_score", item.get("opponentScore")) == null \
			and not bool(item.get("opponent_completed", false)):
		return ""
	var own: Variant = item.get("own_score", item.get("ownScore"))
	var other: Variant = item.get("opponent_score", item.get("opponentScore"))
	var them: String = str(int(other)) if other != null else ("?" if bool(item.get("opponent_completed", false)) else "—")
	return "%s – %s" % [str(int(own)) if own != null else "—", them]


func _notice(key: String, action_key: String, action: Callable) -> void:
	var card := GradientCard.new(T.gm_card(T.GM_BORDER, T.GM_NEON_PURPLE, 0.0, 18.0), Vector4(16, 16, 16, 16))
	card.name = "Notice"
	_state.add_child(card)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", T.px(10))
	card.content.add_child(column)
	var text: Label = T.label(card, key, 15.0, T.GM_TEXT, 0.6)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(text)
	if action.is_valid():
		var button: NeonButton = GameModesKit.primary_button(action_key, 50)
		button.name = "NoticeAction"
		button.pressed.connect(action)
		column.add_child(button)


func _open_friend_select() -> void:
	_select_mode = true
	_rebuild()


func _friend_select() -> void:
	var title: Label = T.label(self, "OS23_SELECT_FRIEND", 20.0, T.GM_TEXT, 1.0)
	_state.add_child(title)
	var generation: int = _generation
	var loading: Label = T.label(self, "OS19_LOADING", 14.0, T.GM_TEXT_SECONDARY)
	_state.add_child(loading)
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/friends" + OnlineService.query({"sort": "online"}))
	if generation != _generation:
		return
	loading.queue_free()
	if not reply.ok() or not reply.data is Dictionary:
		_notice(_error_key(reply.code), "OS19_RETRY", _rebuild)
		return
	render_friends(reply.data.get("items", []))


func render_friends(items: Array) -> void:
	var shown: int = 0
	for item: Variant in items:
		if not item is Dictionary:
			continue
		var player_id: String = PlayerIdentity.clean(item.get("id", item.get("player_id")))
		var card := GradientCard.new(T.gm_card(Color(T.GM_NEON_PURPLE, 0.7), T.GM_BORDER, 0.1, 18.0), Vector4(12, 10, 12, 10))
		card.name = "FriendCard"
		_state.add_child(card)
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", T.px(10))
		card.content.add_child(row)
		row.add_child(AiBattleUi.avatar(ProgressionDashboardView.avatar_texture(
			str(item.get("avatar_id", item.get("avatarId", "")))), 44, T.GM_NEON_PURPLE))
		var lines := VBoxContainer.new()
		lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lines.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(lines)
		var friend_name: Label = T.label(card, _name(item), 16.0, T.GM_TEXT, 1.0)
		friend_name.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		friend_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		lines.add_child(friend_name)
		lines.add_child(T.label(card, tr("OS22_LEVEL") % int(item.get("level", 1)), 12.0, T.GM_TEXT_SECONDARY))
		if not player_id.is_empty():
			_small(row, "OS23_CHALLENGE", true, _choose_rules.bind(player_id, _name(item)))
		shown += 1
	if shown == 0:
		_notice("OS22_EMPTY_FRIENDS", "", Callable())


## Select Friend -> Match Setup -> Send Invitation.
func _choose_rules(player_id: String, friend_name: String) -> void:
	MatchSetupSheet.present(self, MatchSetupSheet.Kind.DUEL, friend_name).confirmed.connect(_invite.bind(player_id))


func _invite(rules: Dictionary, player_id: String) -> void:
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/duels/invite", HTTPClient.METHOD_POST, {
		"player_id": player_id, "rules": rules,
	})
	if generation != _generation:
		return
	if not reply.ok():
		_set_status(_error_key(reply.code))
		return
	_select_mode = false
	_tab = INVITES_TAB
	_rebuild()


func _start_duel(id: String) -> void:
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api(
		"/duels/" + id.uri_encode() + "/start", HTTPClient.METHOD_POST, {})
	if generation != _generation:
		return
	if not reply.ok() or not reply.data is Dictionary:
		_set_status(_error_key(reply.code))
		return
	if not SceneRouter.ranked(reply.data):
		_set_status("OS10_TICKET_INVALID")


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
		_set_status(_error_key(reply.code))
		return
	_rebuild()


func _sign_in() -> void:
	if OnlineService.enabled("FEATURE_USERNAME_AUTH"):
		SceneRouter.auth(&"sign_in")
		return
	var generation: int = _generation
	if await OnlineService.sign_in() and generation == _generation:
		_rebuild()


func _icon(id: String, logical_edge: float) -> TextureRect:
	var art: TextureRect = T.icon("", logical_edge)
	art.name = "Icon_" + id
	art.texture = _art(id)
	return art


func _art(id: String) -> Texture2D:
	for directory: String in [ASSET_DIR, STATS_DIR]:
		var path: String = directory + id + ".svg"
		if ResourceLoader.exists(path):
			return ResourceLoader.load(path) as Texture2D
	return null


func _name(item: Dictionary) -> String:
	return PlayerIdentity.display_name(item)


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
