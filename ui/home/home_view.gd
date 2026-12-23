class_name HomeView
extends VBoxContainer

## Home: fixed player toolbar (`header`), logo, Competition Arena, Play, Game Modes / Daily Challenge, quick actions,
## season, daily missions, Personal Best and Daily Streak. Every value is read from the existing services; this view
## never writes progress, rewards or SC.

const T = preload("res://ui/design_system/arena_premium_theme.gd")
## Streak milestones the progression service already celebrates (ProgressionService._present_changes).
const STREAK_MILESTONES: Array[int] = [3, 7, 14, 30, 60, 100]
const MAX_FLAMES: int = 7
const INK: Color = Color("#06201C")
## One corner radius for every card on the page.
const RADIUS: float = 16.0
## Card descriptions: brighter than the shared secondary text because they sit on tinted cards.
const DETAIL: Color = Color("#DDE2F4")

## A reopened Home reuses the season reply for this long instead of asking the server again.
const SEASON_CACHE_MS: int = 300_000

static var _season_cache: Dictionary = {}

## Built here, mounted by the menu screen above the scroll so it stays fixed.
var header: HBoxContainer
var play_button: NeonButton
var _play: Callable
var _starting: bool = false
var _brand: VBoxContainer
var _logo: Control
var _tagline: HBoxContainer
var _arena: GradientCard
var _feature_row: HBoxContainer
var _quick_row: HBoxContainer
var _notice: Label
var _season: GradientCard
var _season_player: String = "-"
var _mission_row: HBoxContainer
var _stats_row: HBoxContainer
var _wallet: PremiumWalletPill


# ---------------------------------------------------------------------------------------------------------
# Presentation rules (pure)
# ---------------------------------------------------------------------------------------------------------

## Flames show the climb to the next streak milestone (3, 7, 14...): one flame per day up to 7, then
## MAX_FLAMES proportional segments for the longer milestones. Past the last milestone every flame is lit.
static func streak_flames(streak: int) -> Dictionary:
	var next: int = -1
	for milestone: int in STREAK_MILESTONES:
		if streak < milestone:
			next = milestone
			break
	if next < 0:
		return {"count": MAX_FLAMES, "lit": MAX_FLAMES, "next": -1}
	var count: int = mini(next, MAX_FLAMES)
	var lit: int = streak if next <= MAX_FLAMES else floori(float(MAX_FLAMES) * streak / next)
	return {"count": count, "lit": clampi(lit, 0, count), "next": next}


## Today's local Daily Challenge, read the way the Missions screen reads it.
static func daily_state(data: Dictionary, challenge: DailyChallenge) -> Dictionary:
	var completed: bool = data.get("reward_ledger", {}).has("daily:%s:completion" % challenge.date)
	var best: int = int(data.get("daily_challenges", {}).get(challenge.id, -1))
	var state: StringName = &"completed" if completed else (&"in_progress" if best >= 0 else &"available")
	return {"state": state, "best": best, "earned": 1 if completed else 0, "required": 1}


## Personal Best for the player's selected mode and duration only; scores of other modes are never mixed in.
static func personal_best(configuration: RunConfiguration) -> Dictionary:
	var eligible: bool = configuration.snapshot().record_eligible
	var score: int = SaveService.store.best_for_mode(configuration.mode_id, configuration.duration_ms,
		configuration.selected_category) if eligible else 0
	var parts := PackedStringArray([TranslationServer.translate("MODE_" + String(configuration.mode_id).to_upper())])
	if configuration.mode_id != &"zen":
		parts.append(TranslationServer.translate(RoundDuration.label_key(configuration.duration_ms)))
	return {"score": score, "eligible": eligible, "label": " · ".join(parts)}


