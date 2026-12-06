class_name HomeView
extends VBoxContainer

## OS-35 Home: player header + wallet, logo hero, Play, Game Modes / Missions, Daily Challenge, Personal Best and
## Daily Streak. Every value is read from the existing services; this view never writes progress, rewards or SC.

const T = preload("res://ui/design_system/arena_premium_theme.gd")
## Streak milestones the progression service already celebrates (ProgressionService._present_changes).
const STREAK_MILESTONES: Array[int] = [3, 7, 14, 30, 60, 100]
const MAX_FLAMES: int = 7
const INK: Color = Color("#06201C")

var play_button: NeonButton
var _play: Callable
var _starting: bool = false
var _logo: Control
var _feature_row: HBoxContainer
var _daily: GradientCard
var _stats_row: HBoxContainer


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
	_play_row()
	_features()
	_daily_card()
	_stat_cards()


func _header() -> void:
	var domain: PlayerProgression = ProgressionService.progression
	var level: Dictionary = domain.level_progress()
	var row := HBoxContainer.new()
	row.name = "HomeHeader"
	row.add_theme_constant_override("separation", T.px(9))
	add_child(row)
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
	var level_label := T.label(self, TranslationServer.translate("HOME_LEVEL") % int(level["level"]), 19.0, T.TEXT, 1.0)
	level_label.name = "Level"
	column.add_child(level_label)
	var meter := PremiumProgressBar.new(6.0)
	meter.name = "XpBar"
	meter.custom_minimum_size.x = T.px(100)
	meter.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(meter)
	var xp := T.label(self, "", 11.5, T.TEXT_SECONDARY)
	xp.name = "Xp"
	column.add_child(xp)
	if int(level["required"]) > 0:
		meter.configure(int(level["earned"]), int(level["required"]))
		xp.text = TranslationServer.translate("HOME_XP") % [int(level["earned"]), int(level["required"])]
	else:
		meter.configure(1, 1)
		xp.text = TranslationServer.translate("OS35_MAX_LEVEL")
	# Offline is shown, never hidden: local play keeps working, only online features wait.
	if OnlineService.configured() and OnlineService.state == OnlineService.State.DEGRADED:
		var offline := StatusPill.new(TranslationServer.translate("OS35_OFFLINE"), Color("#2A1830"), Color("#F052C6"),
			Color("#FFC2EC"), 10.0)
		offline.name = "OfflinePill"
		offline.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(offline)
	row.add_child(NotificationBell.new()) # OS-40: hidden unless the inbox is available.
	var wallet := PremiumWalletPill.new()
	wallet.name = "WalletPill"
	wallet.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	wallet.set_balance(CosmeticService.wallet_balance())
	wallet.add_pressed.connect(SceneRouter.shop_sc)
	row.add_child(wallet)
	CosmeticService.changed.connect(func() -> void:
		if is_instance_valid(wallet):
			wallet.set_balance(CosmeticService.wallet_balance()))


func _logo_hero() -> void:
	_logo = Control.new()
	_logo.name = "LogoHero"
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_logo.custom_minimum_size.y = T.px(140)
	add_child(_logo)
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
	if not T.reduced_motion():
		art.modulate.a = 0.0
		art.create_tween().tween_property(art, "modulate:a", 1.0, 0.22)


func _subtitle() -> void:
	var row := HBoxContainer.new()
	row.name = "Tagline"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(6))
	add_child(row)
	row.add_child(T.icon("sparkle", 13, T.CYAN))
	var tagline := T.label(self, "MENU_TAGLINE", 16.0, Color("#D7D2FF"), 0.8)
	tagline.name = "TaglineText"
	row.add_child(tagline)


func _play_row() -> void:
	var row := HBoxContainer.new()
	row.name = "PlayRow"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(4))
	add_child(row)
	var left := T.icon("home_chevron", 26)
	left.name = "ChevronLeft"
	row.add_child(left)
	var configuration: RunConfiguration = SceneRouter.preferred_configuration()
	var key: String = "ACTION_PLAY_PRACTICE" if configuration.personalized and configuration.mode_id == &"classic" else "ACTION_PLAY"
	play_button = premium_play(key, 66)
	play_button.name = "Play"
	play_button.tooltip_text = TranslationServer.translate("QUICK_PLAY")
	play_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play_button.pressed.connect(_on_play)
	row.add_child(play_button)
	var right := T.icon("home_chevron", 26)
	right.name = "ChevronRight"
	right.flip_h = true
	row.add_child(right)


