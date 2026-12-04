class_name AvatarPreviewRenderer
extends VBoxContainer

var avatar_id: String = ""
var frame_id: String = ""


func configure(cosmetic_id: String, with_frame_id: String = "") -> void:
	avatar_id = cosmetic_id
	frame_id = with_frame_id if not with_frame_id.is_empty() else ShopServices.cosmetics().loadout.frame_id
	add_theme_constant_override("separation", 16)
	custom_minimum_size = Vector2(0, 320)
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	add_child(_big_avatar())
	add_child(_profile_card())
	add_child(_leaderboard_row())


func cleanup() -> void:
	pass


func _big_avatar() -> Control:
	var wrap := CenterContainer.new()
	wrap.custom_minimum_size.y = 160
	var icon := TextureRect.new()
	icon.texture = ShopProductIcons.texture_for_offer(avatar_id)
	icon.custom_minimum_size = Vector2(140, 140)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	wrap.add_child(icon)
	return wrap


func _profile_card() -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", ShopDesign.panel(ShopDesign.SURFACE_ELEVATED, ShopDesign.BORDER, 20, 16))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	card.add_child(row)
	row.add_child(_framed_avatar(72))
	var lines := VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lines)
	var name_label := Label.new()
	name_label.text = tr("SHOP_PREVIEW_PLAYER")
	name_label.add_theme_font_size_override("font_size", DesignTokens.BODY + 2)
	name_label.add_theme_color_override("font_color", ShopDesign.TEXT_PRIMARY)
	lines.add_child(name_label)
	var title := Label.new()
	title.text = tr(ShopServices.cosmetics().catalog.get_item(ShopServices.cosmetics().loadout.title_id).title_key) \
		if ShopServices.cosmetics().catalog.get_item(ShopServices.cosmetics().loadout.title_id) != null else ""
	title.add_theme_font_size_override("font_size", DesignTokens.CAPTION)
	title.add_theme_color_override("font_color", ShopDesign.CYAN)
	lines.add_child(title)
	return card


func _leaderboard_row() -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", ShopDesign.panel(ShopDesign.SURFACE, ShopDesign.BORDER, 16, 12))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	var rank := Label.new()
	rank.text = "#12"
	rank.add_theme_color_override("font_color", ShopDesign.GOLD)
	row.add_child(rank)
	row.add_child(_framed_avatar(48))
	var name_label := Label.new()
	name_label.text = tr("SHOP_PREVIEW_PLAYER")
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	var score := Label.new()
	score.text = "9,840"
	score.add_theme_color_override("font_color", ShopDesign.PRIMARY)
	row.add_child(score)
	return card


func _framed_avatar(size_px: float) -> Control:
	var stack := Control.new()
	stack.custom_minimum_size = Vector2(size_px + 16, size_px + 16)
	var frame := TextureRect.new()
	frame.texture = ShopProductIcons.texture_for_offer(frame_id)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	stack.add_child(frame)
	var avatar := TextureRect.new()
	avatar.texture = ShopProductIcons.texture_for_offer(avatar_id)
	avatar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	avatar.offset_left = 10
	avatar.offset_top = 10
	avatar.offset_right = -10
	avatar.offset_bottom = -10
	avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	stack.add_child(avatar)
	return stack
