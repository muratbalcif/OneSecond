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
	await process_frame
	var shop_content: Variant = screen.get("_content_list")
	var checks: Array[bool] = [shop_content is VBoxContainer, screen.get("_wallet") is Label]
	if shop_content is VBoxContainer:
		checks.append((shop_content as VBoxContainer).get_child_count() == 124)
	screen.set("page", &"customization")
	screen.call("_refresh")
	await process_frame
	if shop_content is VBoxContainer:
		checks.append((shop_content as VBoxContainer).get_child_count() == 120)
	checks.append(screen.has_method("_preview_item"))
	for index: int in checks.size():
		if not checks[index]: printerr("OS-11 UI: check %d failed (shop rows=%d)" % [index, (shop_content as VBoxContainer).get_child_count() if shop_content is VBoxContainer else -1])
	print("OS-11 UI: %d checks, %d failures" % [checks.size(), checks.count(false)])
	quit(1 if false in checks else 0)
