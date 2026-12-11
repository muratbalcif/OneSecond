extends SafeScreen

## Duel result in the Duels neon style: outcome, both players with their scores, a correct / wrong / timeout /
## reaction comparison and the SC reward. Every number comes from /duels/:id; a value the server does not
## have (a forfeited opponent) shows as "—".

const T = preload("res://ui/design_system/arena_premium_theme.gd")

var duel_id: String = ""
var _body: VBoxContainer
var _status: Label
var _generation: int


func _ready() -> void:
	super()
	GameModesKit.neon_background(self)
	var page := MarginContainer.new()
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var side: int = maxi(0, T.px(16) - INSET)
	page.add_theme_constant_override("margin_left", side)
	page.add_theme_constant_override("margin_right", side)
	content.add_child(page)
	var column: VBoxContainer = _column(page, 8)
	var top := HBoxContainer.new()
	top.name = "PageHeader"
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(top)
	top.add_child(GameModesKit.back_button(handle_back))
	var title: Label = _text(top, "OS23_RESULT_TITLE", 28.0, T.GM_TEXT, 1.0)
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Same width as the back button so the title stays centred.
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2.ONE * T.px(48)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(spacer)
	_status = _text(column, "", 14.0, T.GM_ERROR, 0.6)
	_status.name = "Status"
	_status.visible = false
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	column.add_child(scroll)
	_body = _column(scroll, 12)
	_body.name = "ResultBody"
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_load()


func handle_back() -> void:
	SceneRouter.duels_dashboard()


func _clear() -> void:
	_set_status("")
	for child: Node in _body.get_children():
		_body.remove_child(child)
		child.queue_free()


func _set_status(key: String) -> void:
	_status.text = key
	_status.visible = not key.is_empty()


func _load() -> void:
	_generation += 1
	_clear()
	if duel_id.is_empty():
		_notice("OS10_DUEL_UNAVAILABLE", "")
		_back_button()
		return
	var generation: int = _generation
	_text(_body, "OS19_LOADING", 14.0, T.GM_TEXT_SECONDARY)
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/duels/" + duel_id.uri_encode())
	if generation != _generation:
		return
	if not reply.ok() or not reply.data is Dictionary:
		_clear()
		_notice("OS10_REQUEST_FAILED", "")
		_primary("OS19_RETRY", _load, "")
		_back_button()
		return
	render(reply.data)


## Builds the screen from a /duels/:id document (public so tests and captures can feed server-shaped data).
func render(data: Dictionary) -> void:
	_generation += 1
	_clear()
	var own: Variant = data.get("own_score", data.get("ownScore"))
	var state: String = str(data.get("state", "")).to_upper()
	if bool(data.get("opponent_pending", false)) or state == "WAITING_FOR_OPPONENT":
		_notice("OS23_WAITING_OPPONENT", tr("OS23_YOUR_SCORE") % number(own))
		_primary("OS19_REFRESH", _load, "")
		_back_button()
		return
	var rounds: int = int(data.get("rounds", RankedCatalog.ROUND_COUNT))
	if bool(data.get("can_start", false)):
		_notice("OS23_READY", tr("OS23_ROUNDS_INFO") % rounds)
		_body.add_child(QuickHelpSheet.pre_match_button(self))
		_primary("OS23_PLAY_NOW", _start)
		_back_button()
		return
	if data.get("outcome") == null:
		_notice("OS10_DUEL_UNAVAILABLE", "")
		_back_button()
		return
	_outcome_card(data)
	_comparison(_stats(data, "own_stats"), _stats(data, "opponent_stats"), rounds)
	if bool(data.get("can_rematch", false)):
		_primary("OS10_REMATCH", _rematch, "")
	var opponent: Dictionary = _opponent(data)
	var opponent_id: String = PlayerIdentity.clean(opponent.get("id"))
	if not opponent_id.is_empty():
		_secondary("OS10_PUBLIC_PROFILE", SceneRouter.friends_dashboard.bind(opponent_id))
	_back_button()


## JSON numbers arrive as floats: "10", not "10.0".
static func number(value: Variant) -> String:
	return "—" if value == null else str(int(value))


## Every accepted duel has exactly `rounds` rounds, each correct, wrong or timed out.
static func wrong(stats: Dictionary, rounds: int) -> Variant:
	if stats.get("correct") == null or stats.get("timeouts") == null:
		return null
	return maxi(0, rounds - int(stats["correct"]) - int(stats["timeouts"]))


func _stats(data: Dictionary, key: String) -> Dictionary:
	return data[key] if data.get(key) is Dictionary else {}


func _opponent(data: Dictionary) -> Dictionary:
	return data["opponent"] if data.get("opponent") is Dictionary else {}


