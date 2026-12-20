extends RefCounted
## OS-51 invite a friend: referrer parsing, link format, error mapping and EN/TR text.

var _check: Callable


func run(_runner: Node, check: Callable, _directory: String) -> void:
	_check = check
	var service: Script = load("res://services/invites/invite_service.gd")
	var saved_locale: String = TranslationServer.get_locale()
	_check.call(service.code_from_referrer("utm_source=x&invite=os-k7m2qx") == "OS-K7M2QX", "install referrer yields the invite code")
	_check.call(service.code_from_referrer("utm_source=google-play&utm_medium=organic") == "", "organic installs carry no code")
	_check.call(service.code_from_referrer("invite=%3Cscript%3E") == "", "malformed codes are rejected")
	var link: String = service.invite_link("OS-K7M2QX")
	_check.call(link.begins_with("https://play.google.com/store/apps/details?id=com.mzglabs.reflexrush&referrer=")
		and service.code_from_referrer(link.split("referrer=")[1].uri_decode()) == "OS-K7M2QX", "share link round-trips the code")
	for typed: String in ["k7m2qx", " OS-K7M2QX ", "os k7m2qx", "OSK7M2QX"]:
		_check.call(service.normalize(typed) == "OS-K7M2QX", "typed code '%s' becomes the stored code" % typed)
	for typed: String in ["", "K7M2Q", "K7M2QX9", "K7M2Q0", "K7M2QI"]:
		_check.call(service.normalize(typed) == "", "'%s' is not a 6-character code" % typed)
	_check.call(InvitePage.error_key("OWN_CODE") == "OS51_ERR_OWN_CODE" and InvitePage.error_key("BOOM") == "OS10_REQUEST_FAILED",
		"server errors map to localized messages")
	for key: String in ["OS51_INVITE_FRIEND", "OS51_SHARE_TEXT", "OS51_ERR_MUTUAL_INVITE"]:
		TranslationServer.set_locale("tr")
		var tr_text: String = TranslationServer.translate(key)
		TranslationServer.set_locale("en")
		_check.call(tr_text != key and TranslationServer.translate(key) != key and tr_text != TranslationServer.translate(key),
			"%s has EN and TR text" % key)
	for locale: String in ["tr", "en"]:
		TranslationServer.set_locale(locale)
		var message: String = (_runner.get_node("/root/InviteService") as Node).call("share_message", "OS-K7M2QX")
		_check.call(" K7M2QX " in message and "https://apps.apple.com/app/id" in message and "play.google.com" in message,
			"invite text carries the code and both store links (%s)" % locale)
		var plain: String = (_runner.get_node("/root/InviteService") as Node).call("share_message", "")
		_check.call("https://apps.apple.com/app/id" in plain and "play.google.com" in plain and not "referrer" in plain
			and not "OS51" in plain, "without a session the invite still carries both store links (%s)" % locale)
	var page := (load("res://scenes/settings.tscn") as PackedScene).instantiate() as SettingsScreen
	_runner.add_child(page)
	await _runner.get_tree().process_frame
	page._open(&"invite")
	_check.call(page.find_child("InviteNoCode", true, false) != null and page.find_child("Primary_os51_share", true, false) is Button,
		"without an online session the invite page still offers Share")
	page.free()
	TranslationServer.set_locale(saved_locale)
