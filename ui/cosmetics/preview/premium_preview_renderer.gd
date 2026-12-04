class_name PremiumPreviewRenderer
extends VBoxContainer

var product_id: String = ""


func configure(iap_product_id: String) -> void:
	product_id = iap_product_id
	add_theme_constant_override("separation", 12)
	custom_minimum_size = Vector2(0, 260)
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	var icon := TextureRect.new()
	icon.texture = ShopProductIcons.texture_for_offer(product_id)
	icon.custom_minimum_size = Vector2(0, 120)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(icon)
	var catalog: MonetizationProductCatalog = load("res://data/monetization/product_catalog.tres")
	var definition: PurchaseProduct = catalog.get_product(product_id) if catalog != null else null
	if definition == null:
		return
	var desc := Label.new()
	desc.text = tr(definition.description_key)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", DesignTokens.BODY)
	desc.add_theme_color_override("font_color", ShopDesign.TEXT_SECONDARY)
	add_child(desc)
	match product_id:
		"onesecond_remove_ads":
			_bullet(tr("SHOP_REMOVE_BANNER"))
			_bullet(tr("SHOP_REMOVE_INTERSTITIAL"))
			_bullet(tr("SHOP_REWARDED_REMAINS"))
		"onesecond_supporter_pack":
			for entitlement: String in definition.entitlement_ids:
				_bullet(entitlement)
		"onesecond_premium_themes", "onesecond_premium_cosmetics":
			for entitlement: String in definition.entitlement_ids:
				_bullet(entitlement)


func cleanup() -> void:
	pass


func _bullet(text: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var mark := Label.new()
	mark.text = "•"
	mark.add_theme_color_override("font_color", ShopDesign.PRIMARY)
	row.add_child(mark)
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", DesignTokens.CAPTION + 2)
	row.add_child(label)
	add_child(row)