func _outcome_card(data: Dictionary) -> void:
	var title: String = "OS23_DRAW"
	var accent: Color = T.GM_GOLD
	if str(data["outcome"]).to_upper() in ["WIN", "FORFEIT_WIN"]:
		var won: bool = str(data.get("winner_id", "")) == str(OnlineService.player.get("id", ""))
		title = "OS23_VICTORY" if won else "OS23_DEFEAT"
		accent = T.GM_MINT if won else T.GM_PINK
	var card := GradientCard.new(T.gm_card(accent, T.GM_NEON_PURPLE, 0.3, 20.0), Vector4(14, 16, 14, 16))
	card.name = "OutcomeCard"
	_body.add_child(card)
	var column: VBoxContainer = _column(card.content, 14)
	_text(column, title, 34.0, accent, 1.0).name = "Outcome"
	var faces := HBoxContainer.new()
	faces.mouse_filter = Control.MOUSE_FILTER_IGNORE
	faces.add_theme_constant_override("separation", T.px(8))
	column.add_child(faces)
	var me: Dictionary = AiBattleUi.player_identity()
	var opponent: Dictionary = _opponent(data)
	_face(faces, "OwnSide", me["texture"], str(me["name"]), data.get("own_score", data.get("ownScore")), T.GM_CYAN)
	var versus: Label = _text(faces, "OS23_VS", 24.0, T.GM_GOLD, 1.0)
	versus.autowrap_mode = TextServer.AUTOWRAP_OFF
	_face(faces, "OpponentSide", ProgressionDashboardView.avatar_texture(
		str(opponent.get("avatar_id", opponent.get("avatarId", "")))), PlayerIdentity.display_name(opponent),
		data.get("opponent_score", data.get("opponentScore")), T.GM_PINK)
	var rewards: Dictionary = _stats(data, "rewards")
	if int(rewards.get("total_sc", 0)) > 0:
		_text(column, tr("OS23_REWARD") % int(rewards["total_sc"]), 20.0, T.GM_GOLD, 1.0).name = "Reward"


func _face(parent: Container, node_name: String, texture: Texture2D, display: String, score: Variant, ring: Color) -> void:
	var column: VBoxContainer = _column(parent, 4)
	column.name = node_name
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(AiBattleUi.avatar(texture, 72, ring))
	var name_label: Label = _text(column, display, 14.0, T.GM_TEXT, 0.7)
	name_label.name = "Name"
	name_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var value: Label = _text(column, number(score), 38.0, ring, 1.0)
	value.name = "Score"
	ArcadeTypography.use_tabular(value)


## own | metric | opponent, one row per metric.
func _comparison(own: Dictionary, other: Dictionary, rounds: int) -> void:
	if own.is_empty() and other.is_empty():
		return
	var card := GradientCard.new(T.gm_card(T.GM_BORDER, T.GM_NEON_PURPLE, 0.0, 18.0), Vector4(14, 14, 14, 14))
	card.name = "Comparison"
	_body.add_child(card)
	var column: VBoxContainer = _column(card.content, 12)
	for metric: Array in [
		["Correct", "st_check", "DU_STAT_CORRECT", number(own.get("correct")), number(other.get("correct"))],
		["Wrong", "st_cross", "DU_STAT_WRONG", number(wrong(own, rounds)), number(wrong(other, rounds))],
		["Timeouts", "st_stopwatch", "DU_STAT_TIMEOUTS", number(own.get("timeouts")), number(other.get("timeouts"))],
		["Reaction", "st_reaction", "OS37_STAT_REACTION", _reaction(own), _reaction(other)],
	]:
		var row := HBoxContainer.new()
		row.name = metric[0]
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(row)
		_value(row, "Own", metric[3], T.GM_CYAN)
		var icon: TextureRect = T.icon("", 22)
		icon.texture = load("res://assets/statistics/%s.svg" % metric[1])
		row.add_child(icon)
		var caption: Label = _text(row, metric[2], 13.0, T.GM_TEXT_SECONDARY, 0.5)
		caption.custom_minimum_size.x = T.px(88)
		_value(row, "Opponent", metric[4], T.GM_PINK)


func _value(row: Container, node_name: String, text: String, color: Color) -> void:
	var value: Label = _text(row, text, 18.0, color, 1.0)
	value.name = node_name
	value.autowrap_mode = TextServer.AUTOWRAP_OFF
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ArcadeTypography.use_tabular(value)


func _reaction(stats: Dictionary) -> String:
	return "—" if stats.get("reaction_ms") == null else "%d ms" % int(stats["reaction_ms"])


func _notice(title: String, detail: String) -> void:
	var card := GradientCard.new(T.gm_card(T.GM_GOLD, T.GM_NEON_PURPLE, 0.15, 18.0), Vector4(16, 20, 16, 20))
	card.name = "Notice"
	_body.add_child(card)
	var column: VBoxContainer = _column(card.content, 8)
	_text(column, title, 20.0, T.GM_TEXT, 1.0)
	if not detail.is_empty():
		_text(column, detail, 15.0, T.GM_TEXT_SECONDARY, 0.5)


func _primary(key: String, action: Callable, glyph: String = "play_solid") -> void:
	var button: NeonButton = GameModesKit.primary_button(key, 56, glyph)
	button.pressed.connect(action)
	_body.add_child(button)


func _secondary(key: String, action: Callable) -> void:
	var button := NeonButton.new(key, T.gm_secondary_button(), 48)
	button.name = "Action_" + key
	button.set_ink(T.GM_TEXT)
	button.pressed.connect(action)
	_body.add_child(button)


func _back_button() -> void:
	_secondary("OS23_BACK_DUELS", handle_back)


func _column(parent: Node, separation: float) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", T.px(separation))
	parent.add_child(column)
	return column


func _text(parent: Node, text: String, size: float, color: Color, weight: float = 0.0) -> Label:
	var item: Label = T.label(self, text, size, color, weight)
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(item)
	return item


func _start() -> void:
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api(
		"/duels/" + duel_id.uri_encode() + "/start", HTTPClient.METHOD_POST, {})
	if generation != _generation:
		return
	if not reply.ok() or not reply.data is Dictionary:
		_set_status("OS10_REQUEST_FAILED")
		return
	if not SceneRouter.ranked(reply.data):
		_set_status("OS10_TICKET_INVALID")


func _rematch() -> void:
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api(
		"/duels/" + duel_id.uri_encode() + "/rematch", HTTPClient.METHOD_POST, {})
	if generation != _generation:
		return
	if not reply.ok():
		_set_status("OS10_REQUEST_FAILED")
		return
	SceneRouter.duels_dashboard()
