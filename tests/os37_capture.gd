extends Node

## Manual capture for the OS-37 report (needs a window, not headless):
## godot --path . res://tests/os37_capture.tscn -- /absolute/output/folder [WxH] [name ...]
## Throwaway saves and a fake API; nothing reaches a server or the player's profile.

const OS37 = preload("res://tests/os37_ai_battle.gd")
const SEED: String = "0123456789abcdef0123456789abcdef"
## [file name, scene, locale, setup]
var shots: Array[Array] = [
	["ai_battle_en", "res://scenes/ai_battle.tscn", "en", "normal"],
	["ai_battle_tr", "res://scenes/ai_battle.tscn", "tr", "normal"],
	["ai_battle_legendary_selected", "res://scenes/ai_battle.tscn", "en", "legendary"],
	["matchmaking_searching", "res://scenes/matchmaking.tscn", "en", "searching"],
	["matchmaking_timeout", "res://scenes/matchmaking.tscn", "en", "timeout"],
	["matchmaking_timeout_tr", "res://scenes/matchmaking.tscn", "tr", "timeout"],
	["matchmaking_offline", "res://scenes/matchmaking.tscn", "en", "offline"],
	["battle_hud", "res://scenes/ranked.tscn", "en", "hud"],
	["result_victory", "res://scenes/ai_battle_result.tscn", "en", "WIN"],
	["result_defeat_tr", "res://scenes/ai_battle_result.tscn", "tr", "LOSS"],
	["arena_hub", "res://scenes/competition.tscn", "en", "hub"],
]
var _folder: String


func _ready() -> void:
	_run.call_deferred()


func _setup(screen: Control, shot: Array) -> void:
	var store := AiBattleStore.new(_folder.path_join("os37-capture-ai.json"))
	match str(shot[1]):
		"res://scenes/ai_battle.tscn":
			screen.set("store", store)
			screen.ready.connect(func() -> void: screen.call("select", shot[3]))
		"res://scenes/matchmaking.tscn":
			var fake := OS37.FakeApi.new()
			fake.tickets = [{"id": "t1", "state": "SEARCHING", "elapsed_ms": 7000 if shot[3] == "searching" else 15200,
				"fallback_offered": shot[3] == "timeout"}]
			screen.set("api", fake.call_api)
			screen.set("auto_poll", false)
			screen.set("store", store)
			screen.set_meta("fake", fake)
		"res://scenes/ranked.tscn":
			screen.set("ticket", RankedTicket.local_ai(SEED, "hard"))
		"res://scenes/ai_battle_result.tscn":
			screen.set("store", store)
			var win: bool = shot[3] == "WIN"
			screen.set("result", {"battle_id": "capture-" + str(shot[0]), "session_id": "", "difficulty": "hard" if win else "legendary",
				"rounds": 10, "outcome": shot[3],
				"player": {"score": 8 if win else 6, "correct": 8 if win else 6, "incorrect": 2 if win else 3, "timeouts": 0 if win else 1,
					"average_reaction_ms": 512 if win else 604},
				"bot": {"score": 7 if win else 9, "correct": 7 if win else 9, "incorrect": 3 if win else 1, "timeouts": 0,
					"average_reaction_ms": 366 if win else 226}})


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].is_absolute_path():
		get_tree().quit(1)
		return
	_folder = args[0]
	var window_size := Vector2i(390, 844)
	if args.size() > 1 and "x" in args[1]:
		var parts: PackedStringArray = args[1].split("x")
		window_size = Vector2i(int(parts[0]), int(parts[1]))
	var only: PackedStringArray = args.slice(2) if args.size() > 2 else PackedStringArray()
	get_window().size = window_size
	SaveService.store = SaveStore.new(_folder.path_join("os37-capture.json"))
	SaveService.store.onboarding_complete = true
	for shot: Array in shots:
		if not only.is_empty() and not only.has(shot[0]):
			continue
		DirAccess.remove_absolute(_folder.path_join("os37-capture-ai.json"))
		TranslationServer.set_locale(shot[2])
		SaveService.store.language = shot[2]
		var online: bool = shot[3] in ["searching", "timeout", "hub"]
		OnlineService.set("_base", "https://tests.invalid" if online else "")
		OnlineService.features = {}
		for flag: String in OS37.FLAGS:
			OnlineService.features[flag] = online
		OnlineService.player = OS37.PLAYER.duplicate() if shot[3] in ["searching", "timeout"] else {}
		OnlineService.state = OnlineService.State.ONLINE if online else OnlineService.State.OFFLINE
		var screen := (load(str(shot[1])) as PackedScene).instantiate() as Control
		_setup(screen, shot)
		add_child(screen)
		for frame: int in range(40):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_folder.path_join("%s.png" % shot[0]))
		screen.free()
	DirAccess.remove_absolute(_folder.path_join("os37-capture.json"))
	DirAccess.remove_absolute(_folder.path_join("os37-capture-ai.json"))
	get_tree().quit()
