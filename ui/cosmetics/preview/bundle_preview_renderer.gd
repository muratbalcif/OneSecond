class_name BundlePreviewRenderer
extends VBoxContainer

signal item_pressed(cosmetic_id: String)

var bundle: ShopBundle


func configure(shop_bundle: ShopBundle) -> void:
	bundle = shop_bundle
	add_theme_constant_override("separation", 12)
	custom_minimum_size = Vector2(0, 280)
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	var heading := Label.new()
	heading.text = tr("SHOP_INCLUDED_ITEMS")
	heading.add_theme_font_size_override("font_size", DesignTokens.BODY)
	heading.add_theme_color_override("font_color", ShopDesign.TEXT_SECONDARY)
	add_child(heading)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	add_child(grid)
	var owned_count: int = 0
	for cosmetic_id: String in bundle.item_ids:
		var item: CosmeticDefinition = ShopServices.cosmetics().catalog.get_item(cosmetic_id)
		var owned: bool = ShopServices.cosmetics().owned(cosmetic_id)
		if owned:
			owned_count += 1
		var cell := Button.new()
		cell.custom_minimum_size = Vector2(0, 150)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.clip_text = true
		var style := ShopDesign.panel(ShopDesign.SURFACE_ELEVATED, ShopDesign.PRIMARY if owned else ShopDesign.BORDER, 16, 10)
		cell.add_theme_stylebox_override("normal", style)
		cell.add_theme_stylebox_override("hover", style)
		cell.add_theme_stylebox_override("pressed", style)
		# Button is not a container: anchor the row to fill the cell.
		var body := HBoxContainer.new()
		body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		body.offset_left = 12
		body.offset_top = 8
		body.offset_right = -12
		body.offset_bottom = -8
		body.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body.add_theme_constant_override("separation", 10)
		cell.add_child(body)
		var icon := TextureRect.new()
		icon.texture = ShopProductIcons.texture_for_offer(cosmetic_id)
		icon.custom_minimum_size = Vector2(96, 96)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body.add_child(icon)
		var lines := VBoxContainer.new()
		lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_child(lines)
		var name_label := Label.new()
		name_label.text = tr(item.title_key) if item != null else cosmetic_id
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_label.add_theme_font_size_override("font_size", DesignTokens.CAPTION + 4)
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lines.add_child(name_label)
		var owned_label := Label.new()
		owned_label.text = tr("COS_OWNED") if owned else tr("SHOP_NOT_OWNED")
		owned_label.add_theme_font_size_override("font_size", DesignTokens.CAPTION)
		owned_label.add_theme_color_override("font_color", ShopDesign.PRIMARY if owned else ShopDesign.TEXT_SECONDARY)
		owned_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lines.add_child(owned_label)
		cell.pressed.connect(func() -> void: item_pressed.emit(cosmetic_id))
		grid.add_child(cell)
	var full: int = 0
	for cosmetic_id: String in bundle.item_ids:
		var item: CosmeticDefinition = ShopServices.cosmetics().catalog.get_item(cosmetic_id)
		if item != null and item.unlock_policy == CosmeticDefinition.UnlockPolicy.COIN_PURCHASE:
			full += item.price_sc
	var price: int = bundle.price_for_unowned(ShopServices.cosmetics().catalog, ShopServices.cosmetics().inventory.entitlements())
	if full > price and price > 0:
		var savings := Label.new()
		savings.text = tr("SHOP_BUNDLE_SAVE") % (full - price)
		savings.add_theme_color_override("font_color", ShopDesign.GOLD)
		savings.add_theme_font_size_override("font_size", DesignTokens.CAPTION)
		add_child(savings)
	var owned_summary := Label.new()
	owned_summary.text = tr("SHOP_BUNDLE_OWNED_COUNT") % [owned_count, bundle.item_ids.size()]
	owned_summary.add_theme_color_override("font_color", ShopDesign.TEXT_SECONDARY)
	owned_summary.add_theme_font_size_override("font_size", DesignTokens.CAPTION)
	add_child(owned_summary)


func cleanup() -> void:
	pass
