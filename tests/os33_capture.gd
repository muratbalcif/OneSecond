extends Node

## Manual capture for the OS-33 report (needs a window, not headless):
## godot --path . res://tests/os33_capture.tscn -- /absolute/output/folder prefix [WxH] [name ...]
## Uses a throwaway profile. The progression numbers below are a capture-only fixture; production reads the
## player's own save. The player's real save is never opened for writing.

const FIXTURE_PROGRESSION: Dictionary = {
	"profile": {"display_name": "", "total_xp": 145, "total_successful_rounds": 7, "total_completed_runs": 12,
		"longest_correct_streak": 6, "current_daily_streak": 0},
	"unlocked_achievements": {"ACH_001": 1764900000, "ACH_002": 1764910000, "ACH_011": 1764920000},
}
const FIXTURE_PLAYER: Dictionary = {
	"id": "capture-player", "publicCode": "RR-CAPTURE", "username": "reflex_ace", "displayName": "Reflex Ace",
	"has_password": true, "accountState": "linked",
}
## Owned (not equipped) items so the grid shows every card state.
const FIXTURE_OWNED: Array[String] = ["theme_ocean", "avatar_ninja"]
## [file name, scene, page, signed in, locale, category]
const SHOTS: Array[Array] = [
	["profile", "progression", &"profile", false, "en", -1],
	["profile_guest", "progression", &"profile", false, "en", -1],
	["profile_authenticated", "progression", &"profile", true, "en", -1],
	["profile_tr", "progression", &"profile", false, "tr", -1],
	["customize", "shop", &"customization", false, "en", 1],
	["customize_all", "shop", &"customization", false, "en", 0],
	["customize_themes", "shop", &"customization", false, "en", 1],
	["customize_shapes", "shop", &"customization", false, "en", 2],
	["customize_effects", "shop", &"customization", false, "en", 3],
	["customize_sounds", "shop", &"customization", false, "en", 4],
	["customize_avatars", "shop", &"customization", false, "en", 5],
	["customize_frames", "shop", &"customization", false, "en", 6],
	["customize_titles", "shop", &"customization", false, "en", 7],
	["customize_preview", "shop", &"customization", false, "en", 1],
	["customize_tr", "shop", &"customization", false, "tr", 1],
	["customize_bundles", "shop", &"customization", false, "en", 9],
	["shop_sc", "shop", &"sc", false, "en", -1],
	["shop_sc_tr", "shop", &"sc", false, "tr", -1],
]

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
	var window_size := Vector2i(390, 844)
	if args.size() > 2 and "x" in args[2]:
		var parts: PackedStringArray = args[2].split("x")
		window_size = Vector2i(int(parts[0]), int(parts[1]))
	var only: PackedStringArray = args.slice(3) if args.size() > 3 else PackedStringArray()
	get_window().size = window_size
	DirAccess.remove_absolute(_folder.path_join("os33-capture.json"))
	SaveService.store = SaveStore.new(_folder.path_join("os33-capture.json"))
	SaveService.store.onboarding_complete = true
	ProgressionService.progression = PlayerProgression.new(FIXTURE_PROGRESSION)
	if ProgressionService.changed.is_connected(CosmeticService._on_progression_changed):
		ProgressionService.changed.disconnect(CosmeticService._on_progression_changed)
	CosmeticService._ready()
	for id: String in FIXTURE_OWNED:
		CosmeticService.inventory.grant(id, "capture_fixture", "capture:" + id, "LOCAL_ONLY",
			CosmeticService.catalog.catalog_version, 1764900000)
	for flag: String in ["FEATURE_ONLINE_AUTH", "FEATURE_USERNAME_AUTH", "FEATURE_GUEST_ACCOUNT_UPGRADE"]:
		OnlineService.features[flag] = true
	for shot: Array in SHOTS:
		if not only.is_empty() and not only.has(shot[0]):
			continue
		TranslationServer.set_locale(shot[4])
		SaveService.store.language = shot[4]
		OnlineService.player = FIXTURE_PLAYER.duplicate() if shot[3] else {}
		OnlineService.state = OnlineService.State.ONLINE if shot[3] else OnlineService.State.OFFLINE
		var path: String = "res://scenes/%s.tscn" % ("progression" if shot[1] == "progression" else "cosmetic_shop")
		var screen: Control = (load(path) as PackedScene).instantiate() as Control
		screen.set("page", shot[2])
		add_child(screen)
		await _settle()
		if int(shot[5]) >= 0 and screen.has_method("_select_category"):
			screen.call("_select_category", int(shot[5]))
		if shot[0] == "customize_preview":
			await _settle()
			var item: CosmeticDefinition = CosmeticService.catalog.get_item("theme_cyberpunk")
			screen.call("_open_product_preview", item, false, false, true)
			await _settle()
			await get_tree().create_timer(0.4).timeout
		if OS.has_environment("OS33_DUMP"):
			_dump(screen, 0)
		await _image("%s%s" % [shot[0], "" if prefix == "after" else "_" + prefix])
		screen.free()
	get_tree().quit()


func _settle() -> void:
	for frame: int in range(12):
		await get_tree().process_frame


func _image(name: String) -> void:
	await _settle()
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	if image.save_png(_folder.path_join("%s.png" % name)) != OK:
		push_error("Screenshot could not be saved for %s" % name)


func _dump(node: Node, depth: int) -> void:
	if node is Control and depth < 14:
		var c := node as Control
		if c.size.x > get_viewport().get_visible_rect().size.x - 20.0 or c.get_global_rect().end.x > get_viewport().get_visible_rect().size.x + 1.0:
			print("  ".repeat(depth), c.name, " ", c.get_class(), " min=", c.get_combined_minimum_size(), " size=", c.size)
	for child: Node in node.get_children():
		_dump(child, depth + 1)
