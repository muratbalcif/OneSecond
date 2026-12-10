extends SafeScreen

## OS-37 AI Battle result: outcome, both avatars, comparative score, accuracy, average reaction, successful
## rounds, earned XP and the three follow-ups. The opponent is always labelled as AI, and the screen says
## that nothing ranked changed. Stats are recorded exactly once per battle id (local), and the server
## session (when there is one) decides the capped XP idempotently.

const T = preload("res://ui/design_system/arena_premium_theme.gd")
const UI = preload("res://ui/competition/ai_battle_ui.gd")

## From the battle runner: battle_id, session_id, seed, difficulty, player{}, bot{}, outcome, rounds.
var result: Dictionary = {}
var api: Callable
var store: AiBattleStore
var xp_awarded: int = 0
var _body: VBoxContainer
var _xp_label: Label
var _busy: bool


func _ready() -> void:
	super()
	if not api.is_valid():
		api = OnlineService.call_api
	if store == null:
		store = AiBattleStore.new()
	if result.is_empty() or str(result.get("difficulty", "")) not in AiBots.DIFFICULTIES:
		SceneRouter.ai_battle.call_deferred()
		return
	var backdrop := PremiumBackdrop.new(&"arena")
	add_child(backdrop)
	move_child(backdrop, _background.get_index() + 1)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	refresh_cosmetic_background()
	content.add_theme_constant_override("separation", T.px(6))
	CompetitionPremium.header(content, "OS37_RESULT_TITLE", handle_back)
	var scroll := ScrollContainer.new()
	scroll.name = "ResultScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	content.add_child(scroll)
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, T.px(5))
	scroll.add_child(pad)
	_body = VBoxContainer.new()
	_body.name = "ResultBody"
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", T.px(10))
	pad.add_child(_body)
	_build()
	_record()


func handle_back() -> void:
	SceneRouter.competition()


func refresh_cosmetic_background() -> void:
	if is_instance_valid(_background):
		_background.set_palette(Color("#090A11") if SettingsService.high_contrast else UI.BG)


static func outcome_key(outcome: String) -> String:
	match outcome:
		"WIN": return "OS37_VICTORY"
		"LOSS": return "OS37_DEFEAT"
	return "OS37_DRAW"


static func outcome_color(outcome: String) -> Color:
	match outcome:
		"WIN": return UI.MINT
		"LOSS": return Color("#FB527D")
	return Color("#FCD34D")


static func accuracy_text(side: Dictionary, rounds: int) -> String:
	return "%d%%" % roundi(float(side.get("correct", 0)) * 100.0 / maxi(1, rounds))


static func reaction_text(side: Dictionary) -> String:
	var ms: int = int(side.get("average_reaction_ms", -1))
	return "—" if ms < 0 else "%d ms" % ms


