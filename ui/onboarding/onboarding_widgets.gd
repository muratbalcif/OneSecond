class_name OnboardingWidgets
extends RefCounted

## Shared labels/cards for the OS-16 onboarding flow.


static func title_block(parent: Container, title_key: String, body_key: String) -> void:
	label(parent, title_key, DesignTokens.TITLE + 8, DesignTokens.TEXT_PRIMARY)
	label(parent, body_key, DesignTokens.HEADING - 2, DesignTokens.TEXT_SECONDARY)


static func label(parent: Container, key: String, size: int, color: Color) -> Label:
	var item := Label.new()
	item.text = key
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.add_theme_font_size_override("font_size", size)
	item.add_theme_color_override("font_color", color)
	parent.add_child(item)
	return item


static func expand(parent: Container) -> void:
	var item := Control.new()
	item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(item)


static func art(parent: Container, texture: Texture2D, size: Vector2, modulate: Color = Color.WHITE) -> TextureRect:
	var icon := TextureRect.new()
	icon.texture = texture
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = size
	icon.modulate = modulate
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(icon)
	return icon


static func speed_card(option: Dictionary, selected_ms: int, on_select: Callable) -> Button:
	var selected: bool = int(option["ms"]) == selected_ms
	var card := Button.new()
	card.toggle_mode = true
	card.button_pressed = selected
	card.custom_minimum_size.y = DesignTokens.TOUCH + 24
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.pressed.connect(on_select.bind(int(option["ms"])))
	var style := StyleBoxFlat.new()
	style.bg_color = DesignTokens.SURFACE
	style.border_color = DesignTokens.PRIMARY if selected else DesignTokens.BORDER
	style.set_border_width_all(3 if selected else 2)
	style.set_corner_radius_all(DesignTokens.CORNERS[2])
	style.set_content_margin_all(20)
	card.add_theme_stylebox_override("normal", style)
	card.add_theme_stylebox_override("pressed", style)
	card.add_theme_stylebox_override("hover", style)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 20)
	card.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art(row, ArcadeIcons.texture(option["icon"]), Vector2(56, 56))
	var copy := VBoxContainer.new()
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(copy)
	var title := Label.new()
	title.text = String(option["title"])
	title.add_theme_font_size_override("font_size", DesignTokens.HEADING)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.add_child(title)
	var body := Label.new()
	body.text = String(option["body"])
	body.add_theme_font_size_override("font_size", DesignTokens.BODY + 4)
	body.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	copy.add_child(body)
	if selected:
		art(row, ArcadeIcons.texture(&"check"), Vector2(48, 48), DesignTokens.PRIMARY)
	return card


static func reward_card(parent: Container) -> void:
	var reward := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = DesignTokens.SURFACE
	style.border_color = DesignTokens.REWARD
	style.set_border_width_all(2)
	style.set_corner_radius_all(DesignTokens.CORNERS[2])
	style.set_content_margin_all(24)
	reward.add_theme_stylebox_override("panel", style)
	parent.add_child(reward)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	reward.add_child(row)
	art(row, ArcadeIcons.texture(&"shop"), Vector2(64, 64), DesignTokens.REWARD)
	var copy := VBoxContainer.new()
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(copy)
	var amount := Label.new()
	amount.text = "ONBOARD_REWARD_AMOUNT"
	amount.add_theme_font_size_override("font_size", DesignTokens.TITLE - 6)
	amount.add_theme_color_override("font_color", DesignTokens.REWARD)
	copy.add_child(amount)
	var caption := Label.new()
	caption.text = "ONBOARD_REWARD_CAPTION"
	caption.add_theme_font_size_override("font_size", DesignTokens.BODY + 2)
	caption.add_theme_color_override("font_color", DesignTokens.TEXT_SECONDARY)
	copy.add_child(caption)
