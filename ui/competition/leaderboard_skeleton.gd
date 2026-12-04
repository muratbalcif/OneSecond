class_name LeaderboardSkeleton
extends VBoxContainer


func _ready() -> void:
	add_theme_constant_override("separation", ArenaDesignTokens.SPACE_MD)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_block(220)
	_block(ArenaDesignTokens.PLAYER_ROW_MIN_HEIGHT)
	_block(ArenaDesignTokens.PLAYER_ROW_MIN_HEIGHT)
	_block(ArenaDesignTokens.PLAYER_ROW_MIN_HEIGHT)


func _block(height: int) -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.y = height
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", ArenaDesignTokens.panel(
		ArenaDesignTokens.SURFACE_ELEVATED, ArenaDesignTokens.BORDER, ArenaDesignTokens.RADIUS_LG,
		ArenaDesignTokens.CARD_PADDING))
	add_child(panel)