## OS-35 glossy mint pill shared with the OS-36 challenge screens. The button keeps `key` as its text
## (accessibility, tests) while a centred glyph and caption (`Face/Caption`) draw it.
static func premium_play(key: String, logical_height: float, fill_a: Color = Color("#00F5D4"),
		fill_b: Color = Color("#42F58D")) -> NeonButton:
	var button := NeonButton.new(key, {"radius": 34.0, "border_width": 1.6, "fill_a": fill_a,
		"fill_b": fill_b, "gradient_angle": 0.35, "border_a": Color("#B6FFF0"), "border_b": Color("#00CFE8"),
		"glow_color": Color("#21F2CC", 0.55), "glow_size": 12.0, "top_highlight": 0.45, "inner_glow": 0.3}, logical_height)
	button.ready.connect(func() -> void: button.set_ink(Color.TRANSPARENT), CONNECT_ONE_SHOT)
	var face := HBoxContainer.new()
	face.name = "Face"
	face.alignment = BoxContainer.ALIGNMENT_CENTER
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.add_theme_constant_override("separation", T.px(12))
	button.add_child(face)
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var glyph := T.icon("play_dark", 24)
	glyph.name = "Glyph"
	face.add_child(glyph)
	var caption := T.label(button, key, 31.0 if logical_height >= 66 else 23.0 if logical_height >= 60 else 19.0, INK, 1.0)
	caption.name = "Caption"
	caption.add_theme_font_override("font", T.font(button, 1.0, true))
	face.add_child(caption)
	return button


static func grouped(value: int) -> String:
	return WalletChip.grouped(value)


# ---------------------------------------------------------------------------------------------------------
# Layout
# ---------------------------------------------------------------------------------------------------------

func _init(play: Callable = Callable()) -> void:
	name = "HomeBody"
	_play = play
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", T.px(10))
	_header()
	_logo_hero()
	_subtitle()
	_arena_card()
	_play_button()
	_features()
	_quick_actions()
	_season_card()
	_missions()
	_stat_cards()


func _ready() -> void:
	OnlineService.changed.connect(_refresh_season)
	_refresh_season()
	if T.reduced_motion():
		return
	# Fade only: the cards sit in a container that may still move them. Taps work from the first frame.
	for index: int in get_child_count():
		var card := get_child(index) as Control
		card.modulate.a = 0.0
		var tween: Tween = card.create_tween()
		tween.tween_interval(0.025 * index)
		tween.tween_property(card, "modulate:a", 1.0, 0.18)


func _header() -> void:
	var domain: PlayerProgression = ProgressionService.progression
	var level: Dictionary = domain.level_progress()
	var row := HBoxContainer.new()
	header = row
	row.name = "HomeHeader"
	row.add_theme_constant_override("separation", T.px(8))
	var avatar := Button.new()
	avatar.name = "Avatar"
	avatar.flat = true
	avatar.text = ""
	avatar.tooltip_text = "NAV_PROFILE"
	avatar.accessibility_name = TranslationServer.translate("NAV_PROFILE")
	avatar.custom_minimum_size = Vector2.ONE * T.px(52)
	avatar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"focus"]:
		avatar.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	avatar.pressed.connect(SceneRouter.progression.bind(&"profile"))
	row.add_child(avatar)
	var face := TextureRect.new()
	face.name = "AvatarArt"
	var avatar_path: String = "res://assets/cosmetics/icons/%s.svg" % CosmeticService.loadout.avatar_id
	face.texture = load(avatar_path if ResourceLoader.exists(avatar_path)
		else "res://assets/cosmetics/icons/avatar_default.svg") as Texture2D
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	avatar.add_child(face)
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "top"]:
		face.set("offset_" + side, T.px(6))
	for side: String in ["right", "bottom"]:
		face.set("offset_" + side, -T.px(6))
	var ring := T.icon("avatar_ring", 52)
	ring.name = "AvatarRing"
	avatar.add_child(ring)
	ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", T.px(3))
	row.add_child(column)
	var player_name: String = OnlineService.account_name()
	if player_name.is_empty():
		player_name = str(domain.data["profile"].get("display_name", ""))
	var name_label := T.label(self, player_name if not player_name.is_empty() else "PROG_LOCAL_PLAYER", 15.0, T.TEXT, 1.0)
	name_label.name = "PlayerName"
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if not player_name.is_empty():
		name_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	column.add_child(name_label)
	var level_row := HBoxContainer.new()
	level_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	level_row.add_theme_constant_override("separation", T.px(6))
	column.add_child(level_row)
	var level_label := T.label(self, TranslationServer.translate("HOME_LEVEL") % int(level["level"]), 12.0, T.TEXT, 0.8)
	level_label.name = "Level"
	level_row.add_child(level_label)
	var xp := T.label(self, "", 11.0, T.TEXT_SECONDARY)
	xp.name = "Xp"
	xp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	xp.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	level_row.add_child(xp)
	var meter := PremiumProgressBar.new(5.0)
	meter.name = "XpBar"
	meter.glow = false
	meter.colors(T.PURPLE_LIGHT, T.PINK)
	column.add_child(meter)
	if int(level["required"]) > 0:
		meter.configure(int(level["earned"]), int(level["required"]))
		xp.text = TranslationServer.translate("HOME_XP") % [int(level["earned"]), int(level["required"])]
	else:
		meter.configure(1, 1)
		xp.text = TranslationServer.translate("OS35_MAX_LEVEL")
	row.add_child(NotificationBell.new()) # OS-40: hidden unless the inbox is available.
	_wallet = PremiumWalletPill.new()
	_wallet.name = "WalletPill"
	_wallet.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_wallet.add_pressed.connect(SceneRouter.shop_sc)
	row.add_child(_wallet)
	_refresh_wallet()
	CosmeticService.changed.connect(_refresh_wallet)


