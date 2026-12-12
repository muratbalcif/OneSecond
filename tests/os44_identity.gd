extends SceneTree
## OS-44: opponent/friend names are never null, "<null>" or empty; friends UI uses canonical ids.

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var identity: GDScript = load("res://core/online/player_identity.gd")
	TranslationServer.set_locale("en")
	_check(identity.display_name({"display_name": "Mu", "username": "murat"}) == "murat", "username wins over an old nickname")
	_check(identity.display_name({"display_name": "Mu", "username": null}) == "Mu", "guest nickname is used without a username")
	_check(identity.display_name({"display_name": null, "username": "murat_42"}) == "murat_42", "null name falls back to username")
	_check(identity.display_name({"display_name": "<null>", "public_code": "OS-ABC234"}) == "OS-ABC234", "placeholder falls back to code")
	_check(identity.display_name({"display_name": "  "}) == tr("OS10_ANONYMOUS"), "blank uses localized fallback")
	_check(identity.display_name(null, "OS37_OPPONENT") == tr("OS37_OPPONENT"), "missing opponent uses given fallback")
	_check(identity.display_name({}) != "", "never empty")
	_check(identity.handle({"username": "murat_42"}) == "@murat_42", "handle")
	_check(identity.handle({"username": null}) == "", "no handle for null username")
	_check(identity.is_bot({"kind": "BOT"}) and not identity.is_bot({"kind": "PLAYER"}), "bot detection")

	for path: String in ["res://ui/competition/friends_dashboard_screen.gd", "res://ui/competition/duels_dashboard_screen.gd",
			"res://ui/competition/duel_result_screen.gd", "res://ui/competition/matchmaking_screen.gd"]:
		var source := FileAccess.get_file_as_string(path)
		_check(load(path) != null, "%s compiles" % path.get_file())
		_check(source.contains("PlayerIdentity.display_name"), "%s uses the shared formatter" % path.get_file())
	var friends := FileAccess.get_file_as_string("res://ui/competition/friends_dashboard_screen.gd")
	_check(not friends.contains("{\"publicCode\": code}"), "friend mutations no longer send raw codes")
	_check(friends.contains("ShareService.share_username"), "share uses native share sheet")
	_check(friends.contains("\"player_id\": player_id"), "challenge uses canonical player id")

	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		for key: String in ["OS44_YOUR_USERNAME", "OS44_SEARCH_HINT", "OS44_SEARCH_SELF", "OS44_ALREADY_FRIENDS",
				"OS44_DUEL_ALREADY_ACTIVE", "OS22_SEARCH_PLACEHOLDER"]:
			_check(tr(key) != key, "%s translates %s" % [language, key])
	TranslationServer.set_locale("en")
	print("OS-44 identity: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: %s" % label)
	else:
		print("PASS: %s" % label)
