extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var scene: PackedScene = load("res://scenes/cosmetic_shop.tscn") as PackedScene
	var screen: Control = scene.instantiate() as Control if scene != null else null
	if screen == null:
		printerr("OS-11 UI: shop scene could not be loaded")
		quit(1)
		return
	root.add_child(screen)
	for frame: int in 30:
		await process_frame
	var shop_content: Variant = screen.get("_content_list")
	var checks: Array[bool] = [shop_content is GridContainer, screen.get("_wallet") is Label]
	if shop_content is GridContainer:
		var service: Node = screen.get_node("/root/CosmeticService")
		var coin_items: int = service.catalog.all_items().filter(func(item: CosmeticDefinition) -> bool:
			return item.unlock_policy == CosmeticDefinition.UnlockPolicy.COIN_PURCHASE).size()
		checks.append((shop_content as GridContainer).get_child_count() == coin_items)
	screen.set("page", &"customization")
	screen.call("_refresh")
	for frame: int in 30:
		await process_frame
	if shop_content is GridContainer:
		var catalog: CosmeticCatalog = screen.get_node("/root/CosmeticService").catalog
		checks.append((shop_content as GridContainer).get_child_count() == catalog.all_items().size())
	checks.append(screen.has_method("_preview_item"))
	for index: int in checks.size():
		if not checks[index]: printerr("OS-11 UI: check %d failed (shop cards=%d)" % [index, (shop_content as GridContainer).get_child_count() if shop_content is GridContainer else -1])
	print("OS-11 UI: %d checks, %d failures" % [checks.size(), checks.count(false)])
	quit(1 if false in checks else 0)
