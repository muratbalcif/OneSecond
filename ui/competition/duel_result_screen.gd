extends SafeScreen

## Duel result in the Duels neon style. While the opponent has not finished, a waiting view polls /duels/:id and
## turns into the result by itself: outcome, both scores, a comparison and the SC reward. Every number and the
## winner come from the server; a value it does not have (a forfeited opponent) shows as "—".

const T = preload("res://ui/design_system/arena_premium_theme.gd")

const POLL_FIRST_SECONDS: float = 3.0
const POLL_MAX_SECONDS: float = 20.0
const POLL_BACKOFF: float = 1.4
## Failed polls in a row before the waiting view mentions the connection.
const FAILURES_BEFORE_HINT: int = 3

var duel_id: String = ""
## API seam: defaults to OnlineService.call_api; tests pass a fake with the same signature.
var api: Callable
var _title: Label
var _timer: Timer
var _waiting: bool = false
var _busy: bool = false
var _acting: bool = false
var _delay: float = POLL_FIRST_SECONDS
var _failures: int = 0
var _body: VBoxContainer
var _status: Label
var _generation: int


func _ready() -> void:
	super()
	if not api.is_valid():
		api = OnlineService.call_api
	_timer = Timer.new()
	_timer.name = "PollTimer"
	_timer.one_shot = true
	_timer.timeout.connect(_poll)
	add_child(_timer)
	AppState.foreground_changed.connect(_foreground)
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
	_title = _text(top, "OS23_RESULT_TITLE", 24.0, T.GM_TEXT, 1.0)
	_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
	_body = _column(scroll, 10)
	_body.name = "ResultBody"
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_load()


func handle_back() -> void:
	SceneRouter.duels_dashboard()


func _clear() -> void:
	_waiting = false
	_timer.stop()
	_title.text = "OS23_RESULT_TITLE"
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
	var reply: OnlineHttp.Reply = await api.call("/duels/" + duel_id.uri_encode())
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
	var rounds: int = int(data.get("rounds", RankedCatalog.ROUND_COUNT))
	if bool(data.get("can_start", false)):
		_notice("OS23_READY", tr("OS23_ROUNDS_INFO") % rounds)
		_body.add_child(QuickHelpSheet.pre_match_button(self))
		_primary("OS23_PLAY_NOW", _start)
		_back_button()
		return
	if is_waiting(data):
		_show_waiting(data)
		return
	if str(data.get("outcome", "")).to_upper() == "NO_CONTEST" or str(data.get("state", "")).to_upper() == "EXPIRED":
		_notice("DUEL_EXPIRED_TITLE", tr("DUEL_EXPIRED_BODY"))
		if bool(data.get("can_rematch", false)):
			_primary("OS10_REMATCH", _rematch, "")
		_back_button()
		return
	if data.get("outcome") == null:
		_notice("OS10_DUEL_UNAVAILABLE", "")
		_back_button()
		return
	_outcome_card(data)
	_reward(_stats(data, "rewards"))
	_comparison(_stats(data, "own_stats"), _stats(data, "opponent_stats"), rounds)
	if bool(data.get("can_rematch", false)):
		_primary("OS10_REMATCH", _rematch, "")
	var opponent: Dictionary = _opponent(data)
	var opponent_id: String = PlayerIdentity.clean(opponent.get("id"))
	if not opponent_id.is_empty():
		_secondary("OS10_PUBLIC_PROFILE", SceneRouter.friends_dashboard.bind(opponent_id))
	_back_button()


## This player is done and the server has no result yet. `own_score` rules out the opposite case, where the
## opponent finished first and this player's own run is still open.
static func is_waiting(data: Dictionary) -> bool:
	return data.get("outcome") == null and (bool(data.get("opponent_pending", false))
		or (str(data.get("state", "")).to_upper() == "WAITING_FOR_OPPONENT" and _own_score(data) != null))