func _refresh_wallet() -> void:
	_wallet.set_balance(CosmeticService.wallet_balance())


func _logo_hero() -> void:
	_brand = _stack(self, -4)
	_brand.name = "Brand"
	_logo = Control.new()
	_logo.name = "LogoHero"
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_logo.custom_minimum_size.y = T.px(78)
	_brand.add_child(_logo)
	var glow := T.icon("home_logo_glow", 10)
	glow.name = "LogoGlow"
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	_logo.add_child(glow)
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glow.offset_left = -T.px(12)
	glow.offset_right = T.px(12)
	var art := T.icon("logo", 10)
	art.name = "Logo"
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo.add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _subtitle() -> void:
	var row := HBoxContainer.new()
	_tagline = row
	row.name = "Tagline"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(6))
	_brand.add_child(row)
	row.add_child(T.icon("sparkle", 13, T.CYAN))
	var tagline := T.label(self, "MENU_TAGLINE", 14.0, T.TEXT_SECONDARY, 0.5)
	tagline.name = "TaglineText"
	row.add_child(tagline)
	# Offline is shown, never hidden: local play keeps working, only online features wait.
	if OnlineService.configured() and OnlineService.state == OnlineService.State.DEGRADED:
		var offline := StatusPill.new(TranslationServer.translate("OS35_OFFLINE"), Color("#2A1830"), Color("#F052C6"),
			Color("#FFC2EC"), 10.0)
		offline.name = "OfflinePill"
		offline.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(offline)


## One calm card shell for the whole page: thin border, almost no glow.
static func _shell(fill_a: String, fill_b: String, border_a: Color, border_b: Color, extra: Dictionary = {}) -> Dictionary:
	var params: Dictionary = {"radius": RADIUS, "border_width": 1.0, "fill_a": Color(fill_a), "fill_b": Color(fill_b),
		"gradient_angle": 1.1, "border_a": border_a, "border_b": border_b, "inner_glow": 0.06}
	params.merge(extra, true)
	return params


static func _stack(parent: Container, gap: float) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", T.px(gap))
	parent.add_child(column)
	return column


static func _line(parent: Container, gap: float) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(gap))
	parent.add_child(row)
	return row


static func _text(parent: Container, node_name: String, text: String, logical: float, color: Color, weight: float = 0.0,
		wrap: bool = false) -> Label:
	var item := T.label(parent, text, logical, color, weight)
	item.name = node_name
	if wrap:
		item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		item.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	parent.add_child(item)
	return item


