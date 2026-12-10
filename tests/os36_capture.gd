extends Node

## Manual capture for the OS-36 report (needs a window, not headless):
## godot --path . res://tests/os36_capture.tscn -- /absolute/output/folder prefix [WxH] [name ...]
## Uses a throwaway save and in-memory progression; fixture values never reach the player's profile.

const SCENE: String = "res://scenes/progression.tscn"
## [file name, page, scenario, locale, online, duration ms]
const SHOTS: Array[Array] = [
	["missions_tr", &"missions", "zero", "tr", false, 2000],
	["daily", &"daily", "new", "en", true, 2000],
	["daily_duration_selected", &"daily", "new", "en", true, 3000],
	["daily_completed", &"daily", "completed", "en", true, 2000],
	["daily_existing_record", &"daily", "record", "en", true, 2000],
	["daily_offline", &"daily", "new", "en", false, 2000],
	["daily_en", &"daily", "new", "en", true, 2000],
	["daily_tr", &"daily", "new", "tr", true, 2000],
	["weekly", &"weekly", "partial", "en", true, 2000],
	["weekly_zero_progress", &"weekly", "zero", "en", true, 2000],
	["weekly_partial_progress", &"weekly", "partial", "en", true, 2000],
	["weekly_completed", &"weekly", "completed", "en", true, 2000],
	["weekly_reward_earned", &"weekly", "claimed", "en", true, 2000],
	["weekly_en", &"weekly", "partial", "en", true, 2000],
	["weekly_tr", &"weekly", "partial", "tr", true, 2000],
]

var _folder: String


func _ready() -> void:
	_run.call_deferred()


## Fixture progression for one scenario; the real rotation picks the week's objectives.
static func progression(scenario: String, duration_ms: int) -> PlayerProgression:
	var domain := PlayerProgression.new({"profile": {"display_name": "", "total_xp": 145}})
	var now: int = ProgressionService.clock.now()
	domain.refresh(now)
	var challenge := DailyChallenge.new(ProgressionClock.day(now), duration_ms, not SettingsService.one_handed)
	if scenario in ["record", "completed"]:
		domain.data["daily_challenges"][challenge.id] = 7
	if scenario == "completed":
		domain.data["reward_ledger"]["daily:%s:completion" % challenge.date] = _entry("daily:%s:completion" % challenge.date,
			"daily", ProgressionCatalog.RULES.daily_completion_xp, now, now)
	var period: Dictionary = domain.data["weekly_challenge"]
	for item: Dictionary in period.get("items", []):
		var target: int = int(item["target"])
		match scenario:
			"partial":
				item["progress"] = mini(target - 1, 7) if item == period["items"][0] else 0
			"completed", "claimed":
				item["progress"] = target
				item["completed"] = true
	if scenario in ["completed", "claimed"]:
		period["completed"] = true
		domain.data["reward_ledger"][period["id"]] = _entry(period["id"], "weekly",
			ProgressionCatalog.RULES.weekly_completion_xp, now, now if scenario == "claimed" else 0)
	return domain


## Same shape as PlayerProgression._earn writes.
static func _entry(id: String, source: String, xp: int, earned: int, claimed: int) -> Dictionary:
	return {"transaction_id": id, "source_type": source, "source_id": id.get_slice(":", 1), "reward_type": "xp",
		"amount": xp, "entitlement_id": "", "earned_at": maxi(1, earned), "claimed_at": claimed,
		"schema_version": PlayerProgression.SCHEMA_VERSION}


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
	for shot: Array in SHOTS:
		if not only.is_empty() and not only.has(shot[0]):
			continue
		DirAccess.remove_absolute(_folder.path_join("os36-capture.json"))
		SaveService.store = SaveStore.new(_folder.path_join("os36-capture.json"))
		SaveService.store.onboarding_complete = true
		SaveService.store.round_duration_ms = shot[5]
		SaveService.store.language = shot[3]
		TranslationServer.set_locale(shot[3])
		ProgressionService.progression = progression(shot[2], shot[5])
		OnlineService.player = {}
		OnlineService.state = OnlineService.State.ONLINE if shot[4] else OnlineService.State.DEGRADED
		var screen := (load(SCENE) as PackedScene).instantiate() as Control
		screen.set("page", shot[1])
		add_child(screen)
		for frame: int in range(30):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var image: Image = get_viewport().get_texture().get_image()
		image.save_png(_folder.path_join("%s%s.png" % [shot[0], "" if prefix == "after" else "_" + prefix]))
		screen.free()
	DirAccess.remove_absolute(_folder.path_join("os36-capture.json"))
	get_tree().quit()