## One run per tap: the button locks until the scene changes, so a double tap never starts two runs.
func _on_play() -> void:
	if _starting:
		return
	_starting = true
	play_button.disabled = true
	if _play.is_valid():
		_play.call()


func _features() -> void:
	_feature_row = HBoxContainer.new()
	_feature_row.name = "Features"
	_feature_row.add_theme_constant_override("separation", T.px(10))
	add_child(_feature_row)
	_feature_row.add_child(_feature_card("GameModes", "home_controller", "HOME_GAME_MODES", "OS35_MODES_DESC",
		{"fill_a": Color("#0F3442"), "fill_b": Color("#101833"), "border_a": Color("#22E6EF"), "border_b": Color("#1AA8C8"),
		"glow_color": Color(T.CYAN, 0.35), "spot_a": Color(T.CYAN, 0.16)}, T.CYAN, SceneRouter.modes))
	_feature_row.add_child(_feature_card("Missions", "home_target", "PROG_MISSIONS", "OS35_MISSIONS_DESC",
		{"fill_a": Color("#3A1446"), "fill_b": Color("#1C1236"), "border_a": Color("#F052C6"), "border_b": Color("#B03BD8"),
		"glow_color": Color(T.PINK, 0.35), "spot_a": Color(T.PINK, 0.16)}, T.PINK, SceneRouter.progression.bind(&"missions")))


func _feature_card(node_name: String, art_id: String, title_key: String, subtitle_key: String, colors: Dictionary,
		accent: Color, run: Callable) -> GradientCard:
	var params: Dictionary = {"radius": 16.0, "border_width": 1.5, "gradient_angle": 1.1, "glow_size": 7.0,
		"inner_glow": 0.3, "spot_a_geo": Vector3(0.85, 0.15, 0.7)}
	params.merge(colors, true)
	var card := GradientCard.new(params, Vector4(8, 6, 8, 8))
	card.name = node_name
	card.custom_minimum_size.y = T.px(104)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 0)
	card.content.add_child(column)
	var art := IllustratedIcon.new(art_id, 54, {}, 1.25)
	# Square box: the 1.25× art may glow past it, but never past the card or the screen edge.
	art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	art.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(art)
	var title := T.label(card, title_key, 18.0, T.TEXT, 1.0)
	title.name = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(title)
	var bottom := HBoxContainer.new()
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_theme_constant_override("separation", T.px(4))
	column.add_child(bottom)
	var subtitle := T.label(card, subtitle_key, 11.5, T.TEXT_SECONDARY)
	subtitle.name = "Subtitle"
	subtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bottom.add_child(subtitle)
	bottom.add_child(_arrow_badge(accent))
	card.make_pressable(title_key)
	card.pressed.connect(run)
	return card


func _arrow_badge(accent: Color) -> Control:
	var badge := PremiumSurface.new({"radius": 11.0, "border_width": 1.0, "fill_a": Color(accent, 0.30),
		"fill_b": Color(accent, 0.12), "border_a": Color(accent, 0.8), "border_b": Color(accent, 0.5), "inner_glow": 0.2})
	badge.name = "Arrow"
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.custom_minimum_size = Vector2.ONE * T.px(22)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var arrow := T.icon("home_arrow", 14)
	badge.add_child(arrow)
	arrow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "top"]:
		arrow.set("offset_" + side, T.px(4))
	for side: String in ["right", "bottom"]:
		arrow.set("offset_" + side, -T.px(4))
	return badge


