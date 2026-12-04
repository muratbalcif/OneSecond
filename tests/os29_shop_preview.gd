extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var failures: Array[String] = []
	var catalog: CosmeticCatalog = load("res://data/cosmetics/catalog.tres") as CosmeticCatalog
	if catalog == null:
		printerr("OS-29: catalog missing")
		quit(1)
		return
	var cosmetics: Node = root.get_node_or_null("/root/CosmeticService")
	if cosmetics == null:
		failures.append("CosmeticService autoload missing")
	var offer_ids := PackedStringArray()
	for item: CosmeticDefinition in catalog.all_items():
		offer_ids.append(item.cosmetic_id)
		if item.preview_reference.is_empty() or not ResourceLoader.exists(item.preview_reference):
			failures.append("missing preview asset: %s" % item.cosmetic_id)
		var icon_path: String = ShopProductIcons.cosmetic_path(item.cosmetic_id)
		if not ResourceLoader.exists(icon_path):
			failures.append("missing shop icon: %s" % item.cosmetic_id)
		match item.category:
			CosmeticDefinition.Category.THEME:
				var theme: ThemeDefinition = load(item.asset_reference) as ThemeDefinition
				if theme == null or theme.theme_id != item.cosmetic_id:
					failures.append("theme preview null: %s" % item.cosmetic_id)
			CosmeticDefinition.Category.SHAPE:
				var skin: ShapeSkinDefinition = load(item.asset_reference) as ShapeSkinDefinition
				if skin == null or skin.skin_id != item.cosmetic_id:
					failures.append("shape preview null: %s" % item.cosmetic_id)
			CosmeticDefinition.Category.EFFECT:
				var pack: EffectPackDefinition = load(item.asset_reference) as EffectPackDefinition
				if pack == null or pack.pack_id != item.cosmetic_id:
					failures.append("effect preview null: %s" % item.cosmetic_id)
			CosmeticDefinition.Category.SOUND:
				var sound: SoundPackDefinition = load(item.asset_reference) as SoundPackDefinition
				if sound == null or sound.stream_for("correct") == null:
					failures.append("sound preview null: %s" % item.cosmetic_id)
	for bundle: ShopBundle in catalog.bundles:
		offer_ids.append(bundle.bundle_id)
		if not ResourceLoader.exists(ShopProductIcons.bundle_path(bundle.bundle_id)):
			failures.append("missing bundle icon: %s" % bundle.bundle_id)
	var products: MonetizationProductCatalog = load("res://data/monetization/product_catalog.tres") as MonetizationProductCatalog
	for product: PurchaseProduct in products.products:
		offer_ids.append(product.product_id)
		if not ResourceLoader.exists(ShopProductIcons.iap_path(product.product_id)):
			failures.append("missing iap icon: %s" % product.product_id)
	var missing: PackedStringArray = ShopProductIcons.missing_paths(offer_ids)
	for id: String in missing:
		failures.append("registry missing path: %s" % id)
	var hashes: Dictionary = {}
	for offer_id: String in offer_ids:
		var path: String = ShopProductIcons.path_for_offer(offer_id)
		if not ResourceLoader.exists(path):
			continue
		var absolute: String = ProjectSettings.globalize_path(path)
		var digest: String = FileAccess.get_md5(absolute)
		if digest.is_empty():
			failures.append("unreadable icon: %s" % offer_id)
			continue
		if hashes.has(digest):
			failures.append("duplicate icon hash %s == %s" % [hashes[digest], offer_id])
		else:
			hashes[digest] = offer_id
	var wallet_before: int = int(cosmetics.wallet_balance()) if cosmetics != null else -1
	var loadout_before: Dictionary = cosmetics.loadout.to_dictionary() if cosmetics != null else {}
	var dialog := ProductPreviewDialog.new()
	root.add_child(dialog)
	await process_frame
	var theme_item: CosmeticDefinition = catalog.get_item("theme_cyberpunk")
	dialog.open_cosmetic(theme_item, false, false, true)
	await process_frame
	var effect_item: CosmeticDefinition = catalog.get_item("effect_electric")
	dialog.open_cosmetic(effect_item, false, false, true)
	await process_frame
	dialog.close()
	await process_frame
	if cosmetics != null and int(cosmetics.wallet_balance()) != wallet_before:
		failures.append("preview changed wallet")
	if cosmetics != null and cosmetics.loadout.to_dictionary() != loadout_before:
		failures.append("preview changed loadout")
	# Service helpers exist for isolation-safe previews.
	if cosmetics != null:
		if cosmetics.theme_preview("theme_ocean") == null:
			failures.append("theme_preview helper failed")
		if cosmetics.shape_skin_preview("shape_neon") == null:
			failures.append("shape_skin_preview helper failed")
		if cosmetics.effect_pack_preview("effect_confetti") == null:
			failures.append("effect_pack_preview helper failed")
		if cosmetics.sound_event_stream("sound_arcade", "ui_click") == null:
			failures.append("sound_event_stream helper failed")
	var scene: PackedScene = load("res://scenes/cosmetic_shop.tscn") as PackedScene
	var screen: Control = scene.instantiate() as Control
	root.add_child(screen)
	await process_frame
	if not screen.has_method("_preview_item"):
		failures.append("shop missing _preview_item")
	if screen.get("_preview_dialog") == null:
		failures.append("shop missing preview dialog")
	var grid: Variant = screen.get("_content_list")
	if not (grid is GridContainer) or (grid as GridContainer).columns != 2:
		failures.append("shop grid not 2 columns")
	print("OS-29 shop preview: %d offers, %d unique icons, %d failures" % [offer_ids.size(), hashes.size(), failures.size()])
	for failure: String in failures:
		printerr("FAIL: %s" % failure)
	quit(1 if not failures.is_empty() else 0)
