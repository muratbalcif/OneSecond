extends SceneTree

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check(ResourceLoader.exists("res://scenes/duels_dashboard.tscn"), "duels dashboard scene exists")
	_check(ResourceLoader.exists("res://scenes/duel_result.tscn"), "duel result scene exists")
	_check(ResourceLoader.exists("res://ui/competition/duels_dashboard_screen.gd"), "duels dashboard script exists")
	_check(RankedTicket.SUPPORTED_MODES.has("duel"), "duel ticket mode supported")
	var ticket := RankedTicket.new()
	ticket.mode = "duel"
	ticket.ruleset_version = RankedCatalog.VERSION
	_check(ticket.uses_catalog(), "duel uses catalog v2")
	_check(ticket.uses_fixed_round_count(), "duel uses fixed ten rounds")
	var router := FileAccess.get_file_as_string("res://services/scene_router.gd")
	_check(router.contains("DUELS_DASHBOARD_PATH"), "router defines duels path")
	_check(router.contains("func duels_dashboard"), "router exposes duels_dashboard()")
	_check(router.contains("func duel_result"), "router exposes duel_result()")

	var locale: String = TranslationServer.get_locale()
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		_check(tr("OS23_DUELS_TITLE") != "OS23_DUELS_TITLE", "%s translates duels title" % language)
		_check(tr("OS23_NEW_DUEL") != "OS23_NEW_DUEL", "%s translates new duel" % language)
		_check(tr("OS23_WAITING_OPPONENT") != "OS23_WAITING_OPPONENT", "%s translates waiting" % language)
		_check(tr("OS23_VICTORY") != "OS23_VICTORY", "%s translates victory" % language)
		_check(tr("OS23_HUB_BADGE") != "OS23_HUB_BADGE", "%s translates hub badge" % language)
	TranslationServer.set_locale(locale)

	print("OS-23 duels: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: %s" % label)
	else:
		print("PASS: %s" % label)
