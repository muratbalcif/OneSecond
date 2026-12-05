extends Node

## Shop navigation profiler (windowed or on device): times each phase of opening the Shop tab, cold then warm.
## godot --path . res://tests/shop_profile.tscn [-- runs [prefetch]]
## Phases: load (PackedScene), instantiate, ready (_ready: build + catalog render), first frame (layout + draw).
## Also times one category switch and counts product cards. Prints one "SHOP_PROFILE" line per measurement.

const SHOP: String = "res://scenes/cosmetic_shop.tscn"


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var runs: int = int(args[0]) if not args.is_empty() else 5
	if args.size() > 1 and args[1] == "prefetch":
		# What the app does on an idle screen with bottom navigation.
		SceneRouter.prefetch_tabs()
		await get_tree().create_timer(1.5).timeout
	for run: int in runs:
		await _measure("cold" if run == 0 else "warm")
	get_tree().quit()


func _measure(label: String) -> void:
	var t0: int = Time.get_ticks_usec()
	var packed := SceneRouter.call("_packed", SHOP) as PackedScene
	var t1: int = Time.get_ticks_usec()
	var screen := packed.instantiate() as Control
	screen.set("page", &"customization")
	var t2: int = Time.get_ticks_usec()
	add_child(screen)
	var t3: int = Time.get_ticks_usec()
	await RenderingServer.frame_post_draw
	var t4: int = Time.get_ticks_usec()
	var cards: int = screen.find_children("*", "CosmeticProductCard", true, false).size()
	var t5: int = Time.get_ticks_usec()
	screen.call("_select_category", 1)
	var t6: int = Time.get_ticks_usec()
	await RenderingServer.frame_post_draw
	var t7: int = Time.get_ticks_usec()
	screen.call("_select_category", 0)
	await RenderingServer.frame_post_draw
	var t8: int = Time.get_ticks_usec()
	print("SHOP_PROFILE %s load=%.1fms instantiate=%.1fms ready=%.1fms first_frame=%.1fms total=%.1fms cards=%d switch_build=%.1fms switch_frame=%.1fms back_to_all=%.1fms" % [
		label, (t1 - t0) / 1000.0, (t2 - t1) / 1000.0, (t3 - t2) / 1000.0, (t4 - t3) / 1000.0, (t4 - t0) / 1000.0,
		cards, (t6 - t5) / 1000.0, (t7 - t5) / 1000.0, (t8 - t7) / 1000.0])
	screen.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
