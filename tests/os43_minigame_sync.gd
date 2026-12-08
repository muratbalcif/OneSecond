extends SceneTree

## Admin → backend → Godot: ingests the exact public /config document the backend e2e wrote after a Studio-style
## publish, then checks validation, caching and that only the next run applies it. Skips without a fixture.
const CasualLiveOps = preload("res://core/modes/casual_live_ops.gd")
const LiveOps = preload("res://services/online/live_ops_config.gd")
var _failures: int


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var fixture: String = args[0] if not args.is_empty() else OS.get_environment("OS43_MINIGAMES_FIXTURE")
	if fixture.is_empty() or not FileAccess.file_exists(fixture):
		print("SKIP os43_minigame_sync: no backend fixture")
		quit(0)
		return
	var document: Variant = JSON.parse_string(FileAccess.get_file_as_string(fixture))
	var rules := load("res://data/game_rules.tres") as GameRules
	var config := LiveOps.new(rules.registry, str(ProjectSettings.get_setting("application/config/version", "1.0.0")))
	var before: Dictionary = config.games_snapshot()
	_check(document is Dictionary and config.ingest(document, "network"), "client accepts the backend's public config")
	var version: int = config.version("minigames")
	_check(version > 0 and config.errors.is_empty(), "published minigames version is validated and applied: v%d" % version)
	var games: Dictionary = config.games_snapshot()
	_check(games.get("quick_math", {}).get("enabled") == false, "disabled game arrives from Studio")
	_check(int(games.get("tap_target", {}).get("weight", 0)) == 60, "selection weight arrives from Studio")
	_check(before.is_empty(), "a run started before the fetch keeps the bundled rules")
	var settings := RunConfiguration.new(1000, true, false, true, &"classic")
	var snapshot: RunConfigurationSnapshot = settings.snapshot(73)
	var applied: Dictionary = CasualLiveOps.for_run(rules.registry, snapshot, games)
	var pool: Array[MiniGameDefinition] = CasualLiveOps.filtered(ModePolicy.eligible_for(rules.registry, snapshot, 5), snapshot, 5, applied)
	_check(not applied.is_empty() and not pool.any(func(game: MiniGameDefinition) -> bool: return game.id == &"quick_math"),
		"the next casual run excludes the disabled game")
	_check(int(CasualLiveOps.weights(applied).get(&"tap_target", 0)) == 60, "the next casual run uses the published weight")
	var path: String = OS.get_environment("TMPDIR").path_join("os43-minigame-sync-%d.json" % Time.get_ticks_usec())
	_check(config.save_cache(path, "https://fixture.test"), "applied publication is cached")
	var offline := LiveOps.new(rules.registry, str(ProjectSettings.get_setting("application/config/version", "1.0.0")))
	offline.load_cache(path, "https://fixture.test")
	_check(offline.version("minigames") == version and offline.source("minigames") == "cache", "offline start reuses the cached version")
	DirAccess.remove_absolute(path)
	print("OS43 MINIGAME SYNC: %d failure(s)" % _failures)
	quit(1 if _failures else 0)


func _check(passed: bool, label: String) -> void:
	if not passed:
		_failures += 1
	print(("PASS " if passed else "FAIL ") + label)
