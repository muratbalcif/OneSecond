class_name LeaderboardPlayerRow
extends PanelContainer


func configure(entry: Dictionary, score_text: String, highlight: bool = false) -> void:
	custom_minimum_size.y = ArenaDesignTokens.PLAYER_ROW_MIN_HEIGHT
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bg: Color = ArenaDesignTokens.CURRENT_PLAYER_BG if highlight else ArenaDesignTokens.SURFACE
	var border: Color = ArenaDesignTokens.PRIMARY if highlight else ArenaDesignTokens.BORDER
	add_theme_stylebox_override("panel", ArenaDesignTokens.panel(
		bg, border, ArenaDesignTokens.RADIUS_LG, ArenaDesignTokens.SPACE_MD))
	for child: Node in get_children():
		child.queue_free()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", ArenaDesignTokens.SPACE_MD)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	var rank := Label.new()
	rank.text = str(entry.get("rank", ""))
	rank.custom_minimum_size.x = 64
	rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rank.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rank.add_theme_font_override("font", ArenaDesignTokens.bold(rank))
	rank.add_theme_font_size_override("font_size", ArenaDesignTokens.RANK_NUMBER)
	rank.add_theme_color_override("font_color",
		ArenaDesignTokens.PRIMARY_LIGHT if highlight else ArenaDesignTokens.TEXT_SECONDARY)
	rank.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(rank)
	var avatar := ProfileAvatar.new()
	avatar.avatar_id = str(entry.get("avatar_id", "avatar_default"))
	avatar.custom_minimum_size = Vector2(
		ArenaDesignTokens.PLAYER_AVATAR_SIZE, ArenaDesignTokens.PLAYER_AVATAR_SIZE)
	avatar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(avatar)
	var identity := HBoxContainer.new()
	identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	identity.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	identity.add_theme_constant_override("separation", ArenaDesignTokens.SPACE_SM)
	identity.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(identity)
	var name_label := Label.new()
	name_label.text = _display(entry.get("display_name"))
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.add_theme_font_size_override("font_size", ArenaDesignTokens.PLAYER_NAME)
	name_label.add_theme_color_override("font_color", ArenaDesignTokens.TEXT_PRIMARY)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	identity.add_child(name_label)
	if bool(entry.get("is_bot", false)):
		identity.add_child(_ai_badge())
	var score := Label.new()
	score.text = score_text
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	score.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	score.add_theme_font_override("font", ArenaDesignTokens.bold(score))
	score.add_theme_font_size_override("font_size", ArenaDesignTokens.PLAYER_SCORE)
	score.add_theme_color_override("font_color", ArenaDesignTokens.TEXT_PRIMARY)
	score.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(score)


static func _display(value: Variant) -> String:
	if value is String and not value.is_empty():
		return value
	return TranslationServer.translate("OS10_ANONYMOUS")


static func _ai_badge() -> PanelContainer:
	var wrap := PanelContainer.new()
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_theme_stylebox_override("panel", ArenaDesignTokens.panel(
		ArenaDesignTokens.AI_BADGE_BG, Color(0, 0, 0, 0), ArenaDesignTokens.CHIP_RADIUS, 8))
	var label := Label.new()
	label.text = "LB_AI_BADGE"
	label.add_theme_font_size_override("font_size", ArenaDesignTokens.BADGE_TEXT)
	label.add_theme_color_override("font_color", ArenaDesignTokens.AI_BADGE_TEXT)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(label)
	return wrap
