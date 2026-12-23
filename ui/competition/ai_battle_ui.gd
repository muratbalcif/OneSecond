class_name AiBattleUi
extends RefCounted

## OS-37 shared pieces for the AI Battle, matchmaking, battle HUD and result screens.

const T = preload("res://ui/design_system/arena_premium_theme.gd")

## Reference palette (§design).
const BG: Color = Color("#0C1020")
const SURFACE: Color = Color("#191F33")
const SURFACE_2: Color = Color("#20263D")
const BORDER: Color = Color("#343B61")
const CYAN: Color = Color("#22E6EF")
const MINT: Color = Color("#5EE8B1")
const PURPLE: Color = Color("#7954E8")
const TEXT: Color = Color("#FFFFFF")
const TEXT_2: Color = Color("#C2C9E2")

const ART: Dictionary = {"easy": "bot_pixel", "normal": "bot_nova", "hard": "bot_cyber", "expert": "bot_phantom",
	"legendary": "bot_omega"}
const ICONS: Dictionary = {"easy": "ic_shield", "normal": "ic_bolt", "hard": "ic_flame", "expert": "ic_crown",
	"legendary": "ic_skull"}


static func color(difficulty: String) -> Color:
	return Color(str(AiBots.profile(difficulty)["color"]))


static func difficulty_key(difficulty: String) -> String:
	return "OS37_DIFF_%s" % difficulty.to_upper()


static func bot_name(difficulty: String) -> String:
	return str(AiBots.profile(difficulty)["name"])


## "650 – 1,200 ms" and "55 – 70%" straight from the bot table.
static func reaction_text(difficulty: String) -> String:
	var ms: Array = AiBots.profile(difficulty)["reaction_ms"]
	return "%s – %s ms" % [_grouped(int(ms[0])), _grouped(int(ms[1]))]


static func accuracy_text(difficulty: String) -> String:
	var acc: Array = AiBots.profile(difficulty)["accuracy"]
	return "%d – %d%%" % [roundi(float(acc[0]) * 100.0), roundi(float(acc[1]) * 100.0)]


static func _grouped(value: int) -> String:
	return str(value) if value < 1000 else "%d,%03d" % [value / 1000, value % 1000]


## Local player's name and avatar from the progression profile.
static func player_identity() -> Dictionary:
	var profile: Dictionary = {}
	if ProgressionService.progression != null:
		profile = ProgressionService.progression.data.get("profile", {})
	var display: String = OnlineService.account_name()
	if display.is_empty():
		display = str(profile.get("display_name", ""))
	return {"name": display if not display.is_empty() else TranslationServer.translate("OS30_LOCAL_PLAYER"),
		"texture": ProgressionDashboardView.avatar_texture(str(profile.get("avatar_id", "")))}


## Round avatar on a coloured ring.
static func avatar(texture: Texture2D, logical_edge: float, ring: Color) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.custom_minimum_size = Vector2.ONE * T.px(logical_edge)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var style := StyleBoxFlat.new()
	style.bg_color = SURFACE_2
	style.border_color = ring
	style.set_border_width_all(maxi(3, T.px(1.6)))
	style.set_corner_radius_all(T.px(logical_edge))
	style.shadow_color = Color(ring, 0.45)
	style.shadow_size = T.px(5)
	style.set_content_margin_all(T.px(3))
	frame.add_theme_stylebox_override("panel", style)
	var art := TextureRect.new()
	art.name = "Art"
	art.texture = texture
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(art)
	return frame


static func bot_avatar(difficulty: String, logical_edge: float) -> PanelContainer:
	var item := avatar(T.texture(str(ART.get(difficulty, "bot_nova"))), logical_edge, color(difficulty))
	item.name = "BotAvatar"
	return item


## Small "AI" tag so a bot opponent can never be mistaken for a person.
static func ai_tag(host: Control) -> PanelContainer:
	var pill := StatusPill.new("OS37_AI_TAG", Color(CYAN, 0.18), CYAN, CYAN, T.GAME_TYPE["ai_badge"])
	pill.name = "AiTag"
	pill.label.add_theme_font_override("font", T.font(host, 1.0))
	return pill


## Battle top panel: player | VS + round | opponent. Children named for live updates and tests.
static func scoreboard(host: Control, difficulty: String) -> GradientCard:
	var card := GradientCard.new({"radius": 16.0, "border_width": 1.3, "fill_a": SURFACE_2, "fill_b": SURFACE,
		"gradient_angle": 0.0, "border_a": CYAN, "border_b": color(difficulty), "glow_color": Color(CYAN, 0.25),
		"glow_size": 5.0, "inner_glow": 0.2}, Vector4(10, 8, 10, 8))
	card.name = "BattleScoreboard"
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(6))
	card.content.add_child(row)
	var me: Dictionary = player_identity()
	row.add_child(_side(host, "Player", me["texture"], str(me["name"]), CYAN, false))
	var middle := VBoxContainer.new()
	middle.name = "Middle"
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.alignment = BoxContainer.ALIGNMENT_CENTER
	middle.add_theme_constant_override("separation", T.px(2))
	row.add_child(middle)
	var vs := T.label(host, "OS37_VS", T.GAME_TYPE["versus"], TEXT, 1.0)
	vs.name = "Versus"
	vs.add_theme_font_override("font", T.font(host, 1.0, true))
	vs.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	middle.add_child(vs)
	var round_label := T.label(host, "", T.GAME_TYPE["round"], TEXT_2, 0.6)
	round_label.name = "RoundLabel"
	round_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	middle.add_child(round_label)
	row.add_child(_side(host, "Bot", T.texture(str(ART.get(difficulty, "bot_nova"))), bot_name(difficulty),
		color(difficulty), true))
	return card


