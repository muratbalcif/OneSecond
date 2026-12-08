extends SceneTree

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check(ResourceLoader.exists("res://scenes/competition.tscn"), "competition hub scene exists")
	_check(ResourceLoader.exists("res://scenes/competition_leaderboards.tscn"), "leaderboard scene exists")
	_check(ResourceLoader.exists("res://ui/competition/competition_hub_screen.gd"), "competition hub script exists")
	_check(ResourceLoader.exists("res://ui/competition/leaderboard_screen.gd"), "leaderboard script exists")
	var navigation_constants: Dictionary = load("res://ui/components/arcade_bottom_navigation.gd").get_script_constant_map()
	var routes: Dictionary = root.get_node("SceneRouter").get_script().get_script_constant_map()
	_check(navigation_constants["DESTINATIONS"][1]["key"] == "NAV_COMPETITION", "bottom nav uses Competition")
	_check(navigation_constants["DESTINATIONS"][1]["icon"] == &"trophy", "competition nav uses trophy icon")
	_check(routes["COMPETITION_PATH"] == "res://scenes/competition.tscn", "router exposes competition path")
	_check(routes["COMPETITION_LEADERBOARDS_PATH"] == "res://scenes/competition_leaderboards.tscn",
		"router exposes leaderboard path")

	var locale: String = TranslationServer.get_locale()
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		_check(tr("OS19_COMPETITION") != "OS19_COMPETITION", "%s translates competition title" % language)
		_check(tr("OS19_LEADERBOARDS") != "OS19_LEADERBOARDS", "%s translates leaderboards" % language)
		_check(tr("OS19_EMPTY_LEADERBOARD") != "OS19_EMPTY_LEADERBOARD", "%s translates empty state" % language)
		_check(tr("OS19_SCOPE_GLOBAL") != "OS19_SCOPE_GLOBAL", "%s translates global scope" % language)
		_check(tr("OS19_PERIOD_WEEKLY") != "OS19_PERIOD_WEEKLY", "%s translates weekly period" % language)
		_check(tr("NAV_COMPETITION") != "NAV_COMPETITION", "%s translates competition nav" % language)
	TranslationServer.set_locale(locale)

	print("OS-19 competition: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: %s" % label)
	else:
		print("PASS: %s" % label)