static func _own_score(data: Dictionary) -> Variant:
	return data.get("own_score", data.get("ownScore"))


# ------------------------------------------------------------------ waiting for the opponent

func _show_waiting(data: Dictionary) -> void:
	_waiting = true
	_delay = POLL_FIRST_SECONDS
	_failures = 0
	_title.text = "DUEL_WAIT_HEADER"
	var opponent: Dictionary = _opponent(data)
	var me: Dictionary = AiBattleUi.player_identity()
	var sides: HBoxContainer = _sides(_body)
	var own: VBoxContainer = _side(sides, "OwnSide", me["texture"], str(me["name"]), T.GM_CYAN, true)
	_text(own, "DUEL_WAIT_YOUR_SCORE", 12.0, T.GM_TEXT_SECONDARY, 0.5)
	_score(own, _own_score(data), T.GM_CYAN)
	_versus(sides)
	var other: VBoxContainer = _side(sides, "OpponentSide", _avatar(opponent), PlayerIdentity.display_name(opponent),
		T.GM_NEON_PURPLE, false)
	_text(other, "DUEL_WAIT_STATUS", 12.0, T.GM_TEXT_SECONDARY, 0.5).name = "OpponentStatus"
	var clock: TextureRect = _art("res://assets/statistics/st_stopwatch.svg", 34)
	clock.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER
	other.add_child(clock)
	var ring := WaitingRing.new()
	_body.add_child(ring)
	_text(_body, "DUEL_WAIT_TITLE", 22.0, T.GM_TEXT, 1.0).name = "WaitingTitle"
	_text(_body, "DUEL_WAIT_BODY", 14.0, T.GM_TEXT_SECONDARY, 0.3)
	var info := GradientCard.new(T.gm_card(T.GM_BORDER, T.GM_BORDER, 0.0, 14.0), Vector4(14, 10, 14, 10))
	_body.add_child(info)
	var note: Label = _text(info.content, "DUEL_WAIT_INFO", 12.5, T.GM_TEXT_SECONDARY)
	note.name = "WaitingInfo"
	_back_button()
	# Recovery only: shown after several failed checks in a row.
	var retry := _secondary("DUEL_WAIT_CHECK", _check_now)
	retry.name = "CheckNow"
	retry.visible = false
	_schedule()


func _schedule() -> void:
	if not _waiting or not AppState.foreground:
		return
	_timer.start(_delay)
	_delay = minf(_delay * POLL_BACKOFF, POLL_MAX_SECONDS)


## One request at a time. A failed check keeps the waiting view: only the server can end a duel.
func _poll() -> void:
	if not _waiting or _busy:
		return
	_timer.stop()
	_busy = true
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await api.call("/duels/" + duel_id.uri_encode())
	_busy = false
	if generation != _generation or not is_inside_tree():
		return
	if reply.ok() and reply.data is Dictionary:
		if not is_waiting(reply.data):
			render(reply.data)
			return
		_failures = 0
	elif reply.status in [403, 404]:
		_generation += 1
		_clear()
		_notice("OS10_DUEL_UNAVAILABLE", "")
		_back_button()
		return
	else:
		_failures += 1
	var trouble: bool = _failures >= FAILURES_BEFORE_HINT
	(_body.find_child("WaitingInfo", true, false) as Label).text = "DUEL_WAIT_CONNECTION" if trouble else "DUEL_WAIT_INFO"
	(_body.find_child("CheckNow", true, false) as Control).visible = trouble
	_schedule()


func _check_now() -> void:
	_delay = POLL_FIRST_SECONDS
	_poll()


func _foreground(active: bool) -> void:
	if not active:
		_timer.stop()
	elif _waiting:
		_check_now()


