extends SceneTree

## Icon contact sheet for the OS-29 report: godot --headless --path . --script res://tests/os29_icon_sheet.gd -- /abs/out.png


func _initialize() -> void:
	var catalog: CosmeticCatalog = load("res://data/cosmetics/catalog.tres")
	var ids: Array[String] = []
	for item: CosmeticDefinition in catalog.all_items():
		ids.append(item.cosmetic_id)
	for b: ShopBundle in catalog.bundles:
		ids.append(b.bundle_id)
	var products: MonetizationProductCatalog = load("res://data/monetization/product_catalog.tres")
	for p: PurchaseProduct in products.products:
		ids.append(p.product_id)
	var cell := 72
	var cols := 12
	var sheet := Image.create(cols * cell, ceili(ids.size() / float(cols)) * cell, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("#0B1020"))
	for i: int in ids.size():
		var img: Image = (load(ShopProductIcons.path_for_offer(ids[i])) as Texture2D).get_image()
		img.convert(Image.FORMAT_RGBA8)
		img.resize(64, 64, Image.INTERPOLATE_BILINEAR)
		sheet.blend_rect(img, Rect2i(0, 0, 64, 64), Vector2i((i % cols) * cell + 4, (i / cols) * cell + 4))
	sheet.save_png(OS.get_cmdline_user_args()[0])
	print(", ".join(ids))
	quit()
