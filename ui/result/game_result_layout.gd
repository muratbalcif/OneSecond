class_name GameResultLayout
extends RefCounted

## Premium result layout (Classic result reference): gold trophy stage, score card with failure reason, mode and
## duration chips, personal best strip, stat and reward cards, rewarded-ad cards and the action buttons.
## Sizes are logical (390 pt wide) through ArenaPremiumTheme.px; every value comes from the caller.

const T = preload("res://ui/design_system/arena_premium_theme.gd")
const ART_DIR: String = "res://assets/statistics/"
const SCORE: float = 48.0
const VALUE: float = 24.0
const LABEL: float = 13.0
const GAP: float = 12.0
## Kept for callers that size text next to these cards (logical 390 pt scale x UNIT).
const BODY: int = 34


static func bold(host: Control) -> FontVariation:
	return HubWidgets.bold_font(host)


static func art(id: String) -> Texture2D:
	var path: String = ART_DIR + id + ".svg"
	return ResourceLoader.load(path) as Texture2D if ResourceLoader.exists(path) else null


static func art_icon(id: String, logical_edge: float) -> TextureRect:
	var rect: TextureRect = T.icon("", logical_edge)
	rect.name = "Icon_" + id
	rect.texture = art(id)
	return rect


static func hero(parent: Container, record: bool, score: int, reason: StringName,
		mode_label: String, duration_label: String, best_label: String) -> Label:
	var title: Label = T.label(parent, "OS27_NEW_RECORD" if record else "OS27_GAME_OVER", 28.0,
		T.GM_GOLD if record else T.GM_TEXT, 1.0)
	title.name = "ResultTitle"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if record:
		title.add_theme_color_override("font_shadow_color", Color(T.GM_GOLD, 0.45))
		title.add_theme_constant_override("shadow_outline_size", T.px(6))
	parent.add_child(title)
	var stage := TextureRect.new()
	stage.name = "TrophyStage"
	stage.texture = art("stats_trophy_hero")
	stage.custom_minimum_size.y = T.px(120)
	stage.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stage.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(stage)
	var card := GradientCard.new(T.gm_card(T.GM_CYAN, T.GM_NEON_PURPLE, 0.3 if record else 0.18, 18.0),
		Vector4(16, 14, 16, 14))
	card.name = "ScoreCard"
	parent.add_child(card)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", T.px(10))
	card.content.add_child(stack)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("separation", T.px(12))
	stack.add_child(top)
	top.add_child(art_icon("st_trophy", 40))
	var score_label: Label = T.label(card, str(score), SCORE, T.GM_TEXT, 1.0)
	score_label.name = "Score"
	score_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	ArcadeTypography.use_tabular(score_label)
	top.add_child(score_label)
	if not reason.is_empty():
		var pill: PanelContainer = _pill(card, TranslationServer.translate(String(reason)), T.GM_PINK)
		pill.name = "FailureReason"
		pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(pill)
	var chips := HBoxContainer.new()
	chips.name = "ModeChips"
	chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chips.alignment = BoxContainer.ALIGNMENT_CENTER
	chips.add_theme_constant_override("separation", T.px(10))
	stack.add_child(chips)
	chips.add_child(_pill(card, mode_label, T.GM_NEON_PURPLE, T.GM_TEXT))
	if not duration_label.is_empty():
		chips.add_child(_pill(card, duration_label, T.GM_CYAN, T.GM_TEXT))
	if not best_label.is_empty():
		var best := GradientCard.new(T.gm_card(T.GM_GOLD, Color("#F59E0B"), 0.12, 14.0), Vector4(12, 6, 12, 6))
		best.name = "BestStrip"
		parent.add_child(best)
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", T.px(8))
		best.content.add_child(row)
		row.add_child(art_icon("st_trophy", 20))
		var text: Label = T.label(best, best_label, 15.0, T.GM_TEXT, 1.0)
		text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		row.add_child(text)
	return score_label


static func _pill(host: Control, text: String, accent: Color, ink: Color = Color.TRANSPARENT) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(accent, 0.14)
	style.border_color = accent
	style.set_border_width_all(maxi(2, T.px(1)))
	style.set_corner_radius_all(T.px(16))
	style.content_margin_left = T.px(12)
	style.content_margin_right = T.px(12)
	style.content_margin_top = T.px(4)
	style.content_margin_bottom = T.px(4)
	pill.add_theme_stylebox_override("panel", style)
	var label: Label = T.label(host, text, 14.0, ink if ink.a > 0.0 else accent.lightened(0.3), 1.0)
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	pill.add_child(label)
	return pill


