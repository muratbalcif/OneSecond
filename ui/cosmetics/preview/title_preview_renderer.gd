class_name TitlePreviewRenderer
extends VBoxContainer

var title_id: String = ""


func configure(cosmetic_id: String) -> void:
	title_id = cosmetic_id
	add_theme_constant_override("separation", 16)
	custom_minimum_size = Vector2(0, 240)
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	var item: CosmeticDefinition = ShopServices.cosmetics().catalog.get_item(cosmetic_id)
	var title_text: String = tr(item.title_key) if item != null else cosmetic_id
	add_child(_card(title_text, true))
	add_child(_card(title_text, false))


func cleanup() -> void:
	pass


func _card(title_text: String, profile: bool) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", ShopDesign.panel(ShopDesign.SURFACE_ELEVATED if profile else ShopDesign.SURFACE, ShopDesign.BORDER, 20, 16))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	card.add_child(col)
	var context := Label.new()
	context.text = tr("SHOP_PREVIEW_PROFILE") if profile else tr("SHOP_PREVIEW_LEADERBOARD")
	context.add_theme_font_size_override("font_size", DesignTokens.CAPTION)
	context.add_theme_color_override("font_color", ShopDesign.TEXT_SECONDARY)
	col.add_child(context)
	var name_label := Label.new()
	name_label.text = tr("SHOP_PREVIEW_PLAYER")
	name_label.add_theme_font_size_override("font_size", DesignTokens.BODY + 4)
	name_label.add_theme_color_override("font_color", ShopDesign.TEXT_PRIMARY)
	col.add_child(name_label)
	var title := Label.new()
	title.text = title_text
	title.add_theme_font_size_override("font_size", DesignTokens.BODY)
	title.add_theme_color_override("font_color", ShopDesign.GOLD if profile else ShopDesign.CYAN)
	col.add_child(title)
	return card