func _arena_card() -> void:
	_arena = GradientCard.new(_shell("#142A5C", "#2B1458", Color(T.CYAN, 0.8), Color(T.MAGENTA, 0.7), {"border_width": 1.4,
		"gradient_angle": 0.3, "spot_a": Color(T.PURPLE, 0.3), "spot_a_geo": Vector3(0.2, 0.5, 0.5)}), Vector4(12, 6, 14, 6))
	_arena.name = "Arena"
	_arena.custom_minimum_size.y = T.px(94)
	add_child(_arena)
	var row := _line(_arena.content, 12)
	row.add_child(IllustratedIcon.new("laurel_trophy", 76))
	var column := _stack(row, 4)
	_text(column, "Title", "HOME_ARENA", 20.5, T.TEXT, 1.0)
	_text(column, "Subtitle", "ARENA_RANKED_DESC", 13.0, T.TEXT_SECONDARY, 0.0, true)
	row.add_child(T.icon("chevron_right", 20))
	_arena.make_pressable("HOME_ARENA")
	_arena.pressed.connect(SceneRouter.competition)


func _play_button() -> void:
	var configuration: RunConfiguration = SceneRouter.preferred_configuration()
	var key: String = "ACTION_PLAY_PRACTICE" if configuration.personalized and configuration.mode_id == &"classic" else "ACTION_PLAY"
	play_button = premium_play(key, 60)
	play_button.name = "Play"
	play_button.surface.apply({"fill_a": Color("#1FE3D0"), "fill_b": Color("#3DE79A"), "border_width": 1.0,
		"border_a": Color("#8FF5E2"), "border_b": Color("#2CC9C9"), "glow_color": Color("#21F2CC", 0.22), "glow_size": 5.0,
		"top_highlight": 0.22, "inner_glow": 0.1})
	play_button.tooltip_text = TranslationServer.translate("QUICK_PLAY")
	play_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play_button.pressed.connect(_on_play)
	add_child(play_button)


## One run per tap: the button locks until the scene changes, so a double tap never starts two runs.
func _on_play() -> void:
	if _starting:
		return
	_starting = true
	play_button.disabled = true
	if _play.is_valid():
		_play.call()


func _features() -> void:
	_feature_row = _line(self, 10)
	_feature_row.name = "Features"
	var modes := _feature_card("GameModes", "home_controller", "HOME_GAME_MODES",
		_shell("#0F3442", "#101833", Color(T.CYAN, 0.75), Color(T.CYAN, 0.35)), SceneRouter.modes)
	_text(modes, "Subtitle", TranslationServer.translate("HOME_MODE_COUNT") % GameModeRegistry.CATALOG.size(), 13.0, DETAIL)
	var challenge := DailyChallenge.new(ProgressionClock.day(ProgressionService.clock.now()),
		SaveService.store.round_duration_ms, not SettingsService.one_handed)
	var daily: Dictionary = daily_state(ProgressionService.progression.data, challenge)
	var card := _feature_card("DailyChallenge", "home_calendar", "HOME_DAILY",
		_shell("#371A5C", "#1A1238", Color(T.MAGENTA, 0.75), Color(T.PURPLE_LIGHT, 0.35)), SceneRouter.progression.bind(&"daily"))
	var status_key: String = {&"available": "HOME_DAILY_DESC", &"in_progress": "OS35_DAILY_BEST",
		&"completed": "OS35_DAILY_DONE"}[daily["state"]]
	_text(card, "Status", TranslationServer.translate(status_key) % daily["best"] if daily["state"] == &"in_progress"
		else status_key, 13.0, T.MINT if daily["state"] == &"completed" else DETAIL, 0.0, true)
	if daily["state"] == &"available":
		_new_dot(_feature_row.get_node("DailyChallenge") as GradientCard)
	var progress := _line(card, 6)
	var bar := PremiumProgressBar.new(5.0)
	bar.name = "DailyProgress"
	bar.glow = false
	bar.colors(T.MINT, Color("#42F58D")).configure(int(daily["earned"]), int(daily["required"]))
	progress.add_child(bar)
	var count := T.label(card, "%d / %d" % [daily["earned"], daily["required"]], 11.5, T.TEXT, 0.8)
	count.name = "DailyCount"
	progress.add_child(count)


