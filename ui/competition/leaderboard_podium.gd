class_name LeaderboardPodium
extends PanelContainer


func show_entries(entries: Array, score_formatter: Callable) -> void:
	for child: Node in get_children():
		child.queue_free()
	visible = not entries.is_empty()
	if entries.is_empty():
		return
	add_theme_stylebox_override("panel", ArenaDesignTokens.panel(
		ArenaDesignTokens.SURFACE, ArenaDesignTokens.BORDER, ArenaDesignTokens.RADIUS_XL,
		ArenaDesignTokens.CARD_PADDING))
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", ArenaDesignTokens.SPACE_MD)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var heading := Label.new()
	heading.text = "LB_TOP_PLAYERS"
	heading.add_theme_font_override("font", ArenaDesignTokens.bold(heading))
	heading.add_theme_font_size_override("font_size", ArenaDesignTokens.SECTION_TITLE)
	heading.add_theme_color_override("font_color", ArenaDesignTokens.TEXT_PRIMARY)
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(heading)
	var subtitle := Label.new()
	subtitle.text = "LB_SEASON_RANKINGS"
	subtitle.add_theme_font_size_override("font_size", ArenaDesignTokens.STATUS_TEXT)
	subtitle.add_theme_color_override("font_color", ArenaDesignTokens.TEXT_TERTIARY)
	subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(subtitle)
	var podium := HBoxContainer.new()
	podium.alignment = BoxContainer.ALIGNMENT_CENTER
	podium.add_theme_constant_override("separation", ArenaDesignTokens.SPACE_SM)
	podium.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(podium)
	var order: Array[int] = [1, 0, 2]
	for slot: int in order:
		if slot >= entries.size() or not entries[slot] is Dictionary:
			var spacer := Control.new()
			spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
			podium.add_child(spacer)
			continue
		podium.add_child(_slot(entries[slot] as Dictionary, slot, score_formatter))


func _slot(entry: Dictionary, place: int, score_formatter: Callable) -> Control:
	var tones: Array[Color] = [
		ArenaDesignTokens.GOLD, ArenaDesignTokens.SILVER, ArenaDesignTokens.BRONZE,
	]
	var tone: Color = tones[place]
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_SHRINK_END
	column.alignment = BoxContainer.ALIGNMENT_END
	column.add_theme_constant_override("separation", ArenaDesignTokens.SPACE_XS)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var avatar_size: int = ArenaDesignTokens.PODIUM_FIRST_AVATAR if place == 0 \
		else ArenaDesignTokens.PODIUM_OTHER_AVATAR
	if place == 0:
		var crown := TextureRect.new()
		crown.texture = ArcadeIcons.texture(&"trophy")
		crown.custom_minimum_size = Vector2(40, 40)
		crown.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		crown.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		crown.modulate = tone
		crown.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		crown.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(crown)
	var ring := PanelContainer.new()
	ring.custom_minimum_size = Vector2(avatar_size, avatar_size)
	ring.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.add_theme_stylebox_override("panel", ArenaDesignTokens.panel(
		ArenaDesignTokens.SURFACE_ELEVATED, tone, 999, 8))
	column.add_child(ring)
	var avatar := ProfileAvatar.new()
	avatar.avatar_id = str(entry.get("avatar_id", "avatar_default"))
	avatar.custom_minimum_size = Vector2(avatar_size - 16, avatar_size - 16)
	ring.add_child(avatar)
	var name_label := Label.new()
	name_label.text = LeaderboardPlayerRow._display(entry.get("display_name"))
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.add_theme_font_size_override("font_size", ArenaDesignTokens.FILTER_TEXT)
	name_label.add_theme_color_override("font_color", ArenaDesignTokens.TEXT_PRIMARY)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(name_label)
	if bool(entry.get("is_bot", false)):
		var badge := LeaderboardPlayerRow._ai_badge()
		badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		column.add_child(badge)
	var score := Label.new()
	score.text = str(score_formatter.call(entry))
	score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score.add_theme_font_override("font", ArenaDesignTokens.bold(score))
	score.add_theme_font_size_override("font_size", ArenaDesignTokens.PODIUM_SCORE)
	score.add_theme_color_override("font_color", tone)
	score.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(score)
	var stand := PanelContainer.new()
	stand.custom_minimum_size = Vector2(0, 96 if place == 0 else (72 if place == 1 else 56))
	stand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stand.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var stand_style := StyleBoxFlat.new()
	stand_style.bg_color = Color(tone, 0.22)
	stand_style.border_color = Color(tone, 0.55)
	stand_style.set_border_width_all(2)
	stand_style.set_corner_radius_all(ArenaDesignTokens.RADIUS_MD)
	stand.add_theme_stylebox_override("panel", stand_style)
	column.add_child(stand)
	var rank := Label.new()
	rank.text = str(place + 1)
	rank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rank.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rank.add_theme_font_override("font", ArenaDesignTokens.bold(rank, 1.0))
	rank.add_theme_font_size_override("font_size", ArenaDesignTokens.SECTION_TITLE)
	rank.add_theme_color_override("font_color", tone)
	rank.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stand.add_child(rank)
	return column
