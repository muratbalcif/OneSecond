extends Node

## Manual capture for the OS-30 report (needs a window, not headless):
## godot --path . res://tests/os30_capture.tscn -- /absolute/output/folder [prefix] [WxH ...]
## Season data here is a capture-only fixture; production reads /seasons/current.

const FIXTURE_SEASON: Dictionary = {
	"id": "capture-season", "season_number": 5, "title_key": "OS24_SEASON_TITLE_01",
	"status": "ACTIVE", "remaining_ms": (12 * 24 + 14) * 3_600_000,
}

var _folder: String


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].is_absolute_path():
		get_tree().quit(1)
		return
	_folder = args[0]
	var prefix: String = args[1] if args.size() > 1 else "after"
	var sizes: Array[Vector2i] = [Vector2i(390, 674)]
	if args.size() > 2:
		sizes.clear()
		for item: String in args.slice(2):
			var parts: PackedStringArray = item.split("x")
			sizes.append(Vector2i(int(parts[0]), int(parts[1])))
	# Throwaway profile: captures never touch the player's save.
	SaveService.store = SaveStore.new(_folder.path_join("capture-profile.json"))
	SaveService.store.onboarding_complete = true
	var progression: PlayerProgression = ProgressionService.progression
	progression.data["profile"]["total_xp"] = ProgressionCatalog.threshold(2) \
		+ (ProgressionCatalog.threshold(3) - ProgressionCatalog.threshold(2)) * 63 / 100
	# Capture-only: pretend discovery returned these flags so tiles show their live copy (player stays signed out).
	for flag: String in ["FEATURE_ONLINE_AUTH", "FEATURE_USERNAME_AUTH", "FEATURE_SEASONS", "FEATURE_RANKED_PLAY",
			"FEATURE_GLOBAL_LEADERBOARDS", "FEATURE_DUELS", "FEATURE_FRIENDS", "FEATURE_ONLINE_DAILY_CHALLENGES"]:
		OnlineService.features[flag] = true
	for locale: String in ["en", "tr"]:
		TranslationServer.set_locale(locale)
		for window_size: Vector2i in sizes:
			get_window().size = window_size
			var suffix: String = "%s-%dx%d" % [locale, window_size.x, window_size.y]
			for variant: String in ["arena", "arena-signed-out"]:
				OnlineService.state = OnlineService.State.OFFLINE
				var arena: Control = (load("res://scenes/competition.tscn") as PackedScene).instantiate() as Control
				add_child(arena)
				await _settle()
				var card: Node = arena.get("_season_card")
				if variant == "arena" and card != null and card.has_method("apply_season"):
					card.call("apply_season", FIXTURE_SEASON, {})
				await _image("%s-%s-%s" % [prefix, variant, suffix])
				arena.free()
			var screen: Control = (load("res://scenes/progression.tscn") as PackedScene).instantiate() as Control
			add_child(screen)
			await _image("%s-progression-%s" % [prefix, suffix])
			screen.free()
	get_tree().quit()


func _settle() -> void:
	for frame: int in range(8):
		await get_tree().process_frame


func _image(name: String) -> void:
	await _settle()
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	if image.save_png(_folder.path_join("%s.png" % name)) != OK:
		push_error("Screenshot could not be saved for %s" % name)
