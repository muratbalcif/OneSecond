extends RefCounted

var _tree: SceneTree


func run(runner: Node, check: Callable) -> void:
	_tree = runner.get_tree()
	var failures: Array[String] = []
	var catalog: CosmeticCatalog = load("res://data/cosmetics/catalog.tres") as CosmeticCatalog
	if catalog == null:
		check.call(false, "OS-29: catalog missing")
		return
	var cosmetics: Node = _tree.root.get_node_or_null("/root/CosmeticService")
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
	_tree.root.add_child(dialog)
	await _tree.process_frame
	var theme_item: CosmeticDefinition = catalog.get_item("theme_cyberpunk")
	dialog.open_cosmetic(theme_item, false, false, true)
	await _tree.process_frame
	var effect_item: CosmeticDefinition = catalog.get_item("effect_electric")
	dialog.open_cosmetic(effect_item, false, false, true)
	await _tree.process_frame
	dialog.close()
	await _tree.process_frame
	# Full coverage: every offer mounts a dedicated renderer (no bare-icon fallback).
	for item: CosmeticDefinition in catalog.all_items():
		dialog.open_cosmetic(item, false, false, true)
		var renderer: Node = dialog.get("_active_renderer")
		if renderer == null or renderer is TextureRect:
			failures.append("no preview renderer: %s" % item.cosmetic_id)
		if item.category == CosmeticDefinition.Category.SOUND and SoundPreviewRenderer.available_events(item.cosmetic_id).is_empty():
			failures.append("sound pack has no playable events: %s" % item.cosmetic_id)
		await _tree.process_frame
		if renderer is EffectPreviewRenderer:
			var effect_renderer := renderer as EffectPreviewRenderer
			effect_renderer.replay()
			if effect_renderer.feedback.effect_count() == 0:
				failures.append("effect replay did not play through FeedbackPlayer: %s" % item.cosmetic_id)
	for bundle: ShopBundle in catalog.bundles:
		dialog.open_bundle(bundle, 100)
		var bundle_renderer: BundlePreviewRenderer = dialog.get("_active_renderer") as BundlePreviewRenderer
		if bundle_renderer == null:
			failures.append("no bundle renderer: %s" % bundle.bundle_id)
			continue
		bundle_renderer.item_pressed.emit(bundle.item_ids[0])
		var secondary: ArcadeButton = dialog.get("_secondary")
		if dialog.get("_offer_id") != bundle.item_ids[0] or not secondary.visible:
			failures.append("bundle item navigation failed: %s" % bundle.bundle_id)
		secondary.pressed.emit()
		if dialog.get("_offer_id") != bundle.bundle_id:
			failures.append("back to bundle failed: %s" % bundle.bundle_id)
		await _tree.process_frame
	for product: PurchaseProduct in products.products:
		dialog.open_iap(product.product_id)
		var action: ArcadeButton = dialog.get("_action")
		var renderer: Node = dialog.get("_active_renderer")
		if renderer == null:
			failures.append("no iap renderer: %s" % product.product_id)
		# No store in headless tests: the price must show unavailable, never a made-up amount.
		if product.product_id.begins_with("onesecond_coins_") and (not action.disabled or action.text != dialog.tr("MONETIZATION_PRICE_UNAVAILABLE")):
			failures.append("coin pack shows price without store: %s" % product.product_id)
		await _tree.process_frame
	dialog.close()
	await _tree.process_frame
	if dialog.get("_active_renderer") != null or (dialog.get("_preview_host") as Control).get_child_count() != 0:
		failures.append("preview state not cleared on close")
	_check_dynamic_keys(catalog, products, failures)
	_check_card_tap(failures)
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
	_tree.root.add_child(screen)
	await _tree.process_frame
	var shop_preview: ProductPreviewDialog = screen.get("_preview_dialog")
	shop_preview.open_cosmetic(catalog.get_item("theme_sunset"), false, false, true)
	(shop_preview.get("_action") as ArcadeButton).pressed.emit()
	await _tree.process_frame
	if shop_preview.visible or not (screen.get("_dialog") as Control).visible:
		failures.append("buy from preview must show the confirmation sheet above the shop")
	(screen.get("_dialog") as Control).hide()
	if not screen.has_method("_preview_item"):
		failures.append("shop missing _preview_item")
	if screen.get("_preview_dialog") == null:
		failures.append("shop missing preview dialog")
	var grid: Variant = screen.get("_content_list")
	if not (grid is GridContainer) or (grid as GridContainer).columns != 2:
		failures.append("shop grid not 2 columns")
	dialog.queue_free()
	screen.queue_free()
	ShopProductIcons.clear_cache()
	await _tree.process_frame
	await _tree.process_frame
	print("OS-29 shop preview: %d offers, %d unique icons, %d failures" % [offer_ids.size(), hashes.size(), failures.size()])
	for failure: String in failures:
		printerr("FAIL: %s" % failure)
	check.call(failures.is_empty(), "OS-29 shop preview")


func _check_dynamic_keys(catalog: CosmeticCatalog, products: MonetizationProductCatalog, failures: Array[String]) -> void:
	var keys: Dictionary = {}
	for item: CosmeticDefinition in catalog.all_items():
		keys["COS_RARITY_" + item.rarity_key().to_upper()] = true
		keys["COS_METHOD_" + item.policy_key().to_upper()] = true
		keys[item.title_key] = true
		keys[item.description_key] = true
	for event_id: String in SoundPreviewRenderer.PREVIEW_EVENTS:
		keys["SHOP_SOUND_" + event_id.to_upper()] = true
	for product: PurchaseProduct in products.products:
		keys[product.display_name_key] = true
		for entitlement: String in product.entitlement_ids:
			keys["SHOP_ENT_" + entitlement.to_upper()] = true
	for language: String in ["en", "tr"]:
		var text: String = FileAccess.get_file_as_string("res://i18n/%s.po" % language)
		for key: String in keys:
			if not text.contains('msgid "%s"' % key):
				failures.append("missing %s key: %s" % [language, key])


func _check_card_tap(failures: Array[String]) -> void:
	var card := ShopProductCard.new()
	card.size = Vector2(300, 400)
	_tree.root.add_child(card)
	var opened: Array[int] = [0]
	card.preview_requested.connect(func() -> void: opened[0] += 1)
	card.call("_on_gui_input", _click(Vector2(50, 50), true))
	card.call("_on_gui_input", _click(Vector2(50, 200), false))
	if opened[0] != 0:
		failures.append("scroll drag opened card preview")
	card.call("_on_gui_input", _click(Vector2(50, 50), true))
	card.call("_on_gui_input", _click(Vector2(55, 52), false))
	if opened[0] != 1:
		failures.append("card tap did not open preview")
	card.queue_free()


func _click(at: Vector2, pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.position = at
	event.global_position = at
	return event
