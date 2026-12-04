extends Node

## Manual capture for the OS-29 report (needs a window, not headless):
## godot --path . res://tests/os29_capture.tscn -- /absolute/output/folder

var _folder: String


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_absolute_path():
		get_tree().quit(1)
		return
	_folder = args[0]
	# Throwaway profile: captures never touch the player's save.
	SaveService.store = SaveStore.new(_folder.path_join("capture-profile.json"))
	SaveService.store.onboarding_complete = true
	var catalog: CosmeticCatalog = CosmeticService.catalog
	var cosmetic_shots: Dictionary = {
		"theme": "theme_cyberpunk", "shape": "shape_neon", "effect": "effect_fireworks",
		"sound": "sound_arcade", "avatar": "avatar_dragon", "frame": "frame_gold", "title": "title_legend",
	}
	for locale: String in ["en", "tr"]:
		TranslationServer.set_locale(locale)
		SaveService.store.language = locale
		get_window().size = Vector2i(405, 860)
		var screen: Control = (load("res://scenes/cosmetic_shop.tscn") as PackedScene).instantiate() as Control
		add_child(screen)
		await _image(locale, "01-shop-grid")
		var dialog: ProductPreviewDialog = screen.get("_preview_dialog")
		for kind: String in cosmetic_shots:
			var item: CosmeticDefinition = catalog.get_item(cosmetic_shots[kind])
			if item == null:
				continue
			dialog.open_cosmetic(item, false, false, item.unlock_policy == CosmeticDefinition.UnlockPolicy.COIN_PURCHASE)
			if kind == "effect":
				(dialog.get("_secondary") as ArcadeButton).pressed.emit()
			await _image(locale, "02-preview-" + kind)
		if not catalog.bundles.is_empty():
			dialog.open_bundle(catalog.bundles[0], 1200)
			await _image(locale, "03-preview-bundle")
		dialog.open_iap("onesecond_coins_4000")
		await _image(locale, "04-preview-coins")
		dialog.open_iap("onesecond_remove_ads")
		await _image(locale, "05-preview-remove-ads")
		dialog.close()
		screen.free()
	get_tree().quit()


func _image(locale: String, name: String) -> void:
	for frame: int in range(6):
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	if image.save_png(_folder.path_join("%s-%s.png" % [locale, name])) != OK:
		push_error("Screenshot could not be saved for %s" % name)
