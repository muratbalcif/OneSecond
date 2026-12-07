extends SceneTree

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var router: Script = root.get_node("SceneRouter").get_script()
	var routes: Dictionary = router.get_script_constant_map()
	_check(ResourceLoader.exists("res://scenes/daily_dashboard.tscn"), "daily dashboard scene")
	_check(ResourceLoader.exists("res://scenes/daily_result.tscn"), "daily result scene")
	_check(String(routes.get("DAILY_DASHBOARD_PATH", "")).ends_with("daily_dashboard.tscn"), "router daily dashboard")
	_check(String(routes.get("DAILY_RESULT_PATH", "")).ends_with("daily_result.tscn"), "router daily result")
	_check(not AdPlacementPolicy.new().allows_banner("res://scenes/daily_dashboard.tscn"), "daily dashboard hides banners")
	_check(not AdPlacementPolicy.new().allows_banner("res://scenes/daily_result.tscn"), "daily result hides banners")
	_check(AdPlacementPolicy.new().allows_interstitial_mode("daily") == false, "daily blocks interstitials")
	_check(RankedTicket.SUPPORTED_MODES.has("daily"), "daily ticket mode supported")

	var locale: String = TranslationServer.get_locale()
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		_check(tr("OS21_DAILY_TITLE") != "OS21_DAILY_TITLE", "%s daily title" % language)
		_check(tr("OS21_START_CHALLENGE") != "OS21_START_CHALLENGE", "%s start challenge" % language)
		_check(tr("OS21_PRACTICE") != "OS21_PRACTICE", "%s practice" % language)
		_check(tr("OS21_STREAK_CURRENT") != "OS21_STREAK_CURRENT", "%s streak" % language)
	TranslationServer.set_locale(locale)

	print("OS-21 daily: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: %s" % label)
	else:
		print("PASS: %s" % label)
