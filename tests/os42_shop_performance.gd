extends RefCounted

## Shop performance: the first screen of cards is built in the navigation frame and the rest per frame, category
## switches reuse card instances, an ownership/equip change rebuilds only that card, a newer switch cancels an
## older fill, closing the Shop leaves no orphan cards, and tab scenes are prefetched on a worker thread.

const SHOP: String = "res://scenes/cosmetic_shop.tscn"

var _check: Callable
var _runner: Node
var _view: SubViewport


func run(runner: Node, check: Callable, directory: String) -> void:
	_runner = runner
	_check = check
	var saved_store: SaveStore = SaveService.store
	DirAccess.remove_absolute(directory.path_join("os42-profile.json"))
	SaveService.store = SaveStore.new(directory.path_join("os42-profile.json"))
	SaveService.store.onboarding_complete = true
	_view = SubViewport.new()
	_view.size = Vector2i(1080, 2337)
	runner.add_child(_view)
	var total: int = CosmeticService.catalog.all_items().size()
	var first_batch: int = int(load("res://ui/cosmetics/shop_screen.gd").get_script_constant_map()["FIRST_BATCH"])
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	var screen := (load(SHOP) as PackedScene).instantiate() as Control
	screen.set("page", &"customization")
	_view.add_child(screen)
	_check.call(_cards(screen).size() == mini(first_batch, total), "the first screen of cards is built in the navigation frame")
	await _frames(14)
	_check.call(_cards(screen).size() == total, "the remaining cards arrive over the next frames (%d/%d)" % [_cards(screen).size(), total])
	var first: Node = _cards(screen)[0]
	screen.call("_select_category", 3)
	screen.call("_select_category", 0)
	await _filled(screen, total)
	_check.call(_cards(screen).size() == total and _cards(screen).count(first) == 1,
		"switching away and back reuses card instances without duplicates (%d/%d, first %d)" % [
			_cards(screen).size(), total, _cards(screen).count(first)])
	var item: CosmeticDefinition = CosmeticService.catalog.all_items()[0]
	var reused: Array = _cards(screen).filter(func(card: Node) -> bool: return card != first)
	screen.call("_refresh")
	await _filled(screen, total)
	var again: Array = _cards(screen)
	_check.call(again.has(first) and reused.all(func(card: Node) -> bool: return again.has(card)),
		"a refresh with unchanged ownership rebuilds nothing")
	(first as Control).set_meta("state_key", "stale")
	screen.call("_refresh")
	await _filled(screen, total)
	_check.call((not is_instance_valid(first) or not _cards(screen).has(first)) and _cards(screen).size() == total,
		"a card whose owned/equipped state changed (%s) is rebuilt" % item.cosmetic_id)
	screen.queue_free()
	await _frames(3)
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_check.call(orphans_after <= orphans_before, "closing the Shop leaves no orphan cards (%d -> %d)" % [orphans_before, orphans_after])

	SceneRouter.prefetch_tabs()
	var shop_ready: bool = ResourceLoader.has_cached(SHOP) or ResourceLoader.load_threaded_get_status(SHOP) in [
		ResourceLoader.THREAD_LOAD_IN_PROGRESS, ResourceLoader.THREAD_LOAD_LOADED]
	_check.call(shop_ready, "the Shop scene is cached or loading on a worker thread")
	var packed := SceneRouter.call("_packed", SHOP) as PackedScene
	_check.call(packed != null, "navigation takes the prefetched Shop scene")
	_view.queue_free()
	SaveService.store = saved_store


func _cards(screen: Node) -> Array:
	var grid: Node = screen.find_child("ProductGrid", true, false)
	return grid.get_children().filter(func(node: Node) -> bool: return not node.is_queued_for_deletion())


## Waits until the batched fill has added every card (or the frame budget runs out).
func _filled(screen: Node, total: int) -> void:
	for frame: int in 40:
		if _cards(screen).size() >= total:
			return
		await _runner.get_tree().process_frame


func _frames(count: int) -> void:
	for frame: int in count:
		await _runner.get_tree().process_frame