## Marks today's challenge as not tried yet; the status line says the same in words.
func _new_dot(card: GradientCard) -> void:
	var dot := Panel.new()
	dot.name = "NewDot"
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("#F43F6B")
	fill.set_corner_radius_all(T.px(5))
	dot.add_theme_stylebox_override("panel", fill)
	card.surface.add_child(dot)
	dot.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	dot.offset_left = -T.px(8)
	dot.offset_right = T.px(2)
	dot.offset_top = -T.px(2)
	dot.offset_bottom = T.px(8)


## Adds the card to the row and returns its text column, so each card can append its own lines.
func _feature_card(node_name: String, art_id: String, title_key: String, params: Dictionary, run: Callable) -> VBoxContainer:
	var card := GradientCard.new(params, Vector4(8, 8, 8, 8))
	card.name = node_name
	card.custom_minimum_size.y = T.px(78)
	_feature_row.add_child(card)
	var row := _line(card.content, 7)
	row.add_child(IllustratedIcon.new(art_id, 34, {}, 1.1))
	var column := _stack(row, 4)
	_text(column, "Title", title_key, 13.5, T.TEXT, 1.0, true)
	card.make_pressable(title_key)
	card.pressed.connect(run)
	return column


func _quick_actions() -> void:
	_quick_row = _line(self, 8)
	_quick_row.name = "QuickActions"
	# Last value evens out the empty margin each illustration was drawn with.
	for item: Array in [["QuickMatch", "duel_swords", "OS37_QUICK_MATCH", _open_quick_match, 1.0],
			["Duel", "friends_group", "HOME_DUEL", _open_duels, 1.15],
			["AiBattle", "hero_robot", "HOME_AI", _open_ai, 0.95],
			["Practice", "target_hero", "HOME_PRACTICE", SceneRouter.library, 1.05]]:
		var card := GradientCard.new(_shell("#171C3A", "#121630", Color("#3A4170"), Color("#2C3158")), Vector4(3, 8, 3, 8))
		card.name = item[0]
		card.custom_minimum_size.y = T.px(72)
		_quick_row.add_child(card)
		var column := _stack(card.content, 5)
		var art := IllustratedIcon.new(item[1], 32, {}, item[4])
		art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		column.add_child(art)
		var title := _text(column, "Title", item[2], 12.0, T.TEXT, 0.8)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		card.make_pressable(item[2])
		card.pressed.connect(item[3])
	_notice = _text(self, "Notice", "", 12.5, T.GOLD, 0.0, true)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.hide()


## Same availability rules as the Competition hub; checked on tap because sign-in can finish after Home opens.
func _open_online(feature: String, coming_key: String, run: Callable) -> void:
	if not OnlineService.enabled(feature):
		_notice.text = coming_key
		_notice.show()
	elif not OnlineService.player.is_empty():
		run.call()
	elif OnlineService.enabled("FEATURE_USERNAME_AUTH"):
		SceneRouter.auth(&"sign_in")
	else:
		SceneRouter.competition()


func _open_quick_match() -> void:
	_open_online("FEATURE_QUICK_MATCH", "OS37_QUICK_MATCH_COMING", SceneRouter.quick_match.bind(self))


func _open_duels() -> void:
	_open_online("FEATURE_DUELS", "OS19_DUELS_COMING", SceneRouter.duels_dashboard)


func _open_ai() -> void:
	if AiBattleUi.available(AiBattleStore.new()):
		SceneRouter.ai_battle()
		return
	_notice.text = "OS37_AI_BATTLE_COMING"
	_notice.show()


