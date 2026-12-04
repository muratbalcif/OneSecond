extends SceneTree

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check(ResourceLoader.exists("res://scenes/season_dashboard.tscn"), "season dashboard scene exists")
	_check(ResourceLoader.exists("res://ui/competition/season_dashboard_screen.gd"), "season dashboard script exists")
	var router := FileAccess.get_file_as_string("res://services/scene_router.gd")
	_check(router.contains("SEASON_DASHBOARD_PATH"), "router defines season path")
	_check(router.contains("func season_dashboard"), "router exposes season_dashboard()")
	var hub := FileAccess.get_file_as_string("res://ui/competition/competition_hub_screen.gd")
	_check(hub.contains("_season_summary_card"), "hub builds season summary card")
	_check(hub.contains("FEATURE_SEASONS"), "hub gates seasons feature")
	var ranked := FileAccess.get_file_as_string("res://ui/competition/ranked_dashboard_screen.gd")
	_check(ranked.contains("_season_strip"), "ranked dashboard shows season strip")
	var result := FileAccess.get_file_as_string("res://ui/competition/ranked_result_screen.gd")
	_check(result.contains("OS24_RP_SEASON_BOUND"), "ranked result shows season RP binding")

	var locale: String = TranslationServer.get_locale()
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		_check(tr("OS24_SEASONS_TITLE") != "OS24_SEASONS_TITLE", "%s translates seasons title" % language)
		_check(tr("OS24_SEASON_TITLE_01") != "OS24_SEASON_TITLE_01", "%s translates neon awakening" % language)
		_check(tr("OS24_REWARDS_TITLE") != "OS24_REWARDS_TITLE", "%s translates rewards" % language)
		_check(tr("OS24_REMAINING_DAYS") != "OS24_REMAINING_DAYS", "%s translates remaining" % language)
		_check(tr("OS24_COLLECT") != "OS24_COLLECT", "%s translates collect" % language)
	TranslationServer.set_locale(locale)

	print("OS-24 seasons: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: %s" % label)
	else:
		print("PASS: %s" % label)