## Equal-width stat cards: art icon, value, label. Entries: {"icon": art id, "value", "label": key, "tone"}.
static func stats_row(parent: Container, values: Array[Dictionary], node_name: String = "ResultStats") -> void:
	if values.is_empty():
		return
	var row := HBoxContainer.new()
	row.name = node_name
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(10))
	parent.add_child(row)
	for entry: Dictionary in values:
		var tone: Color = entry.get("tone", T.GM_CYAN)
		var card := GradientCard.new(T.gm_card(Color(tone, 0.8), tone.darkened(0.4), 0.12, 18.0), Vector4(6, 10, 6, 10))
		card.name = "Stat"
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_stretch_ratio = float(entry.get("ratio", 1.0))
		row.add_child(card)
		var column := VBoxContainer.new()
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		column.add_theme_constant_override("separation", T.px(2))
		card.content.add_child(column)
		var icon: TextureRect = art_icon(str(entry.get("icon", "st_bars")), 24)
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		column.add_child(icon)
		var value: Label = T.label(card, str(entry.get("value", "—")), VALUE, T.GM_TEXT, 1.0)
		value.name = "Value"
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		value.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		value.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		ArcadeTypography.use_tabular(value)
		column.add_child(value)
		var caption: Label = T.label(card, str(entry.get("label", "")), LABEL, T.GM_TEXT_SECONDARY)
		caption.name = "Label"
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(caption)


static func rewards_row(parent: Container, rewards: Array[Dictionary]) -> void:
	stats_row(parent, rewards, "ResultRewards")


## Rewarded-ad card (purple Continue, gold Double): play glyph, title, body, arrow. Disabled when no ad is ready.
static func rewarded_action(parent: Container, title_key: String, body_key: String, tone: Color,
		run: Callable, available: bool, loading: bool = false, retry: Callable = Callable()) -> Button:
	var accent: Color = tone if available else T.GM_BORDER
	var params: Dictionary = T.gm_card(accent, tone.darkened(0.3) if available else T.GM_BORDER, 0.3 if available else 0.0, 18.0)
	if available:
		params["fill_a"] = tone.darkened(0.45)
		params["fill_b"] = tone.darkened(0.7)
	var card := GradientCard.new(params, Vector4(14, 10, 14, 10))
	card.name = "Rewarded_" + title_key
	card.custom_minimum_size.y = T.px(60)
	parent.add_child(card)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(12))
	card.content.add_child(row)
	var ink: Color = T.GM_TEXT if available else T.GM_TEXT_MUTED
	var play: TextureRect = T.icon("", 22, ink)
	play.texture = T.gm_texture("play_solid")
	row.add_child(play)
	var copy := VBoxContainer.new()
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.alignment = BoxContainer.ALIGNMENT_CENTER
	copy.add_theme_constant_override("separation", 0)
	row.add_child(copy)
	var can_retry: bool = not available and not loading and retry.is_valid()
	var title: Label = T.label(card, "OS27_AD_LOADING" if loading else (title_key if available
		else ("ADS_TAP_TO_RETRY" if can_retry else "OS27_AD_UNAVAILABLE")),
		16.0, ink, 1.0)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	copy.add_child(title)
	var body: Label = T.label(card, body_key, 12.5, Color(1, 1, 1, 0.8) if available else T.GM_TEXT_MUTED)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	copy.add_child(body)
	var arrow: TextureRect = T.icon("", 18, ink)
	arrow.texture = T.gm_texture("chevron_right")
	row.add_child(arrow)
	var hit: Button = card.make_pressable(title_key, 18.0)
	card.pressed.connect(retry if can_retry else run)
	hit.disabled = (not available or loading) and not can_retry
	return hit


## Mint Play Again with a leading glyph (ArcadeIcons name).
static func play_again(parent: Container, key: String, glyph: StringName, run: Callable) -> NeonButton:
	var button: NeonButton = GameModesKit.primary_button(key, 58)
	button.name = "PlayAgain"
	var face := button.find_child("Glyph", true, false) as TextureRect
	if face != null:
		face.texture = ArcadeIcons.texture(glyph)
	button.pressed.connect(run)
	parent.add_child(button)
	return button


## Two equal secondary buttons side by side.
static func secondary_pair(parent: Container, left: Array, right: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "SecondaryActions"
	row.add_theme_constant_override("separation", T.px(GAP))
	parent.add_child(row)
	for spec: Array in [left, right]:
		var button: NeonButton = GameModesKit.secondary_button(spec[0], spec[1])
		button.name = "Action_" + str(spec[0])
		button.pressed.connect(spec[2])
		row.add_child(button)
	return row