## What the season card may claim. A season name and a countdown appear only with a server season.
static func season_copy(season: Dictionary, age_ms: int = 0) -> Dictionary:
	var number: int = int(season.get("season_number", 0))
	var copy: Dictionary = {"title": TranslationServer.translate("OS30_SEASON_NAME") % number if number > 0
		else str(season.get("title_key", "OS24_SEASONS_TITLE")), "detail": "OS24_FINALIZING", "remaining": ""}
	if str(season.get("status", "")) == "ACTIVE":
		copy["detail"] = "HOME_SEASON_ACTIVE"
		var left: Variant = season.get("remaining_ms")
		if (left is int or left is float) and int(left) > age_ms:
			@warning_ignore("integer_division")
			var minutes: int = maxi(1, (int(left) - age_ms) / 60_000)
			@warning_ignore("integer_division")
			copy["remaining"] = TranslationServer.translate("HOME_TIME_DAYS") % [minutes / 1440, minutes / 60 % 24] if minutes >= 1440 \
				else TranslationServer.translate("HOME_TIME_HOURS") % [minutes / 60, minutes % 60]
	return copy


func _season_card() -> void:
	_season = GradientCard.new(_shell("#1B1C4A", "#2A1550", Color(T.PURPLE_LIGHT, 0.6), Color(T.MAGENTA, 0.35)),
		Vector4(10, 6, 12, 6))
	_season.name = "Season"
	_season.custom_minimum_size.y = T.px(60)
	add_child(_season)
	var row := _line(_season.content, 10)
	row.add_child(IllustratedIcon.new("leaderboard_trophy", 40, {}, 1.1))
	var column := _stack(row, 2)
	_text(column, "Title", "OS24_SEASONS_TITLE", 17.0, T.TEXT, 1.0)
	_text(column, "Detail", "", 12.0, T.TEXT_SECONDARY, 0.0, true)
	var time := _line(row, 7)
	time.name = "TimeLeft"
	time.add_child(T.icon("ch_clock", 20))
	var time_column := _stack(time, 0)
	var caption := T.label(_season, "HOME_SEASON_LEFT", 11.0, T.TEXT_SECONDARY)
	time_column.add_child(caption)
	var remaining := T.label(_season, "", 15.0, T.TEXT, 1.0)
	remaining.name = "Remaining"
	time_column.add_child(remaining)
	row.add_child(T.icon("chevron_right", 16))
	_season.make_pressable("OS24_SEASONS_TITLE")
	_season.pressed.connect(SceneRouter.season_dashboard)


func _show_season(copy: Dictionary) -> void:
	(_season.find_child("Title", true, false) as Label).text = copy.get("title", "OS24_SEASONS_TITLE")
	(_season.find_child("Detail", true, false) as Label).text = copy["detail"]
	var remaining := _season.find_child("Remaining", true, false) as Label
	remaining.text = copy.get("remaining", "")
	(_season.find_child("TimeLeft", true, false) as Control).visible = not remaining.text.is_empty()


func _refresh_season() -> void:
	var player: String = str(OnlineService.player.get("id", ""))
	if not OnlineService.enabled("FEATURE_SEASONS"):
		_season_player = "-"
		_show_season({"detail": "OS19_SEASON_COMING" if OnlineService.configured() and OnlineService.state != OnlineService.State.DEGRADED
			else "OS19_ONLINE_UNAVAILABLE"})
		return
	if player == _season_player:
		return
	_season_player = player
	if player.is_empty():
		_show_season({"detail": "HOME_SEASON_SIGN_IN"})
		return
	var age: int = Time.get_ticks_msec() - int(_season_cache.get("at", 0))
	if _season_cache.is_empty() or age > SEASON_CACHE_MS:
		_show_season({"detail": "ARENA_SEASON_LOADING"})
		var reply: OnlineHttp.Reply = await OnlineService.call_api("/seasons/current")
		if not is_inside_tree() or player != _season_player:
			return
		if not reply.ok() or not reply.data is Dictionary:
			_show_season({"detail": "OS19_ONLINE_UNAVAILABLE"})
			return
		_season_cache = {"at": Time.get_ticks_msec(), "season": reply.data["season"] if reply.data.get("season") is Dictionary else {}}
		age = 0
	var season: Dictionary = _season_cache["season"]
	_show_season({"detail": "OS24_NO_ACTIVE"} if season.is_empty() else season_copy(season, age))


