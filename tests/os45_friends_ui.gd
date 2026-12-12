extends SceneTree
## OS-45 Friends redesign: structure, overflow actions, privacy-safe presence and EN/TR coverage.

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var online: Node = root.get_node("OnlineService")
	online.set("_base", "http://127.0.0.1:9")
	online.features = {"FEATURE_FRIENDS": true, "FEATURE_DUELS": true}
	online.player = {"id": "me", "username": "tester_01", "publicCode": "OS-ABC234"}
	TranslationServer.set_locale("en")
	var screen: Control = (load("res://scenes/friends_dashboard.tscn") as PackedScene).instantiate()
	root.add_child(screen)
	await process_frame
	for node_name: String in ["ProfileCard", "SearchBar", "SearchField", "CopyUsername", "ShareUsername", "Tabs"]:
		_check(screen.find_child(node_name, true, false) != null, "has %s" % node_name)
	var tabs: Node = screen.find_child("Tabs", true, false)
	_check(tabs != null and tabs.get_child_count() == 4, "four icon tabs")
	_check(screen.find_child("CodeBox", true, false) == null, "no friend code")
	_check(screen.find_child("OwnName", true, false).text == "@tester_01", "shows own username")
	_check(screen.find_child("Action_OS22_ADD_FRIEND", true, false) == null, "no separate add-friend button")
	screen._generation += 1
	var card: Control = screen._player_card(screen._state, {"id": "p1", "username": "Mehmet", "display_name": null,
		"level": 1, "league": "bronze", "rating_points": 0, "friendship_status": "NONE"}, "search")
	_check(card.find_child("PlayerName", true, false).text == "Mehmet", "null display name falls back to username")
	_check(card.find_child("Action_OS10_ADD_FRIEND", true, false) != null, "add friend action")
	_check(card.find_child("More", true, false) != null, "overflow button")
	var hidden: Control = screen._player_card(screen._state, {"id": "p2", "username": "x_y", "presence": "UNKNOWN",
		"league": null}, "friend")
	_check(hidden.find_child("Presence", true, false) == null, "hidden presence is not shown")
	_check(hidden.find_child("League", true, false) == null, "hidden stats show no league")
	_check(hidden.find_child("Action_OS23_CHALLENGE", true, false) != null, "friends get a challenge action")
	var pending: Control = screen._player_card(screen._state, {"id": "p3", "username": "abc", "friendship_status": "PENDING_INCOMING",
		"request_id": "r1"}, "search")
	_check(pending.find_child("Action_OS10_ACCEPT", true, false) != null, "incoming request can be accepted")
	screen._overflow({"id": "p2", "username": "x_y"}, "FRIENDS")
	await process_frame
	var menu: Node = screen.find_child("PlayerMenu", true, false)
	_check(menu != null, "overflow sheet opens")
	if menu != null:
		for key: String in ["OS10_PUBLIC_PROFILE", "OS10_REMOVE_FRIEND", "OS10_BLOCK", "OS10_REPORT"]:
			_check(menu.find_child("Button_" + key.to_lower(), true, false) != null, "overflow has %s" % key)
	var source := FileAccess.get_file_as_string("res://ui/competition/friends_dashboard_screen.gd")
	var keys: Array[String] = []
	var regex := RegEx.create_from_string("\"(OS[0-9]+_[A-Z0-9_]+)\"")
	for found: RegExMatch in regex.search_all(source):
		if not found.get_string(1) in keys:
			keys.append(found.get_string(1))
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		for key: String in keys:
			_check(tr(key) != key, "%s translates %s" % [language, key])
	TranslationServer.set_locale("en")
	screen.queue_free()
	online.player = {"id": "guest", "accountState": "anonymous", "publicCode": "OS-ABC234"}
	var guest: Control = (load("res://scenes/friends_dashboard.tscn") as PackedScene).instantiate()
	root.add_child(guest)
	await process_frame
	_check(guest.find_child("Action_OS28_UPGRADE", true, false) != null and guest.find_child("ShareUsername", true, false) == null,
		"guests are asked to create an account instead of sharing a name")
	guest.queue_free()
	print("OS-45 friends UI: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("FAIL: %s" % label)
	else:
		print("PASS: %s" % label)
