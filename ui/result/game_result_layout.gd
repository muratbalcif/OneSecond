class_name GameResultLayout
extends RefCounted

## OS-27 compact neon result layout — phone-readable type scale.


const LABEL: int = 30
const VALUE: int = 52
const SCORE: int = 128
const TITLE: int = 64
const BODY: int = 34
const PILL: int = 30


static func bold(host: Control) -> FontVariation:
	return HubWidgets.bold_font(host)


static func hero(parent: Container, record: bool, score: int, reason: StringName,
		mode_label: String, duration_label: String, best_label: String) -> Label:
	var wrap := VBoxContainer.new()
	wrap.add_theme_constant_override("separation", 12)
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(wrap)
	var title := Label.new()
	title.text = "OS27_NEW_RECORD" if record else "OS27_GAME_OVER"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", bold(title))
	title.add_theme_font_size_override("font_size", TITLE)
	title.add_theme_color_override("font_color", DesignTokens.REWARD if record else DesignTokens.TEXT_PRIMARY)
	wrap.add_child(title)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", HubWidgets.panel_style(
		Color("#151C32"), Color("#22D3EE") if record else Color("#5B6A99"), 30, 24,
		Color(0.13, 0.83, 0.93, 0.32) if record else Color(0, 0, 0, 0.25), 22 if record else 10))
	wrap.add_child(card)
	var stack := VBoxContainer.new()
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	stack.add_theme_constant_override("separation", 12)
	card.add_child(stack)
	if record:
		var trophy_row := HBoxContainer.new()
		trophy_row.alignment = BoxContainer.ALIGNMENT_CENTER
		stack.add_child(trophy_row)
		trophy_row.add_child(HubWidgets.icon_rect(load("res://assets/missions/trophy.svg") as Texture2D, 64, DesignTokens.REWARD))
	var score_label := Label.new()
	score_label.text = str(score)
	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_label.add_theme_font_override("font", bold(score_label))
	score_label.add_theme_font_size_override("font_size", SCORE)
	score_label.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	ArcadeTypography.use_tabular(score_label)
	stack.add_child(score_label)
	if not reason.is_empty():
		var reason_label := Label.new()
		reason_label.text = TranslationServer.translate(String(reason))
		reason_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		reason_label.add_theme_font_override("font", bold(reason_label))
		reason_label.add_theme_font_size_override("font_size", BODY)
		reason_label.add_theme_color_override("font_color", Color("#FB527D"))
		var reason_panel := PanelContainer.new()
		reason_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		reason_panel.add_theme_stylebox_override("panel", HubWidgets.panel_style(
			Color("#3A1520"), Color("#FB527D", 0.85), 999, 14))
		stack.add_child(reason_panel)
		reason_panel.add_child(reason_label)
	var chips := HBoxContainer.new()
	chips.alignment = BoxContainer.ALIGNMENT_CENTER
	chips.add_theme_constant_override("separation", 12)
	stack.add_child(chips)
	_chip(chips, mode_label, Color("#8B5CF6"))
	_chip(chips, duration_label, Color("#22D3EE"))
	if not best_label.is_empty():
		var best := PanelContainer.new()
		best.add_theme_stylebox_override("panel", HubWidgets.panel_style(Color("#12182B"), Color("#FBBF24", 0.7), 22, 18))
		wrap.add_child(best)
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 14)
		best.add_child(row)
		row.add_child(HubWidgets.icon_rect(load("res://assets/missions/trophy.svg") as Texture2D, 40, DesignTokens.REWARD))
		var best_text := Label.new()
		best_text.text = best_label
		best_text.add_theme_font_override("font", bold(best_text))
		best_text.add_theme_font_size_override("font_size", BODY)
		best_text.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
		row.add_child(best_text)
	return score_label


static func _chip(parent: Container, text: String, tone: Color) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", HubWidgets.panel_style(Color("#12182B"), Color(tone, 0.9), 999, 14))
	parent.add_child(panel)
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", bold(label))
	label.add_theme_font_size_override("font_size", PILL)
	label.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	panel.add_child(label)