func _missions() -> void:
	var section := _stack(self, 0)
	section.name = "MissionSection"
	var heading := _line(section, 8)
	heading.add_child(T.icon("home_target", 22))
	var title := _text(heading, "Title", "HOME_TODAY_MISSIONS", 17.0, T.TEXT, 1.0)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var all := Button.new()
	all.name = "Missions"
	all.flat = true
	all.text = "OS33_VIEW_ALL"
	all.icon = T.texture("chevron_right")
	all.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	all.add_theme_constant_override("icon_max_width", T.px(12))
	all.add_theme_font_size_override("font_size", T.px(13))
	all.add_theme_color_override("font_color", T.TEXT_SECONDARY)
	all.custom_minimum_size = Vector2(T.px(T.TOUCH_MIN), T.px(T.TOUCH_MIN))
	all.accessibility_name = TranslationServer.translate("PROG_MISSIONS")
	all.pressed.connect(SceneRouter.progression.bind(&"missions"))
	heading.add_child(all)
	_mission_row = _line(section, 8)
	_mission_row.name = "MissionRow"
	var objectives: Array[Dictionary] = ProgressionService.progression.daily_missions()
	if objectives.is_empty():
		_text(section, "NoMissions", "PROG_EMPTY", 12.5, T.TEXT_SECONDARY, 0.0, true)
	for objective: Dictionary in objectives.slice(0, 3):
		_mission_row.add_child(_mission_card(objective))


func _mission_card(objective: Dictionary) -> GradientCard:
	var done: bool = objective["completed"]
	var target: int = int(objective["target"])
	var progress: int = clampi(int(objective["progress"]), 0, target)
	var card := GradientCard.new(_shell("#171C3A", "#121630", Color(T.MINT, 0.6) if done else Color("#3A4170"),
		Color(T.MINT, 0.3) if done else Color("#2C3158")), Vector4(8, 8, 8, 8))
	card.name = "Mission"
	card.custom_minimum_size.y = T.px(98)
	var column := _stack(card.content, 4)
	var top := _line(column, 6)
	top.add_child(T.icon("ch_check" if done else ChallengeView.objective_icon(objective["description_key"]), 20))
	_text(top, "Reward", TranslationServer.translate("PROG_XP_REWARD") % int(objective["xp"]), 12.0, T.GOLD, 0.8).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var text := _text(column, "Title", ChallengeView.objective_text(objective).trim_suffix("."), 11.5, T.TEXT_SECONDARY, 0.0, true)
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Always three lines tall, so the row keeps its height in every language.
	text.ready.connect(func() -> void:
		text.custom_minimum_size.y = text.get_line_height() * 3 + text.get_theme_constant("line_spacing") * 2)
	var bar := PremiumProgressBar.new(5.0)
	bar.name = "MissionProgress"
	bar.glow = false
	bar.colors(T.MINT if done else T.PURPLE_LIGHT, T.MINT if done else T.PINK).configure(progress, target)
	var progress_row := _line(column, 6)
	progress_row.add_child(bar)
	var count := T.label(card, "%d / %d" % [progress, target], 11.5, T.MINT if done else T.TEXT, 0.8)
	count.name = "Count"
	progress_row.add_child(count)
	card.make_pressable("PROG_MISSIONS")
	card.pressed.connect(SceneRouter.progression.bind(&"missions"))
	return card


