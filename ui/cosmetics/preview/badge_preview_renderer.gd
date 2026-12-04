class_name BadgePreviewRenderer
extends VBoxContainer

var badge_id: String = ""


func configure(cosmetic_id: String) -> void:
	badge_id = cosmetic_id
	add_theme_constant_override("separation", 16)
	custom_minimum_size = Vector2(0, 220)
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	var icon := TextureRect.new()
	icon.texture = ShopProductIcons.texture_for_offer(badge_id)
	icon.custom_minimum_size = Vector2(0, 120)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(icon)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", ShopDesign.panel(ShopDesign.SURFACE_ELEVATED, ShopDesign.BORDER, 20, 16))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	var mini := TextureRect.new()
	mini.texture = icon.texture
	mini.custom_minimum_size = Vector2(56, 56)
	mini.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mini.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(mini)
	var lines := VBoxContainer.new()
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lines)
	var name_label := Label.new()
	name_label.text = tr("SHOP_PREVIEW_PLAYER")
	lines.add_child(name_label)
	var item: CosmeticDefinition = ShopServices.cosmetics().catalog.get_item(badge_id)
	var badge := Label.new()
	badge.text = tr(item.title_key) if item != null else badge_id
	badge.add_theme_color_override("font_color", ShopDesign.PRIMARY)
	lines.add_child(badge)
	add_child(card)


func cleanup() -> void:
	pass