static func stats_row(parent: Container, values: Array[Dictionary]) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	for entry: Dictionary in values:
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size.y = 180
		card.add_theme_stylebox_override("panel", HubWidgets.panel_style(
			Color("#151C32"), Color(entry.get("tone", DesignTokens.ACCENT), 0.7), 26, 16))
		row.add_child(card)
		var column := VBoxContainer.new()
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		column.add_theme_constant_override("separation", 8)
		card.add_child(column)
		column.add_child(HubWidgets.icon_rect(
			ArcadeIcons.texture(entry.get("icon", &"statistics")), 48, entry.get("tone", DesignTokens.REWARD)))
		var value := Label.new()
		value.text = str(entry.get("value", "—"))
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		value.add_theme_font_override("font", bold(value))
		value.add_theme_font_size_override("font_size", VALUE)
		ArcadeTypography.use_tabular(value)
		column.add_child(value)
		var caption := Label.new()
		caption.text = str(entry.get("label", ""))
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		caption.add_theme_font_override("font", bold(caption))
		caption.add_theme_font_size_override("font_size", LABEL)
		caption.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
		column.add_child(caption)


static func rewards_row(parent: Container, rewards: Array[Dictionary]) -> void:
	if rewards.is_empty():
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	for entry: Dictionary in rewards:
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_stretch_ratio = float(entry.get("ratio", 1.0))
		card.custom_minimum_size.y = 150
		card.add_theme_stylebox_override("panel", HubWidgets.panel_style(Color("#151C32"), Color("#FBBF24", 0.75), 26, 18,
			Color(0.98, 0.75, 0.14, 0.2), 14))
		row.add_child(card)
		var column := VBoxContainer.new()
		column.alignment = BoxContainer.ALIGNMENT_CENTER
		column.add_theme_constant_override("separation", 6)
		card.add_child(column)
		column.add_child(HubWidgets.icon_rect(
			ArcadeIcons.texture(entry.get("icon", &"play")), 44, entry.get("tone", DesignTokens.PRIMARY)))
		var value := Label.new()
		value.text = str(entry.get("value", ""))
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		value.add_theme_font_override("font", bold(value))
		value.add_theme_font_size_override("font_size", VALUE - 8)
		value.autowrap_mode = TextServer.AUTOWRAP_OFF
		column.add_child(value)
		var caption := Label.new()
		caption.text = str(entry.get("label", ""))
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		caption.add_theme_font_size_override("font_size", LABEL)
		caption.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
		column.add_child(caption)


static func rewarded_action(parent: Container, title_key: String, body_key: String, tone: Color,
		run: Callable, available: bool, loading: bool = false) -> Button:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size.y = 156
	var border: Color = tone if available else DesignTokens.BORDER
	card.add_theme_stylebox_override("panel", HubWidgets.panel_style(
		tone.darkened(0.52) if available else Color("#151C32"),
		border, 28, 22, Color(tone, 0.3) if available else Color(0, 0, 0, 0), 18 if available else 0))
	parent.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	row.add_child(HubWidgets.icon_rect(ArcadeIcons.texture(&"play"), 56,
		Color.WHITE if available else DesignTokens.TEXT_SECONDARY))
	var copy := VBoxContainer.new()
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.alignment = BoxContainer.ALIGNMENT_CENTER
	copy.add_theme_constant_override("separation", 6)
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(copy)
	var title := Label.new()
	title.text = "OS27_AD_LOADING" if loading else (title_key if available else "OS27_AD_UNAVAILABLE")
	title.add_theme_font_override("font", bold(title))
	title.add_theme_font_size_override("font_size", BODY)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.add_child(title)
	var body := Label.new()
	body.text = body_key
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", LABEL)
	body.add_theme_color_override("font_color", Color(1, 1, 1, 0.82) if available else DesignTokens.TEXT_SECONDARY)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.add_child(body)
	HubWidgets.chevron(row, Color.WHITE if available else DesignTokens.TEXT_SECONDARY)
	var hit: Button = HubWidgets.hit_button(card, title_key, run)
	hit.disabled = not available or loading
	return hit
