class_name CoinPackPreviewRenderer
extends VBoxContainer

var product_id: String = ""


func configure(iap_product_id: String) -> void:
	product_id = iap_product_id
	add_theme_constant_override("separation", 16)
	custom_minimum_size = Vector2(0, 240)
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	var icon := TextureRect.new()
	icon.texture = ShopProductIcons.texture_for_offer(product_id)
	icon.custom_minimum_size = Vector2(0, 140)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(icon)
	var catalog: MonetizationProductCatalog = load("res://data/monetization/product_catalog.tres")
	var definition: PurchaseProduct = catalog.get_product(product_id) if catalog != null else null
	var amount := Label.new()
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	amount.text = tr("SHOP_SC_AMOUNT") % (definition.coin_amount if definition != null else 0)
	amount.add_theme_font_size_override("font_size", DesignTokens.HEADING)
	amount.add_theme_color_override("font_color", ShopDesign.GOLD)
	add_child(amount)
	var price := Label.new()
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var monetization: Node = ShopServices.monetization()
	var store_row: PurchaseResult = monetization.store_product(product_id) if monetization != null else null
	if store_row != null and not store_row.localized_price.is_empty() and store_row.status == "AVAILABLE":
		price.text = store_row.localized_price
	else:
		price.text = tr("MONETIZATION_PRICE_UNAVAILABLE")
	price.add_theme_font_size_override("font_size", DesignTokens.BODY)
	price.add_theme_color_override("font_color", ShopDesign.TEXT_PRIMARY)
	add_child(price)


func cleanup() -> void:
	pass
