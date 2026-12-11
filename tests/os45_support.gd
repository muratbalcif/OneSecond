extends RefCounted

## OS-45 Support Center: bundled FAQ, ticket rules, privacy/about links, localization, deep link.

const SETTINGS: String = "res://scenes/settings.tscn"
const FILES: Array[String] = ["res://ui/settings/support_pages.gd", "res://ui/settings/settings_screen.gd",
	"res://services/support/support_client.gd"]

var _check: Callable
var _runner: Node
var _view: SubViewport


func run(runner: Node, check: Callable, _directory: String) -> void:
	_runner = runner
	_check = check
	var saved_features: Dictionary = OnlineService.features.duplicate()
	var saved_player: Dictionary = OnlineService.player.duplicate()
	var saved_locale: String = TranslationServer.get_locale()
	_view = SubViewport.new()
	_view.size = Vector2i(1080, 2340)
	runner.add_child(_view)
	_localization()
	_faq()
	_rules()
	_guest_name()
	_deep_link()
	await _pages()
	_view.queue_free()
	OnlineService.features = saved_features
	OnlineService.player = saved_player
	TranslationServer.set_locale(saved_locale)


func _keys() -> Dictionary:
	var keys: Dictionary = {}
	var pattern := RegEx.create_from_string("\"(OS45_[A-Z0-9_]+[A-Z0-9])\"")
	for file: String in FILES:
		for found: RegExMatch in pattern.search_all(FileAccess.get_file_as_string(file)):
			keys[found.get_string(1)] = true
	for category: String in SupportClient.CATEGORIES:
		keys[SupportClient.category_key(category)] = true
	for status: String in SupportClient.STATUSES:
		keys[SupportClient.status_key(status)] = true
	for state: String in ["NOT_APPLICABLE", "NOT_DETERMINED", "RESTRICTED", "DENIED", "AUTHORIZED"]:
		keys["OS45_ATT_" + state] = true
	for index: int in range(1, 6):
		keys["OS45_DATA_%d_TITLE" % index] = true
		keys["OS45_DATA_%d_BODY" % index] = true
	for category: String in SupportFaq.CATEGORIES:
		keys[SupportFaq.category_key(category)] = true
		for entry: Dictionary in SupportFaq.entries(category):
			keys[entry["q"]] = true
			keys[entry["a"]] = true
	return keys


func _localization() -> void:
	var keys: Dictionary = _keys()
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		var missing: Array[String] = []
		for key: String in keys:
			if TranslationServer.translate(key) == key:
				missing.append(key)
		_check.call(missing.is_empty(), "every Support Center key has %s text (%d keys) %s" % [language, keys.size(), missing])
	TranslationServer.set_locale("en")


func _faq() -> void:
	TranslationServer.set_locale("en")
	_check.call(SupportFaq.CATEGORIES.size() == 7 and SupportFaq.search("").size() == 7,
		"FAQ has the seven required categories, all shown without a query")
	_check.call(SupportFaq.search("refund").has("PURCHASES"), "English search finds the refund answer")
	_check.call(SupportFaq.search("zzqqxx").is_empty(), "a search without matches returns nothing")
	TranslationServer.set_locale("tr")
	_check.call(SupportFaq.search("iade").has("PURCHASES"), "Turkish search matches Turkish content")
	TranslationServer.set_locale("en")


func _rules() -> void:
	_check.call(SupportClient.validate("NOPE", "Subject", "Long enough text") == "OS45_ERR_CATEGORY"
		and SupportClient.validate("TECHNICAL", "Hi", "Long enough text") == "OS45_ERR_SUBJECT"
		and SupportClient.validate("TECHNICAL", "Crash", "short") == "OS45_ERR_DESCRIPTION"
		and SupportClient.validate("TECHNICAL", "Crash", "The game closes on start") == "", "form validation")
	var plain: Dictionary = SupportClient.ticket_payload("TECHNICAL", " Crash ", "The game closes on start", PackedByteArray(), false)
	_check.call(not plain.has("diagnostics") and plain["subject"] == "Crash" and not plain.has("screenshot"),
		"no diagnostics or screenshot unless the player adds them")
	var shared: Dictionary = SupportClient.ticket_payload("TECHNICAL", "Crash", "The game closes on start", PackedByteArray([1]), true)
	var allowed: Array = ["app_version", "build", "platform", "os_version", "device_model", "locale"]
	var extra: Array = (shared["diagnostics"] as Dictionary).keys().filter(func(key: String) -> bool: return not key in allowed)
	_check.call(extra.is_empty() and shared.has("screenshot"), "consented diagnostics carry only app/device fields")
	_check.call(not JSON.stringify(shared).to_lower().contains("token") and not JSON.stringify(shared).to_lower().contains("password"),
		"ticket payload never carries tokens or passwords")
	var image := Image.create(2400, 1800, false, Image.FORMAT_RGB8)
	image.fill(Color(0.2, 0.4, 0.6))
	var prepared: PackedByteArray = SupportClient.prepare_screenshot(image.save_png_to_buffer())
	_check.call(prepared.size() > 3 and prepared.size() <= SupportClient.MAX_ATTACHMENT_BYTES and prepared[0] == 0xFF and prepared[1] == 0xD8,
		"screenshots are re-encoded as JPEG under the upload limit")
	_check.call(SupportClient.prepare_screenshot("GIF89a not an image".to_utf8_buffer()).is_empty(), "non-images are rejected")


