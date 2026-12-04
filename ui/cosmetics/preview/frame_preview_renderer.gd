class_name FramePreviewRenderer
extends VBoxContainer

var frame_id: String = ""


func configure(cosmetic_id: String) -> void:
	frame_id = cosmetic_id
	add_theme_constant_override("separation", 16)
	custom_minimum_size = Vector2(0, 300)
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	var avatar_id: String = ShopServices.cosmetics().loadout.avatar_id
	add_child(_section(tr("SHOP_PREVIEW_PROFILE"), avatar_id, 200))
	add_child(_section(tr("SHOP_PREVIEW_LEADERBOARD"), avatar_id, 112))
	add_child(_section(tr("SHOP_PREVIEW_FRIENDS"), avatar_id, 96))


func cleanup() -> void:
	pass


func _section(title_text: String, avatar_id: String, size_px: float) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	var title := Label.new()
	title.text = title_text
	title.add_theme_font_size_override("font_size", DesignTokens.CAPTION)
	title.add_theme_color_override("font_color", ShopDesign.TEXT_SECONDARY)
	box.add_child(title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var stack := Control.new()
	stack.custom_minimum_size = Vector2(size_px + 20, size_px + 20)
	var frame := TextureRect.new()
	frame.texture = ShopProductIcons.texture_for_offer(frame_id)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	stack.add_child(frame)
	var avatar := TextureRect.new()
	avatar.texture = ShopProductIcons.texture_for_offer(avatar_id)
	avatar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	avatar.offset_left = 12
	avatar.offset_top = 12
	avatar.offset_right = -12
	avatar.offset_bottom = -12
	avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	stack.add_child(avatar)
	row.add_child(stack)
	var name_label := Label.new()
	name_label.text = tr("SHOP_PREVIEW_PLAYER")
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	return box
