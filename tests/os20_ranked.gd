extends SceneTree

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var router: Script = root.get_node("SceneRouter").get_script()
	var routes: Dictionary = router.get_script_constant_map()
	_check(ResourceLoader.exists("res://scenes/ranked_dashboard.tscn"), "ranked dashboard scene exists")
	_check(ResourceLoader.exists("res://scenes/ranked_result.tscn"), "ranked result scene exists")
	_check(ResourceLoader.exists("res://ui/competition/ranked_league_badge.gd"), "league badge script exists")
	_check(String(routes.get("RANKED_DASHBOARD_PATH", "")).ends_with("ranked_dashboard.tscn"), "router ranked dashboard path")
	_check(String(routes.get("RANKED_RESULT_PATH", "")).ends_with("ranked_result.tscn"), "router ranked result path")
	_check(RankedTicket.SUPPORTED_MODES.has("ranked"), "ranked ticket mode supported")
	var ticket := RankedTicket.new()
	ticket.mode = "ranked"
	_check(ticket.uses_fixed_round_count(), "ranked uses fixed ten rounds")
	_check(AdPlacementPolicy.new().allows_interstitial_mode("ranked") == false, "ranked blocks interstitials")
	_check(not AdPlacementPolicy.new().allows_banner("res://scenes/ranked.tscn"), "ranked gameplay hides banners")
	_check(not AdPlacementPolicy.new().allows_banner("res://scenes/ranked_result.tscn"), "ranked result hides banners")

	var locale: String = TranslationServer.get_locale()
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		_check(tr("OS20_RANKED_TITLE") != "OS20_RANKED_TITLE", "%s translates ranked title" % language)
		_check(tr("OS20_LEAGUE_BRONZE") != "OS20_LEAGUE_BRONZE", "%s translates bronze league" % language)
		_check(tr("OS20_PLAY_RANKED") != "OS20_PLAY_RANKED", "%s translates play ranked" % language)
		_check(tr("OS20_PROMOTED") != "OS20_PROMOTED", "%s translates promotion" % language)
	TranslationServer.set_locale(locale)

	print("OS-20 ranked: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: %s" % label)
	else:
		print("PASS: %s" % label)
