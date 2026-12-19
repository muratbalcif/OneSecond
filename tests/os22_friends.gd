extends SceneTree

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check(ResourceLoader.exists("res://scenes/friends_dashboard.tscn"), "friends dashboard scene exists")
	_check(ResourceLoader.exists("res://ui/competition/friends_dashboard_screen.gd"), "friends dashboard script exists")
	_check(ResourceLoader.exists("res://services/online/online_service.gd"), "online service exists")
	var router_source := FileAccess.get_file_as_string("res://services/scene_router.gd")
	_check(router_source.contains("FRIENDS_DASHBOARD_PATH"), "router defines friends dashboard path")
	_check(router_source.contains("func friends_dashboard"), "router exposes friends_dashboard()")

	var locale: String = TranslationServer.get_locale()
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		_check(tr("OS22_FRIENDS_TITLE") != "OS22_FRIENDS_TITLE", "%s translates friends title" % language)
		_check(tr("OS53_NEED_USERNAME") != "OS53_NEED_USERNAME", "%s translates the username hint" % language)
		_check(tr("OS22_TAB_REQUESTS") != "OS22_TAB_REQUESTS", "%s translates requests tab" % language)
		_check(tr("OS22_ADD_FRIEND") != "OS22_ADD_FRIEND", "%s translates add friend" % language)
		_check(tr("OS19_SCOPE_FRIENDS") != "OS19_SCOPE_FRIENDS", "%s translates friends scope" % language)
		_check(tr("OS22_PRESENCE_ONLINE") != "OS22_PRESENCE_ONLINE", "%s translates online presence" % language)
		_check(tr("OS22_HUB_FRIENDS") != "OS22_HUB_FRIENDS", "%s translates hub friends badge" % language)
	TranslationServer.set_locale(locale)

	print("OS-22 friends: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: %s" % label)
	else:
		print("PASS: %s" % label)
