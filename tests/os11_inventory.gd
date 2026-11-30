extends SceneTree


func _initialize() -> void:
	var inventory_script: Script = load("res://core/cosmetics/cosmetic_inventory.gd")
	var loadout_script: Script = load("res://core/cosmetics/cosmetic_loadout.gd")
	if inventory_script == null or loadout_script == null:
		printerr("OS-11 inventory: domain scripts are missing")
		quit(1)
		return
	var catalog: Resource = load("res://data/cosmetics/catalog.tres")
	var inventory: Object = inventory_script.new({"entitlements": {
		"future_item": {"ownership_scope": "LOCAL_ONLY", "acquisition_source": "future"},
		"avatar_sunrise": {"ownership_scope": "LOCAL_ONLY", "acquisition_source": "os09"}}})
	var checks: Array[bool] = []
	checks.append(inventory.owns("theme_original", catalog))
	checks.append(not inventory.owns("theme_galaxy", catalog))
	checks.append(inventory.display_id("avatar_sunrise") == "avatar_sun")
	checks.append(inventory.owns("avatar_sunrise", catalog))
	checks.append(inventory.entitlements().has("future_item"))
	checks.append(inventory.grant("theme_galaxy", "test", "test:theme", "LOCAL_ONLY", 1, 100))
	checks.append(not inventory.grant("theme_galaxy", "test", "test:theme", "LOCAL_ONLY", 1, 101))
	var loadout: Object = loadout_script.new()
	checks.append(loadout.equip("theme_galaxy", catalog, inventory))
	checks.append(not loadout.equip("theme_volcano", catalog, inventory))
	checks.append(loadout.equip("avatar_default", catalog, inventory))
	checks.append(loadout.avatar_id == "avatar_default")
	inventory.grant("badge_gold", "test", "test:gold", "LOCAL_ONLY", 1, 100)
	inventory.grant("badge_diamond", "test", "test:diamond", "LOCAL_ONLY", 1, 100)
	var selected_badges: Array[String] = ["badge_rookie", "badge_gold", "badge_diamond"]
	checks.append(loadout.set_badges(selected_badges, catalog, inventory))
	checks.append(loadout.badge_ids.size() == 3)
	var too_many_badges: Array[String] = ["badge_rookie", "badge_gold", "badge_diamond", "badge_daily"]
	checks.append(not loadout.set_badges(too_many_badges, catalog, inventory))
	checks.append(not loadout.equip("theme_missing", catalog, inventory))
	var restored: Object = loadout_script.new(loadout.to_dictionary())
	checks.append(restored.to_dictionary() == loadout.to_dictionary())
	print("OS-11 inventory: %d checks, %d failures" % [checks.size(), checks.count(false)])
	quit(1 if false in checks else 0)