## Slow arc around a gamepad: shows the screen is alive without a full-page spinner.
class WaitingRing extends Control:
	var _angle: float = -PI * 0.5

	func _init() -> void:
		name = "WaitingRing"
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size.y = T.px(112)
		var art := TextureRect.new()
		art.texture = load("res://assets/statistics/st_gamepad.svg")
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(art)
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, T.px(24))
		set_process(not T.reduced_motion())

	func _process(delta: float) -> void:
		_angle = fmod(_angle + delta * 1.6, TAU)
		queue_redraw()

	func _draw() -> void:
		var radius: float = size.y * 0.5 - T.px(4)
		draw_arc(size * 0.5, radius, 0.0, TAU, 72, Color(T.GM_NEON_PURPLE, 0.3), T.px(3), true)
		draw_arc(size * 0.5, radius, _angle, _angle + 1.7, 32, T.GM_CYAN, T.px(3), true)


# ------------------------------------------------------------------ result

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
	var decided: bool = str(data["outcome"]).to_upper() in ["WIN", "FORFEIT_WIN"]
	var won: bool = decided and str(data.get("winner_id", "")) == str(OnlineService.player.get("id", ""))
	if decided:
		title = "OS23_VICTORY" if won else "OS23_DEFEAT"
		accent = T.GM_MINT if won else T.GM_PINK
	var column: VBoxContainer = _column(_body, 6)
	column.name = "OutcomeCard"
	if won:
		column.add_child(_art("res://assets/arena/leaderboard_trophy.svg", 64))
	else:
		column.add_child(_art("res://assets/arena/duel_swords.svg", 52))
	_text(column, title, 34.0, accent, 1.2).name = "Outcome"
	if str(data["outcome"]).to_upper() == "FORFEIT_WIN":
		_text(column, "DUEL_FORFEIT_WON" if won else "DUEL_FORFEIT_LOST", 13.5, T.GM_TEXT_SECONDARY).name = "OutcomeDetail"
	var sides: HBoxContainer = _sides(column)
	var me: Dictionary = AiBattleUi.player_identity()
	var opponent: Dictionary = _opponent(data)
	_score(_side(sides, "OwnSide", me["texture"], str(me["name"]), T.GM_CYAN, won), _own_score(data), T.GM_CYAN)
	_versus(sides)
	_score(_side(sides, "OpponentSide", _avatar(opponent), PlayerIdentity.display_name(opponent), T.GM_PINK,
		decided and not won), data.get("opponent_score", data.get("opponentScore")), T.GM_PINK)
	GameModesKit.enter(column)


func _reward(rewards: Dictionary) -> void:
	if int(rewards.get("total_sc", 0)) <= 0:
		return
	var card := GradientCard.new(T.gm_card(T.GM_GOLD, T.GM_NEON_PURPLE, 0.0, 16.0), Vector4(14, 10, 14, 10))
	card.name = "RewardCard"
	_body.add_child(card)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(10))
	card.content.add_child(row)
	row.add_child(T.icon("coin", 28))
	var caption: Label = _text(row, "DUEL_REWARD", 15.0, T.GM_TEXT, 0.7)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var amount: Label = _text(row, tr("OS23_REWARD") % int(rewards["total_sc"]), 20.0, T.GM_GOLD, 1.0)
	amount.name = "Reward"
	amount.autowrap_mode = TextServer.AUTOWRAP_OFF


func _avatar(opponent: Dictionary) -> Texture2D:
	return ProgressionDashboardView.avatar_texture(str(opponent.get("avatar_id", opponent.get("avatarId", ""))))


func _sides(parent: Node) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "Sides"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(8))
	parent.add_child(row)
	return row


func _versus(row: HBoxContainer) -> void:
	var versus: Label = _text(row, "OS23_VS", 24.0, T.GM_NEON_PURPLE, 1.0)
	versus.autowrap_mode = TextServer.AUTOWRAP_OFF