func _guest_name() -> void:
	var saved: Dictionary = OnlineService.player
	OnlineService.player = {"id": "guest", "username": null, "accountState": "anonymous"}
	_check.call(OnlineService.account_name() == "" and OnlineService.is_guest_session()
		and not SettingsScreen.account_summary().contains("null"), "a guest with username null is a guest, never '<null>'")
	OnlineService.player = saved


func _deep_link() -> void:
	var link: Dictionary = DeepLinkRouter.parse({"version": "1", "destination": "SUPPORT_TICKET",
		"entity_id": "11111111-1111-4111-8111-111111111111"})
	_check.call(link["destination"] == "SUPPORT_TICKET" and link["entity_id"] == "11111111-1111-4111-8111-111111111111",
		"support reply notifications deep link to the ticket")


func _pages() -> void:
	var help: SettingsScreen = await _open(&"help")
	var results := help.find_child("FaqResults", true, false) as VBoxContainer
	_check.call(help.find_child("FaqSearch", true, false) != null and results != null and results.get_child_count() == 7,
		"Help & FAQ shows a search field and all categories offline")
	(help.find_child("FaqSearch", true, false) as LineEdit).text_changed.emit("zzqqxx")
	_check.call(help.find_child("FaqEmpty", true, false) != null, "an empty search explains itself")
	help.free()

	OnlineService.features["FEATURE_ONLINE_AUTH"] = false
	var off: SettingsScreen = await _open(&"contact")
	_check.call(off.find_child("SupportUnavailable", true, false) != null or not OnlineService.configured(),
		"Contact Us explains when online services are unavailable")
	off.free()
	if OnlineService.configured():
		OnlineService.features["FEATURE_ONLINE_AUTH"] = true
		OnlineService.player = {}
		var guest: SettingsScreen = await _open(&"contact")
		_check.call(guest.find_child("SupportGuestNote", true, false) != null and guest.find_child("SubjectField", true, false) != null,
			"signed-out players can open a request too (guest session), with a note")
		guest.free()
		OnlineService.player = {"id": "test-player", "username": "reflex_ace"}
		var form: SettingsScreen = await _open(&"contact")
		var consent := form.find_child("Row_diagnostics", true, false) as SettingsRow
		_check.call(form.find_child("SubjectField", true, false) != null and form.find_child("DescriptionField", true, false) != null
			and consent != null and not consent.is_on(), "the request form has subject, description and diagnostics off by default")
		(form.find_child("Primary_os45_send", true, false) as NeonButton).pressed.emit()
		var status := form._body.get_node_or_null("Status") as Label
		_check.call(status != null and status.text == "OS45_ERR_CATEGORY", "an incomplete request is caught before any network call")
		form.free()

	var privacy: SettingsScreen = await _open(&"privacy")
	var policy := privacy.find_child("Row_os31_privacy_policy", true, false) as SettingsRow
	_check.call(policy != null and not policy.disabled, "the privacy policy links to the published MZG Studio page")
	_check.call(SettingsScreen.setting_url(SettingsScreen.PRIVACY_URL) == "https://mzgstudio.com/en/legal/reflex-rush/privacy",
		"the policy URL follows the app language")
	_check.call(privacy.find_child("Row_os32_terms", true, false) == null, "unpublished documents are not linked")
	privacy.free()

	var about: SettingsScreen = await _open(&"about")
	var app := about.find_child("Row_app", true, false) as SettingsRow
	_check.call(about.find_child("Logo", true, false) != null and app != null
		and app.subtitle_label.text.contains(str(ProjectSettings.get_setting("application/config/build"))),
		"About shows the logo, version and build number")
	var rate := about.find_child("Row_rate", true, false) as SettingsRow
	_check.call(rate != null and not rate.disabled, "Rate opens the configured store page")
	about.free()


func _open(page: StringName) -> SettingsScreen:
	var screen := (load(SETTINGS) as PackedScene).instantiate() as SettingsScreen
	screen.page = page
	_view.add_child(screen)
	for frame: int in 3:
		await _runner.get_tree().process_frame
	return screen