func _daily_card() -> void:
	var challenge := DailyChallenge.new(ProgressionClock.day(ProgressionService.clock.now()),
		SaveService.store.round_duration_ms, not SettingsService.one_handed)
	var daily: Dictionary = daily_state(ProgressionService.progression.data, challenge)
	_daily = GradientCard.new({"radius": 16.0, "border_width": 1.5, "fill_a": Color("#2C1458"), "fill_b": Color("#170F38"),
		"gradient_angle": 0.4, "border_a": Color("#9A6BFF"), "border_b": Color("#E05BF0"), "glow_color": Color(T.MAGENTA, 0.35),
		"glow_size": 7.0, "inner_glow": 0.3, "spot_a": Color(T.MAGENTA, 0.18), "spot_a_geo": Vector3(0.85, 0.5, 0.6)},
		Vector4(8, 6, 6, 6))
	_daily.name = "DailyChallenge"
	_daily.custom_minimum_size.y = T.px(80)
	add_child(_daily)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(8))
	_daily.content.add_child(row)
	row.add_child(IllustratedIcon.new("home_calendar", 56, {}, 1.15))
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", T.px(3))
	row.add_child(column)
	var title := T.label(_daily, "HOME_DAILY", 18.5, T.TEXT, 1.0)
	title.name = "Title"
	column.add_child(title)
	var status_key: String = {&"available": "HOME_DAILY_DESC", &"in_progress": "OS35_DAILY_BEST",
		&"completed": "OS35_DAILY_DONE"}[daily["state"]]
	var status := T.label(_daily, TranslationServer.translate(status_key) % daily["best"] if daily["state"] == &"in_progress"
		else status_key, 12.0, T.MINT if daily["state"] == &"completed" else T.TEXT_SECONDARY)
	status.name = "Status"
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(status)
	var progress_row := HBoxContainer.new()
	progress_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress_row.add_theme_constant_override("separation", T.px(8))
	column.add_child(progress_row)
	var bar := PremiumProgressBar.new(7.0)
	bar.name = "DailyProgress"
	bar.colors(T.MINT, Color("#42F58D")).configure(int(daily["earned"]), int(daily["required"]), true)
	progress_row.add_child(bar)
	var count := T.label(_daily, "%d / %d" % [daily["earned"], daily["required"]], 12.5, T.TEXT, 1.0)
	count.name = "DailyCount"
	progress_row.add_child(count)
	# The gift stands for the real completion reward (XP + first-completion SC); it is never granted from here.
	var gift := IllustratedIcon.new("home_gift", 70, {}, 1.3)
	gift.name = "Reward"
	gift.modulate = Color(1, 1, 1, 0.55) if daily["state"] == &"completed" else Color.WHITE
	row.add_child(gift)
	_daily.make_pressable("HOME_DAILY")
	_daily.pressed.connect(SceneRouter.progression.bind(&"daily"))


func _stat_cards() -> void:
	_stats_row = HBoxContainer.new()
	_stats_row.name = "Stats"
	_stats_row.add_theme_constant_override("separation", T.px(10))
	add_child(_stats_row)
	var best: Dictionary = personal_best(SceneRouter.preferred_configuration())
	var best_card := _stat_card("PersonalBest", "trophy_gold", "OS35_PERSONAL_BEST",
		{"border_a": Color("#7442E8"), "border_b": Color("#22C8E0"), "spot_a": Color(T.CYAN, 0.14),
		"spot_a_geo": Vector3(0.9, 0.9, 0.6)}, SceneRouter.statistics)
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
		{"border_a": Color("#E9B94A"), "border_b": Color("#B03BD8"), "spot_a": Color(T.GOLD, 0.14),
		"spot_a_geo": Vector3(0.1, 0.1, 0.6)}, SceneRouter.progression.bind(&"profile"))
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
	var params: Dictionary = {"radius": 16.0, "border_width": 1.3, "fill_a": Color("#22154A"), "fill_b": Color("#141235"),
		"gradient_angle": 1.1, "glow_color": Color(T.PURPLE, 0.25), "glow_size": 5.0, "inner_glow": 0.25}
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
	T.fit_tall(self, available, Vector2(9, 16), [
		[[_logo], 128, 185], [[play_button], 62, 72], [_feature_row.get_children(), 100, 126],
		[[_daily], 76, 92], [_stats_row.get_children(), 86, 104]])