## Player card: avatar, name and whatever the caller adds below. `lit` marks the winner (or this player while waiting).
func _side(row: HBoxContainer, node_name: String, texture: Texture2D, display: String, accent: Color, lit: bool) -> VBoxContainer:
	var card := GradientCard.new(T.gm_card(Color(accent, 1.0 if lit else 0.4), Color(accent, 0.8 if lit else 0.3),
		0.2 if lit else 0.0, 16.0), Vector4(8, 12, 8, 10))
	card.name = node_name
	row.add_child(card)
	var column: VBoxContainer = _column(card.content, 4)
	column.add_child(AiBattleUi.avatar(texture, 64, accent))
	var name_label: Label = _text(column, display, 14.0, T.GM_TEXT, 0.7)
	name_label.name = "Name"
	name_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return column


func _score(column: VBoxContainer, score: Variant, color: Color) -> void:
	var value: Label = _text(column, number(score), 32.0, color, 1.0)
	value.name = "Score"
	ArcadeTypography.use_tabular(value)


func _art(path: String, edge: float) -> TextureRect:
	var art: TextureRect = T.icon("", edge)
	art.texture = load(path)
	art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return art


## metric | own | opponent, one row per metric.
func _comparison(own: Dictionary, other: Dictionary, rounds: int) -> void:
	if own.is_empty() and other.is_empty():
		return
	var card := GradientCard.new(T.gm_card(T.GM_BORDER, T.GM_BORDER, 0.0, 16.0), Vector4(14, 10, 10, 10))
	card.name = "Comparison"
	_body.add_child(card)
	var column: VBoxContainer = _column(card.content, 8)
	for metric: Array in [
		["Correct", "st_check", "DU_STAT_CORRECT", number(own.get("correct")), number(other.get("correct"))],
		["Wrong", "st_cross", "DU_STAT_WRONG", number(wrong(own, rounds)), number(wrong(other, rounds))],
		["Timeouts", "st_stopwatch", "DU_STAT_TIMEOUTS", number(own.get("timeouts")), number(other.get("timeouts"))],
		["Reaction", "st_reaction", "OS37_STAT_REACTION", _reaction(own), _reaction(other)],
	]:
		var row := HBoxContainer.new()
		row.name = metric[0]
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", T.px(8))
		column.add_child(row)
		row.add_child(_art("res://assets/statistics/%s.svg" % metric[1], 22))
		var caption: Label = _text(row, metric[2], 13.5, T.GM_TEXT_SECONDARY, 0.5)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_value(row, "Own", metric[3], T.GM_CYAN)
		_value(row, "Opponent", metric[4], T.GM_PINK)


func _value(row: Container, node_name: String, text: String, color: Color) -> void:
	var value: Label = _text(row, text, 16.0, color, 1.0)
	value.name = node_name
	value.autowrap_mode = TextServer.AUTOWRAP_OFF
	value.custom_minimum_size.x = T.px(74)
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
	var button: NeonButton = GameModesKit.primary_button(key, 54, glyph)
	button.pressed.connect(action)
	_body.add_child(button)


func _secondary(key: String, action: Callable) -> NeonButton:
	var button := NeonButton.new(key, T.gm_secondary_button(), 46)
	button.name = "Action_" + key
	button.set_ink(T.GM_TEXT)
	button.pressed.connect(action)
	_body.add_child(button)
	return button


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
	if _acting:
		return
	_acting = true
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await api.call(
		"/duels/" + duel_id.uri_encode() + "/start", HTTPClient.METHOD_POST, {})
	_acting = false
	if generation != _generation:
		return
	if not reply.ok() or not reply.data is Dictionary:
		_set_status("OS10_REQUEST_FAILED")
		return
	if not SceneRouter.ranked(reply.data):
		_set_status("OS10_TICKET_INVALID")


func _rematch() -> void:
	if _acting:
		return
	_acting = true
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await api.call(
		"/duels/" + duel_id.uri_encode() + "/rematch", HTTPClient.METHOD_POST, {})
	_acting = false
	if generation != _generation:
		return
	if not reply.ok():
		_set_status("OS10_REQUEST_FAILED")
		return
	SceneRouter.duels_dashboard()