## One side of the top panel: avatar and large score on top, the full-width name (and AI tag) beneath, so names
## get the whole side width and long ones end in an ellipsis instead of pushing the layout.
static func _side(host: Control, node_name: String, texture: Texture2D, display: String, ring: Color,
		is_bot: bool) -> VBoxContainer:
	var side := VBoxContainer.new()
	side.name = node_name
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.size_flags_stretch_ratio = 1.0
	side.add_theme_constant_override("separation", T.px(2))
	var align: BoxContainer.AlignmentMode = BoxContainer.ALIGNMENT_END if is_bot else BoxContainer.ALIGNMENT_BEGIN
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.alignment = align
	top.add_theme_constant_override("separation", T.px(8))
	var face := avatar(texture, 38, ring)
	var score := T.label(host, "0", T.GAME_TYPE["score"], ring, 1.2)
	score.name = "Score"
	score.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if is_bot:
		top.add_child(score)
		top.add_child(face)
	else:
		top.add_child(face)
		top.add_child(score)
	side.add_child(top)
	var name_row := HBoxContainer.new()
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_row.alignment = align
	name_row.add_theme_constant_override("separation", T.px(4))
	var name_label := T.label(host, display, T.GAME_TYPE["name"], TEXT_2, 0.5)
	name_label.name = "Name"
	name_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.clip_text = true
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if is_bot else HORIZONTAL_ALIGNMENT_LEFT
	if is_bot:
		name_row.add_child(ai_tag(host))
	name_row.add_child(name_label)
	side.add_child(name_row)
	return side


static func set_scores(card: GradientCard, player: int, bot: int, round_id: int, rounds: int) -> void:
	(card.find_child("Player", true, false).find_child("Score", true, false) as Label).text = str(player)
	(card.find_child("Bot", true, false).find_child("Score", true, false) as Label).text = str(bot)
	(card.find_child("RoundLabel", true, false) as Label).text = TranslationServer.translate("OS37_ROUND_OF") % [round_id, rounds]


## Online + signed in: server bot session (seeded, stats and capped XP kept server-side).
## Offline, signed out or any server error: a purely local battle with a device seed.
static func open_battle(difficulty: String, api: Callable, rules: Dictionary = {}) -> RankedTicket:
	if OnlineService.enabled("FEATURE_AI_BATTLE") and not OnlineService.player.is_empty():
		var body: Dictionary = {"difficulty": difficulty, "idempotency_key": "ai" + Crypto.new().generate_random_bytes(12).hex_encode()}
		if not rules.is_empty():
			body["rules"] = rules
		var reply: OnlineHttp.Reply = await api.call("/matchmaking/ai-sessions", HTTPClient.METHOD_POST, body)
		if reply.ok() and reply.data is Dictionary:
			var ticket: RankedTicket = await start_session(reply.data, api)
			if ticket != null:
				return ticket
	return RankedTicket.local_ai(Crypto.new().generate_random_bytes(16).hex_encode(), difficulty, "",
		MatchRules.full(rules if not rules.is_empty() else MatchRules.make()))


## Bot session from the server (direct AI Battle or matchmaking fallback) -> local catalog runner.
static func start_session(session: Dictionary, api: Callable) -> RankedTicket:
	var id: String = str(session.get("id", ""))
	var opponent: Dictionary = session.get("opponent", {}) if session.get("opponent") is Dictionary else {}
	var started: OnlineHttp.Reply = await api.call("/matchmaking/sessions/%s/start" % id, HTTPClient.METHOD_POST, {})
	if not started.ok():
		return null
	return RankedTicket.local_ai(str(session.get("seed", "")), str(opponent.get("difficulty", "")), id,
		MatchRules.parse(session.get("rules")))


## Server decides when the server is reachable; offline uses the last server answer (debug builds: on).
static func available(source: AiBattleStore) -> bool:
	if OnlineService.has_feature("FEATURE_AI_BATTLE"):
		var on: bool = OnlineService.enabled("FEATURE_AI_BATTLE")
		if bool(source.data["server_flag"]) != on:
			source.data["server_flag"] = on
			source.save()
		return on
	return bool(source.data["server_flag"]) or OS.is_debug_build()
