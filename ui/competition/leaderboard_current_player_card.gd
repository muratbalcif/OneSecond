class_name LeaderboardCurrentPlayerCard
extends PanelContainer


func show_entry(entry: Dictionary, score_text: String) -> void:
	visible = true
	for child: Node in get_children():
		child.queue_free()
	add_theme_stylebox_override("panel", ArenaDesignTokens.panel(
		ArenaDesignTokens.CURRENT_PLAYER_BG, ArenaDesignTokens.PRIMARY, ArenaDesignTokens.RADIUS_LG,
		ArenaDesignTokens.SPACE_MD))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", ArenaDesignTokens.SPACE_XS)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	var caption := Label.new()
	caption.text = "OS19_YOUR_RANK"
	caption.add_theme_font_size_override("font_size", ArenaDesignTokens.STATUS_TEXT)
	caption.add_theme_color_override("font_color", ArenaDesignTokens.PRIMARY_LIGHT)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(caption)
	var row := LeaderboardPlayerRow.new()
	column.add_child(row)
	row.configure(entry, score_text, true)
	# Nested panel already has surface; flatten outer chrome by stripping nested border.
	row.add_theme_stylebox_override("panel", ArenaDesignTokens.panel(
		Color(0, 0, 0, 0), Color(0, 0, 0, 0), ArenaDesignTokens.RADIUS_MD, 0))


func clear_entry() -> void:
	visible = false
	for child: Node in get_children():
		child.queue_free()
