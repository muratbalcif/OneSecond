extends RefCounted
## OS-51 invite a friend: referrer parsing, link format, error mapping and EN/TR text.

var _check: Callable


func run(_runner: Node, check: Callable, _directory: String) -> void:
	_check = check
	var service: Script = load("res://services/invites/invite_service.gd")
	var saved_locale: String = TranslationServer.get_locale()
	_check.call(service.code_from_referrer("utm_source=x&invite=os-ab12c") == "OS-AB12C", "install referrer yields the invite code")
	_check.call(service.code_from_referrer("utm_source=google-play&utm_medium=organic") == "", "organic installs carry no code")
	_check.call(service.code_from_referrer("invite=%3Cscript%3E") == "", "malformed codes are rejected")
	var link: String = service.invite_link("OS-AB12C")
	_check.call(link.begins_with("https://play.google.com/store/apps/details?id=com.mzglabs.reflexrush&referrer=")
		and service.code_from_referrer(link.split("referrer=")[1].uri_decode()) == "OS-AB12C", "share link round-trips the code")
	_check.call(InvitePage.error_key("OWN_CODE") == "OS51_ERR_OWN_CODE" and InvitePage.error_key("BOOM") == "OS45_ERR_UNAVAILABLE",
		"server errors map to localized messages")
	for key: String in ["OS51_INVITE_FRIEND", "OS51_SHARE_TEXT", "OS51_ERR_MUTUAL_INVITE"]:
		TranslationServer.set_locale("tr")
		var tr_text: String = TranslationServer.translate(key)
		TranslationServer.set_locale("en")
		_check.call(tr_text != key and TranslationServer.translate(key) != key and tr_text != TranslationServer.translate(key),
			"%s has EN and TR text" % key)
	for locale: String in ["tr", "en"]:
		TranslationServer.set_locale(locale)
		var message: String = (_runner.get_node("/root/InviteService") as Node).call("share_message", "OS-AB12C")
		_check.call("OS-AB12C" in message and "https://apps.apple.com/app/id" in message and "play.google.com" in message,
			"invite text carries the code and both store links (%s)" % locale)
	TranslationServer.set_locale(saved_locale)