func _stat_cards() -> void:
	_stats_row = HBoxContainer.new()
	_stats_row.name = "Stats"
	_stats_row.add_theme_constant_override("separation", T.px(10))
	add_child(_stats_row)
	var best: Dictionary = personal_best(SceneRouter.preferred_configuration())
	var best_card := _stat_card("PersonalBest", "trophy_gold", "OS35_PERSONAL_BEST",
		{"border_a": Color("#3A4170"), "border_b": Color("#2C3158")}, SceneRouter.statistics)
	var has_record: bool = bool(best["eligible"]) and int(best["score"]) > 0
	var value := T.label(best_card, grouped(int(best["score"])) if has_record else "—", 26.0, T.TEXT, 1.0)
	value.name = "Value"
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	best_card.content.get_child(0).add_child(value)
	var caption := T.label(best_card, TranslationServer.translate("OS35_BEST_SCORE") if has_record
		else TranslationServer.translate("OS35_NO_RECORD"), 11.5, T.TEXT_SECONDARY)
	caption.name = "Caption"
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.tooltip_text = str(best["label"])
	best_card.content.get_child(0).add_child(caption)
	var mode := T.label(best_card, str(best["label"]), 10.0, T.TEXT_MUTED)
	mode.name = "Mode"
	mode.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mode.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	best_card.content.get_child(0).add_child(mode)
	_stats_row.add_child(best_card)
	var streak: int = int(ProgressionService.progression.data["profile"].get("current_daily_streak", 0))
	var streak_card := _stat_card("DailyStreak", "bolt_yellow", "OS35_DAILY_STREAK",
		{"border_a": Color("#3A4170"), "border_b": Color("#2C3158")}, SceneRouter.progression.bind(&"profile"))
	var days := T.label(streak_card, TranslationServer.translate("OS35_DAY" if streak == 1 else "OS35_DAYS") % streak,
		21.0, T.TEXT, 1.0)
	days.name = "Value"
	days.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	streak_card.content.get_child(0).add_child(days)
	var flames := HBoxContainer.new()
	flames.name = "Flames"
	flames.alignment = BoxContainer.ALIGNMENT_CENTER
	flames.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flames.add_theme_constant_override("separation", T.px(3))
	streak_card.content.get_child(0).add_child(flames)
	var plan: Dictionary = streak_flames(streak)
	for index: int in int(plan["count"]):
		var lit: bool = index < int(plan["lit"])
		var flame := T.icon("home_flame" if lit else "home_flame_off", 17)
		flame.name = "Flame%d%s" % [index, "_lit" if lit else ""]
		flames.add_child(flame)
	streak_card.tooltip_text = TranslationServer.translate("OS35_NEXT_MILESTONE") % int(plan["next"]) if int(plan["next"]) > 0 else ""
	_stats_row.add_child(streak_card)


func _stat_card(node_name: String, icon_id: String, title_key: String, colors: Dictionary, run: Callable) -> GradientCard:
	var params: Dictionary = {"radius": RADIUS, "border_width": 1.0, "fill_a": Color("#171C3A"), "fill_b": Color("#121630"),
		"gradient_angle": 1.1, "inner_glow": 0.06}
	params.merge(colors, true)
	var card := GradientCard.new(params, Vector4(8, 7, 8, 7))
	card.name = node_name
	card.custom_minimum_size.y = T.px(90)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", T.px(1))
	card.content.add_child(column)
	var heading := HBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.alignment = BoxContainer.ALIGNMENT_CENTER
	heading.add_theme_constant_override("separation", T.px(6))
	column.add_child(heading)
	heading.add_child(T.icon(icon_id, 20))
	var title := T.label(card, title_key, 14.0, T.TEXT, 1.0)
	title.name = "Title"
	heading.add_child(title)
	card.make_pressable(title_key)
	card.pressed.connect(run)
	return card


## Tall phones grow cards and gaps toward the reference proportions; short phones keep the base sizes and
## scroll, so text is never shrunk to fit.
func fit_height(available: float) -> void:
	# Short phones give the branding height to the actions instead of shrinking text.
	var short: bool = available < T.px(560)
	_tagline.visible = not short or _tagline.has_node("OfflinePill")
	T.fit_tall(self, available, Vector2(9, 13), [
		[[_logo], 56 if short else 78, 56 if short else 110], [[_arena], 94, 112], [[play_button], 56, 62], [_feature_row.get_children(), 78, 90],
		[_quick_row.get_children(), 72, 84], [[_season], 60, 70], [_mission_row.get_children(), 98, 110],
		[_stats_row.get_children(), 86, 100]])