func _build() -> void:
	var outcome: String = str(result.get("outcome", "DRAW"))
	var difficulty: String = str(result["difficulty"])
	var player: Dictionary = result.get("player", {})
	var bot: Dictionary = result.get("bot", {})
	var rounds: int = int(result.get("rounds", AiBots.ROUNDS))
	var accent: Color = outcome_color(outcome)
	var hero := GradientCard.new({"radius": 18.0, "border_width": 1.5, "fill_a": Color(accent, 0.22).blend(UI.SURFACE_2),
		"fill_b": UI.SURFACE, "gradient_angle": 0.3, "border_a": accent, "border_b": UI.PURPLE,
		"glow_color": Color(accent, 0.4), "glow_size": 9.0, "rays": 0.06, "inner_glow": 0.3}, Vector4(12, 12, 12, 12))
	hero.name = "OutcomeCard"
	_body.add_child(hero)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", T.px(8))
	hero.content.add_child(column)
	var title := T.label(hero, outcome_key(outcome), 34.0, accent, 1.0)
	title.name = "Outcome"
	title.add_theme_font_override("font", T.font(hero, 1.0, true))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var faces := HBoxContainer.new()
	faces.name = "Faces"
	faces.mouse_filter = Control.MOUSE_FILTER_IGNORE
	faces.alignment = BoxContainer.ALIGNMENT_CENTER
	faces.add_theme_constant_override("separation", T.px(14))
	column.add_child(faces)
	var me: Dictionary = UI.player_identity()
	faces.add_child(_face(hero, "PlayerSide", me["texture"], str(me["name"]), int(player.get("score", 0)), UI.CYAN, false))
	var vs := T.label(hero, "OS37_VS", 24.0, UI.TEXT, 1.0)
	vs.add_theme_font_override("font", T.font(hero, 1.0, true))
	faces.add_child(vs)
	faces.add_child(_face(hero, "BotSide", T.texture(str(UI.ART[difficulty])), UI.bot_name(difficulty),
		int(bot.get("score", 0)), UI.color(difficulty), true))
	var stats := GradientCard.new(T.list_row(UI.BORDER, UI.PURPLE), Vector4(12, 8, 12, 8))
	stats.name = "Comparison"
	_body.add_child(stats)
	var grid := GridContainer.new()
	grid.name = "Grid"
	grid.columns = 3
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.add_theme_constant_override("h_separation", T.px(8))
	grid.add_theme_constant_override("v_separation", T.px(6))
	stats.content.add_child(grid)
	for row: Array in [["OS37_STAT_SCORE", str(player.get("score", 0)), str(bot.get("score", 0))],
			["OS37_STAT_ACCURACY", accuracy_text(player, rounds), accuracy_text(bot, rounds)],
			["OS37_STAT_REACTION", reaction_text(player), reaction_text(bot)],
			["OS37_STAT_ROUNDS", "%d/%d" % [int(player.get("correct", 0)), rounds], "%d/%d" % [int(bot.get("correct", 0)), rounds]]]:
		var name_label := T.label(stats, str(row[0]), 12.5, UI.TEXT_2)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(name_label)
		for index: int in [1, 2]:
			var value := T.label(stats, str(row[index]), 15.0, UI.CYAN if index == 1 else UI.color(difficulty), 1.0)
			value.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			value.custom_minimum_size.x = T.px(70)
			grid.add_child(value)
	var xp_row := HBoxContainer.new()
	xp_row.name = "XpRow"
	xp_row.alignment = BoxContainer.ALIGNMENT_CENTER
	xp_row.add_theme_constant_override("separation", T.px(8))
	_body.add_child(xp_row)
	xp_row.add_child(T.icon("star_gold", 20))
	_xp_label = T.label(_body, "", 15.0, Color("#FCD34D"), 1.0)
	_xp_label.name = "EarnedXp"
	xp_row.add_child(_xp_label)
	_set_xp(0)
	var note := T.label(_body, "OS37_NOT_RANKED_NOTE", 11.5, UI.TEXT_2)
	note.name = "NotRanked"
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(note)
	var rematch := HomeView.premium_play("OS37_REMATCH", 56, Color("#5EF2FF"), Color("#18C6E0"))
	rematch.name = "Rematch"
	rematch.pressed.connect(_rematch)
	_body.add_child(rematch)
	var others := HBoxContainer.new()
	others.name = "FollowUps"
	others.add_theme_constant_override("separation", T.px(8))
	_body.add_child(others)
	var find := CompetitionPremium.secondary_action("FindNewOpponent", "ic_search", "OS37_FIND_NEW_OPPONENT", _find_new)
	others.add_child(find)
	var back := CompetitionPremium.secondary_action("BackToArena", "arrow_right", "OS37_BACK_TO_ARENA", handle_back)
	others.add_child(back)


func _face(host: Control, node_name: String, texture: Texture2D, display: String, score: int, ring: Color,
		is_bot: bool) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.name = node_name
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", T.px(3))
	column.add_child(UI.avatar(texture, 66, ring))
	var name_label := T.label(host, display, 13.0, UI.TEXT, 0.6)
	name_label.name = "Name"
	name_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(name_label)
	if is_bot:
		var tag := UI.ai_tag(host)
		tag.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		column.add_child(tag)
	var value := T.label(host, str(score), 30.0, ring, 1.0)
	value.name = "Score"
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(value)
	return column


func _set_xp(value: int) -> void:
	xp_awarded = value
	if _xp_label != null:
		_xp_label.text = tr("OS37_EARNED_XP") % value


## Local stats once per battle id; online sessions let the server decide the capped XP first.
func _record() -> void:
	var today: String = Time.get_date_string_from_system(true)
	var session_id: String = str(result.get("session_id", ""))
	var server_xp: int = -1
	var outcome: String = str(result.get("outcome", "DRAW"))
	if not session_id.is_empty():
		var reply: OnlineHttp.Reply = await api.call("/matchmaking/sessions/%s/complete" % session_id,
			HTTPClient.METHOD_POST, _submission(result))
		if not is_inside_tree():
			return
		if reply.ok() and reply.data is Dictionary:
			server_xp = int(reply.data.get("xp_awarded", 0))
			outcome = str(reply.data.get("outcome", outcome))
	_set_xp(store.record(str(result.get("battle_id", "")), str(result["difficulty"]), outcome, today, server_xp))


static func _submission(data: Dictionary) -> Dictionary:
	var player: Dictionary = data.get("player", {})
	var body: Dictionary = {"score": int(player.get("score", 0)), "correct": int(player.get("correct", 0)),
		"incorrect": int(player.get("incorrect", 0)), "timeouts": int(player.get("timeouts", 0))}
	if int(player.get("average_reaction_ms", -1)) >= 0:
		body["average_reaction_ms"] = int(player["average_reaction_ms"])
	return body


func _rematch() -> void:
	if _busy:
		return
	_busy = true
	# A rematch keeps the same bot and match setup.
	var rules: Dictionary = MatchRules.parse(result.get("rules"))
	var ticket: RankedTicket = await UI.open_battle(str(result["difficulty"]), api, rules)
	if is_inside_tree():
		_busy = false
		SceneRouter.ai_match(ticket)


func _find_new() -> void:
	if OnlineService.enabled("FEATURE_QUICK_MATCH"):
		SceneRouter.matchmaking()
	else:
		SceneRouter.ai_battle()
