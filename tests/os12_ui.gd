extends SceneTree

var _failures: int


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var settings: Control = (load("res://scenes/settings.tscn") as PackedScene).instantiate() as Control
	root.add_child(settings)
	await process_frame
	var privacy := _find_button(settings, "MONETIZATION_PRIVACY_OPTIONS")
	_check(privacy != null and privacy.disabled, "privacy options action is safely disabled when the native consent provider is absent")
	if privacy != null:
		privacy.pressed.emit()
	var shop: Control = (load("res://scenes/cosmetic_shop.tscn") as PackedScene).instantiate() as Control
	root.add_child(shop)
	await process_frame
	var remove_ads := _find_button(shop, "MONETIZATION_REMOVE_ADS")
	var restore := _find_button(shop, "MONETIZATION_RESTORE_PURCHASES")
	_check(remove_ads != null and remove_ads.disabled, "Remove Ads purchase remains unavailable without a store provider")
	_check(restore != null and restore.disabled, "restore remains unavailable without a store provider")
	var text: String = _find_label_text(shop, "Store purchases are currently unavailable.")
	_check(not text.is_empty(), "shop explains missing store availability without showing a fabricated price")
	print("OS-12 UI: 4 checks, %d failures" % _failures)
	quit(1 if _failures > 0 else 0)


func _find_button(node: Node, key: String) -> Button:
	if node is Button and (node as Button).text in [key, tr(key)]:
		return node as Button
	for child: Node in node.get_children():
		var found: Button = _find_button(child, key)
		if found != null:
			return found
	return null


func _find_label_text(node: Node, prefix: String) -> String:
	if node is Label and (node as Label).text.begins_with(prefix):
		return (node as Label).text
	for child: Node in node.get_children():
		var found: String = _find_label_text(child, prefix)
		if not found.is_empty():
			return found
	return ""


func _check(condition: bool, message: String) -> void:
	if condition:
		return
	_failures += 1
	printerr("FAIL: " + message)
