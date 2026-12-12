extends RefCounted

## OS-31/OS-32 Settings hub, Game Settings, Account & Security: real preferences, states, routing, layout.

const SETTINGS: String = "res://scenes/settings.tscn"
const PROGRESSION: String = "res://scenes/progression.tscn"
const FLAGS: Array[String] = ["FEATURE_ONLINE_AUTH", "FEATURE_USERNAME_AUTH", "FEATURE_ACCOUNT_RECOVERY",
	"FEATURE_CLOUD_SYNC", "FEATURE_GUEST_ACCOUNT_UPGRADE"]
const PLAYER: Dictionary = {"id": "test-player", "username": "reflex_ace", "displayName": "Reflex Ace",
	"has_password": true, "accountState": "linked"}
## Physical sizes from the spec; the canvas is 1080 wide, so height follows the aspect ratio.
const SIZES: Array[Vector2i] = [Vector2i(360, 640), Vector2i(360, 800), Vector2i(390, 844), Vector2i(393, 852),
	Vector2i(412, 915), Vector2i(430, 932), Vector2i(820, 1180)]

var _check: Callable
var _runner: Node
var _path: String
var _view: SubViewport


func run(runner: Node, check: Callable, directory: String) -> void:
	_runner = runner
	_check = check
	_path = directory.path_join("os31-profile.json")
	var saved_store: SaveStore = SaveService.store
	var saved_features: Dictionary = OnlineService.features.duplicate()
	var saved_player: Dictionary = OnlineService.player.duplicate()
	var saved_state: int = OnlineService.state
	var saved_locale: String = TranslationServer.get_locale()
	SaveService.store = SaveStore.new(_path)
	SaveService.store.onboarding_complete = true
	SaveService.persist()
	for flag: String in FLAGS:
		OnlineService.features[flag] = true
	_view = SubViewport.new()
	_view.size = Vector2i(1080, 2340)
	runner.add_child(_view)
	_assets()
	_localization()
	_rules()
	await _pages()
	await _toggles()
	await _pickers()
	await _language()
	await _accounts()
	await _restore_and_links()
	await _layout()
	await _cleanup()
	await _routing()
	_view.queue_free()
	OnlineService.features = saved_features
	OnlineService.player = saved_player
	OnlineService.state = saved_state
	OnlineService.sync_status = ""
	TranslationServer.set_locale(saved_locale)
	SaveService.store = saved_store
	SettingsService.changed.emit()


func _assets() -> void:
	var missing: Array[String] = []
	for id: String in ArenaPremiumTheme.SETTINGS_ASSETS:
		var art: Texture2D = ArenaPremiumTheme.texture(id)
		if art == null or art.get_width() < 32:
			missing.append(id)
	_check.call(missing.is_empty(), "every settings icon and illustration loads %s" % [missing])
	_check.call(ArenaPremiumTheme.texture("gear_hero").get_width() >= 256
		and ArenaPremiumTheme.texture("shield_hero").get_width() >= 256, "hero gear and shield are dedicated illustrations")
	_check.call(ArenaPremiumTheme.texture("season_trophy") != null, "OS-30 art still resolves after the settings set")


func _localization() -> void:
	var keys: Dictionary = {}
	var pattern := RegEx.new()
	pattern.compile("\"(OS3[12]_[A-Z0-9_]+|PROG_EDIT_PROFILE|OS10_CANCEL|OS10_CLOUD_SYNC|OS10_DELETE_ACCOUNT|ACTION_BACK)\"")
	for file: String in ["res://ui/settings/settings_screen.gd", "res://ui/settings/settings_row.gd",
			"res://ui/settings/secure_password_field.gd", "res://ui/progression/progression_screen.gd"]:
		for found: RegExMatch in pattern.search_all(FileAccess.get_file_as_string(file)):
			keys[found.get_string(1)] = true
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		var missing: Array[String] = []
		for key: String in keys:
			if TranslationServer.translate(key) == key:
				missing.append(key)
		_check.call(missing.is_empty() and keys.size() > 100, "%s translates all %d settings strings %s" % [language, keys.size(), missing])
	TranslationServer.set_locale("tr")
	_check.call(TranslationServer.translate("ACTION_SETTINGS") == "Ayarlar"
		and TranslationServer.translate("OS31_GAME_SETTINGS") == "Oyun Ayarları"
		and TranslationServer.translate("OS32_ACCOUNT_SECURITY") == "Hesap ve Güvenlik"
		and TranslationServer.translate("OS10_CLOUD_SYNC") == "Bulut Senkronizasyonu"
		and TranslationServer.translate("OS31_RESTORE_PURCHASES") == "Satın Alımları Geri Yükle"
		and TranslationServer.translate("OS32_SIGN_OUT_ALL") == "Tüm Cihazlardan Çıkış Yap", "Turkish copy matches the spec table")
	TranslationServer.set_locale("en")


func _rules() -> void:
	var state := OnlineService.State
	_check.call(SettingsScreen.sync_state(true, true, state.ONLINE, "", "completed") == &"synced"
		and SettingsScreen.sync_state(true, true, state.ONLINE, "", "pending") == &"syncing"
		and SettingsScreen.sync_state(true, true, state.ONLINE, "", "") == &"pending"
		and SettingsScreen.sync_state(true, true, state.ONLINE, "", "SYNC_REVISION_CONFLICT") == &"failed"
		and SettingsScreen.sync_state(true, true, state.DEGRADED, "NETWORK_ERROR", "completed") == &"offline"
		and SettingsScreen.sync_state(true, false, state.ONLINE, "", "completed") == &"sign_in"
		and SettingsScreen.sync_state(false, true, state.ONLINE, "", "completed") == &"unavailable",
		"cloud sync shows Synced only after a successful sync and covers every state")
	OnlineService.sync_status = "pending"
	OnlineService.run_cloud_sync()
	_check.call(OnlineService.sync_status == "pending", "a second sync request while syncing is ignored")
	OnlineService.sync_status = "completed"
	OnlineService.last_sync_unix = 1000.0
	OnlineService.clear_local_account_cache()
	_check.call(OnlineService.sync_status == "" and OnlineService.last_sync_unix == 0.0,
		"account switch clears the previous player's sync status and time")
	_check.call(SettingsScreen.display_name_error("Reflex Ace") == "" and SettingsScreen.display_name_error("Çağrı Öz") == ""
		and SettingsScreen.display_name_error("  ") == "OS32_DISPLAY_NAME_LENGTH"
		and SettingsScreen.display_name_error("x".repeat(25)) == "OS32_DISPLAY_NAME_LENGTH"
		and SettingsScreen.display_name_error("bad<name>") == "OS32_DISPLAY_NAME_INVALID",
		"display name validation mirrors the server rule, Turkish letters included")
	_check.call(SettingsScreen.password_error("abc", "abc") == "OS28_ERR_PASSWORD_SHORT"
		and SettingsScreen.password_error("secret1", "secret2") == "OS28_ERR_PASSWORD_MISMATCH"
		and SettingsScreen.password_error("secret1", "secret1") == "", "password validation follows the OS-28 rule")
	_check.call(RoundDuration.normalize(7000) in RoundDuration.VALUES, "round duration stays within the real 1–5 s options")


func _open(page: StringName) -> SettingsScreen:
	var screen := (load(SETTINGS) as PackedScene).instantiate() as SettingsScreen
	screen.page = page
	_view.add_child(screen)
	await _frames(3)
	return screen


func _pages() -> void:
	OnlineService.player = PLAYER.duplicate()
	OnlineService.state = OnlineService.State.ONLINE
	var failed: Array[String] = []
	for page: StringName in SettingsScreen.TITLES:
		var screen: SettingsScreen = await _open(page)
		var header := screen.find_child("PageHeader", true, false) as Control
		var scroll := screen.find_child("SettingsScroll", true, false) as ScrollContainer
		var title := header.find_child("Title", true, false) as Label if header != null else null
		if title == null or title.text != SettingsScreen.TITLES[page] or scroll == null or scroll.is_ancestor_of(header) \
				or screen.find_child("BottomNavigation", true, false) != null:
			failed.append(String(page))
		screen.free()
	_check.call(failed.is_empty(), "all %d settings pages load with a fixed header, one scroll and no bottom navigation %s"
		% [SettingsScreen.TITLES.size(), failed])
	var hub: SettingsScreen = await _open(&"hub")
	_check.call(hub.find_child("GameSettingsCard", true, false) != null and hub.find_child("AccountSecurityCard", true, false) != null
		and hub.find_child("Section_os32_preferences", true, false) != null and hub.find_child("Section_os31_support", true, false) != null,
		"hub links Game Settings and Account & Security and groups Preferences, Purchases and Support")
	_check.call(hub.find_child("Row_os31_sound_effects", true, false) == null, "game controls are not duplicated on the hub")
	(hub.find_child("GameSettingsCard", true, false) as GradientCard).pressed.emit()
	_check.call(hub.page == &"game" and hub.find_child("Section_os31_game", true, false) != null, "Game Settings card opens its own page")
	hub.handle_back()
	_check.call(hub.page == &"hub", "back from Game Settings returns to the hub")
	hub._open(&"change_password")
	hub.handle_back()
	_check.call(hub.page == &"account", "back from an account detail page returns to Account & Security")
	hub.free()


func _toggles() -> void:
	SaveService.store.reduced_motion = false
	SaveService.store.sound = false
	SaveService.store.music_enabled = true
	SaveService.store.haptics = true
	SaveService.persist()
	var screen: SettingsScreen = await _open(&"game")
	var sound := screen.find_child("Row_os31_sound_effects", true, false) as SettingsRow
	var music := screen.find_child("Row_os31_music", true, false) as SettingsRow
	var vibration := screen.find_child("Row_os31_vibration", true, false) as SettingsRow
	_check.call(sound != null and not sound.is_on() and music.is_on() and vibration.is_on(),
		"toggles start from the persisted values, not all on")
	_check.call(sound.toggle.mouse_filter == Control.MOUSE_FILTER_IGNORE and sound.mouse_filter == Control.MOUSE_FILTER_STOP,
		"the switch is decorative and the whole row is the single touch target")
	sound.pressed.emit()
	_check.call(SaveService.store.sound and sound.is_on(), "one tap turns sound effects on exactly once")
	_check.call(sound.toggle.is_animating(), "the switch animates its thumb")
	await _runner.get_tree().create_timer(0.3).timeout
	_check.call(is_equal_approx(sound.toggle.progress(), 1.0), "the thumb settles on the right within the 150 ms tween")
	music.pressed.emit()
	vibration.pressed.emit()
	var visual := screen.find_child("Row_os31_visual_effects", true, false) as SettingsRow
	var reopened := SaveStore.new(_path)
	_check.call(reopened.load_data() == OK and reopened.sound and not reopened.music_enabled and not reopened.haptics,
		"sound, music and vibration survive an application restart")
	_check.call(visual != null and visual.value_label.text == "EFFECT_STANDARD", "visual effects show the real intensity level")
	SettingsService.set_reduced_motion(true)
	music.pressed.emit()
	_check.call(not music.toggle.is_animating() and is_equal_approx(music.toggle.progress(), 1.0),
		"reduced motion switches instantly")
	SettingsService.set_reduced_motion(false)
	var accessibility := screen.find_child("Row_reduced_motion", true, false) as SettingsRow
	_check.call(accessibility != null and not accessibility.is_on(), "reduced motion and high contrast stay available")
	_check.call(screen.find_children("*", "HSlider", true, false).size() == 4, "all four volume controls are kept")
	_check.call(sound.accessibility_name.contains("On") or sound.accessibility_name.contains(TranslationServer.translate("OS31_ON")),
		"rows expose their state to assistive technology")
	screen.free()


func _pickers() -> void:
	var screen: SettingsScreen = await _open(&"game")
	(screen.find_child("Row_os31_visual_effects", true, false) as Button).pressed.emit()
	await _frames(1)
	var minimal := screen.find_child("Option_0", true, false) as Button
	_check.call(minimal != null, "visual effects open a premium picker")
	if minimal != null:
		minimal.pressed.emit()
	_check.call(SaveService.store.effect_intensity == SaveStore.EffectIntensity.MINIMAL, "picking Minimal persists the intensity")
	await _frames(2)
	(screen.find_child("Row_os31_round_duration", true, false) as Button).pressed.emit()
	await _frames(1)
	var dialog := screen.find_child("SettingsDialog", true, false)
	var third := screen.find_child("Option_3000", true, false) as Button
	var fifth := screen.find_child("Option_5000", true, false) as Button
	_check.call(dialog != null and third != null and fifth != null and third.get_global_rect().end.y <= fifth.get_global_rect().position.y,
		"round duration shows touch-friendly stacked choices")
	if third != null:
		third.pressed.emit()
	_check.call(SaveService.store.round_duration_ms == 3000, "selecting a duration persists it")
	var value_row := screen.find_child("Row_os31_round_duration", true, false) as SettingsRow
	_check.call(value_row.value_label.text == RoundDuration.label_key(3000), "the duration row updates without rebuilding the page")
	screen.handle_back()
	screen.free()
	SettingsService.set_effect_intensity(SaveStore.EffectIntensity.STANDARD)


func _language() -> void:
	SettingsService.set_language("en")
	await _frames(1)
	var screen: SettingsScreen = await _open(&"hub")
	(screen.find_child("Row_os31_language", true, false) as Button).pressed.emit()
	await _frames(1)
	var turkish := screen.find_child("Option_tr", true, false) as Button
	_check.call(turkish != null and screen.find_child("Option_en", true, false) != null, "language picker lists English and Türkçe")
	var sound_before: bool = SaveService.store.sound
	if turkish != null:
		turkish.pressed.emit()
	await _frames(3)
	_check.call(SaveService.store.language == "tr" and TranslationServer.get_locale().begins_with("tr")
		and SaveService.store.sound == sound_before, "language applies immediately and keeps other preferences")
	var row := screen.find_child("Row_os31_language", true, false) as SettingsRow
	_check.call(row != null and row.value_label.text == "LANGUAGE_TR", "the language row shows the current language")
	SettingsService.set_language("en")
	await _frames(2)
	screen.free()


func _accounts() -> void:
	OnlineService.player = {}
	OnlineService.state = OnlineService.State.OFFLINE
	var guest: SettingsScreen = await _open(&"account")
	_check.call(guest.find_child("GuestCard", true, false) != null and guest.find_child("CreateAccount", true, false) != null
		and guest.find_child("SignIn", true, false) != null, "signed-out players see the guest state with Create Account and Sign In")
	_check.call(guest.find_child("Row_os32_change_password", true, false) == null
		and guest.find_child("Row_os32_recovery_code", true, false) == null
		and guest.find_child("Row_os32_session_management", true, false) == null,
		"password, recovery and session actions are hidden from guests")
	_check.call(SettingsScreen.account_summary() == TranslationServer.translate("OS28_SIGNED_OUT"),
		"signed out is reported as Signed out, not Offline")
	guest.free()
	OnlineService.player = {"id": "anon", "accountState": "anonymous"}
	OnlineService.state = OnlineService.State.ONLINE
	var anonymous: SettingsScreen = await _open(&"account")
	_check.call(anonymous.find_child("GuestCard", true, false) != null, "anonymous guest sessions get the upgrade state")
	anonymous.free()
	OnlineService.player = PLAYER.duplicate()
	OnlineService.sync_status = "completed"
	OnlineService.last_sync_unix = Time.get_unix_time_from_system()
	var account: SettingsScreen = await _open(&"account")
	var username := account.find_child("Row_username", true, false) as SettingsRow
	_check.call(username != null and username.subtitle_label.text == "reflex_ace" and username.chevron == null
		and username.mouse_filter == Control.MOUSE_FILTER_IGNORE, "the username is shown read-only")
	var display := account.find_child("Row_display_name", true, false) as SettingsRow
	_check.call(display != null and display.subtitle_label.text == "Reflex Ace", "the public display name is separate from the username")
	_check.call(account.find_child("Row_email", true, false) == null, "no email row without a verified recovery email")
	var sync := account.find_child("Row_os10_cloud_sync", true, false) as SettingsRow
	_check.call(sync != null and (sync.status_pill.get_node("Text") as Label).text == "OS31_SYNCED"
		and sync.subtitle_label != null, "cloud sync shows the real status and last sync time")
	_check.call(account.find_child("SignOut", true, false) != null and account.find_child("Row_os10_delete_account", true, false) != null,
		"signed-in players get Sign Out and Delete Account")
	account._open(&"delete_account")
	var delete := account.find_child("DeleteAccount", true, false) as Button
	_check.call(delete != null and delete.disabled, "account deletion stays disabled until the player confirms")
	(account.find_child("Row_delete_understand", true, false) as Button).pressed.emit()
	_check.call(not delete.disabled, "explicit confirmation enables deletion")
	delete.pressed.emit()
	_check.call(account.find_child("SettingsDialog", true, false) != null, "deletion asks for a final confirmation dialog")
	account.handle_back()
	_check.call(account.find_child("SettingsDialog", true, false) == null or
		account.find_child("SettingsDialog", true, false).is_queued_for_deletion(), "back closes the dialog first")
	account._open(&"sessions")
	(account.find_child("SignOutAll", true, false) as Button).pressed.emit()
	var status := account.find_child("Status", true, false) as Label
	_check.call(status != null and status.text == "OS32_CURRENT_PASSWORD_REQUIRED" and not OnlineService.player.is_empty(),
		"signing out everywhere requires the current password first")
	account._pending_code = "RR-TEST-CODE"
	account._open(&"recovery_code")
	_check.call((account.find_child("RecoveryCode", true, false) as Label).text == "RR-TEST-CODE", "a new recovery code is shown")
	account._open(&"recovery_code")
	_check.call(account.find_child("RecoveryCode", true, false) == null, "the recovery code is shown only once")
	_check.call(account.find_child("Row_os52_recovery_email", true, false) == null, "recovery email is hidden while its feature is off")
	OnlineService.features["FEATURE_RECOVERY_EMAIL"] = true
	account._open(&"account")
	var email_row := account.find_child("Row_os52_recovery_email", true, false) as SettingsRow
	_check.call(email_row != null and email_row.subtitle_label.text == "OS52_EMAIL_NOT_SET", "the recovery email row says none is added")
	email_row.pressed.emit()
	(account.find_child("Primary_os52_send_link", true, false) as Button).pressed.emit()
	var email_error := (account.find_child("Status", true, false) as Label).text
	_check.call(email_error == "OS52_ERR_EMAIL" and account.find_child("Secondary_os52_remove_email", true, false) == null,
		"an empty address is refused and there is nothing to remove")
	OnlineService.player.merge({"recovery_email": "ace@example.test", "recovery_email_verified": false}, true)
	account._open(&"recovery_email")
	_check.call((account.find_child("PendingEmail", true, false) as Label).text.contains("ace@example.test")
		and account.find_child("Primary_os52_verified", true, false) != null, "an unverified address waits for its link")
	(account.find_child("Secondary_os52_change_email", true, false) as Button).pressed.emit()
	_check.call(account.find_child("Primary_os52_send_link", true, false) != null, "a waiting address can be changed or sent again")
	OnlineService.player.merge({"recovery_email": "ace@example.test", "recovery_email_verified": true}, true)
	account._open(&"recovery_email")
	_check.call((account.find_child("CurrentEmail", true, false) as Label).text == "ace@example.test"
		and account.find_child("Secondary_os52_remove_email", true, false) != null, "a verified address is shown and can be removed")
	OnlineService.features["FEATURE_RECOVERY_EMAIL"] = false
	account._open(&"change_password")
	var fields: Array[Node] = account.find_children("Password_*", "", true, false)
	_check.call(fields.size() == 3 and (fields[0] as SecurePasswordField).field.secret
		and (fields[0] as SecurePasswordField).field.virtual_keyboard_type == LineEdit.KEYBOARD_TYPE_PASSWORD,
		"change password has three masked fields with the password keyboard")
	(fields[0] as SecurePasswordField).reveal.pressed.emit()
	_check.call(not (fields[0] as SecurePasswordField).field.secret and (fields[1] as SecurePasswordField).field.secret,
		"each password field has its own visibility toggle")
	account.free()


func _restore_and_links() -> void:
	var original: PurchaseProvider = MonetizationService.purchase_provider
	var screen: SettingsScreen = await _open(&"hub")
	var restore := screen.find_child("Row_restore", true, false) as SettingsRow
	var available: bool = SettingsScreen.restore_available()
	_check.call(restore != null and restore.disabled != available, "restore purchases reflects store availability")
	screen.free()
	var mock := StoreMock.new()
	mock.initialize()
	MonetizationService.purchase_provider = mock
	screen = await _open(&"hub")
	restore = screen.find_child("Row_restore", true, false) as SettingsRow
	_check.call(restore != null and not restore.disabled, "restore is offered when the store is available")
	restore.pressed.emit()
	_check.call(screen._restore_state == &"running" and restore.disabled, "restore shows a loading state and blocks repeat taps")
	var none: Array[PurchaseTransaction] = []
	mock.restore_completed.emit(none)
	_check.call(screen._restore_state == &"done", "restore completes from the store's real callback")
	screen.free()
	MonetizationService.purchase_provider = original
	screen = await _open(&"hub")
	var contact := screen.find_child("Row_os31_contact_us", true, false) as SettingsRow
	_check.call(contact != null and not contact.disabled, "Contact Us opens the in-app Support Center")
	contact.pressed.emit()
	_check.call(screen.page == &"contact", "Contact Us routes to the request form")
	var choices := screen.find_child("Row_privacy_choices", true, false) as SettingsRow
	screen._open(&"hub")
	choices = screen.find_child("Row_privacy_choices", true, false) as SettingsRow
	_check.call((choices != null) == MonetizationService.privacy_options_available(),
		"privacy choices appear only when the consent provider requires them")
	screen.free()
	screen = await _open(&"about")
	var app := screen.find_child("Row_app", true, false) as SettingsRow
	_check.call(app != null and app.subtitle_label.text.contains(str(ProjectSettings.get_setting("application/config/version"))),
		"About reads the version from project settings")
	screen.free()


func _layout() -> void:
	OnlineService.player = PLAYER.duplicate()
	var problems: Array[String] = []
	for physical: Vector2i in SIZES:
		_view.size = Vector2i(1080, roundi(1080.0 * physical.y / physical.x))
		for language: String in ["en", "tr"]:
			TranslationServer.set_locale(language)
			for page: StringName in [&"hub", &"game", &"account"]:
				var screen: SettingsScreen = await _open(page)
				screen._apply_safe_rect(Rect2(12.0, 54.0, _view.size.x - 24.0, _view.size.y - 98.0), Rect2(Vector2.ZERO, Vector2(_view.size)))
				await _frames(2)
				var tag: String = "%s %dx%d %s" % [language, physical.x, physical.y, page]
				var back := screen.find_child("Back", true, false) as Control
				if back == null or back.size.x < ArenaPremiumTheme.px(43.5) or back.get_global_rect().position.y < 54.0:
					problems.append(tag + " back")
				for row: Node in screen.find_children("Row_*", "SettingsRow", true, false):
					var item := row as SettingsRow
					var rect: Rect2 = item.get_global_rect()
					if rect.end.x > _view.size.x + 1.0 or item.size.y < ArenaPremiumTheme.px(43.5) \
							or item.title_label.get_combined_minimum_size().y > item.size.y:
						problems.append("%s %s" % [tag, item.name])
				screen.free()
	_check.call(problems.is_empty(), "rows fit, keep 44 pt touch targets and never clip EN/TR text on every size %s" % [problems.slice(0, 6)])
	_view.size = Vector2i(2048, 1536)
	var tablet: SettingsScreen = await _open(&"game")
	await _frames(2)
	var section := tablet.find_child("Section_os31_game", true, false) as Control
	_check.call(section != null and section.size.x <= SettingsScreen.MAX_CONTENT_WIDTH + 1.0, "tablets center a phone-width column")
	tablet.free()
	_view.size = Vector2i(1080, 1920)
	var small: SettingsScreen = await _open(&"game")
	await _frames(2)
	var scroll := small.find_child("SettingsScroll", true, false) as ScrollContainer
	scroll.scroll_vertical = 100000
	await _frames(2)
	_check.call(scroll.scroll_vertical > 0, "long pages scroll on small screens")
	TranslationServer.set_locale("tr")
	(small.find_child("Row_os31_round_duration", true, false) as Button).pressed.emit()
	await _frames(3)
	var picker := small.find_child("SettingsDialog", true, false) as SettingsDialog
	var bounds := Rect2(Vector2.ZERO, Vector2(_view.size))
	var options_fit: bool = picker != null and bounds.encloses(picker.card.get_global_rect())
	for duration_ms: int in RoundDuration.VALUES:
		var option := small.find_child("Option_%d" % duration_ms, true, false) as Button
		options_fit = options_fit and option != null and option.size.y >= ArenaPremiumTheme.px(44)
	_check.call(options_fit, "Turkish duration choices fit the short phone with 44 pt touch targets")
	small.free()
	TranslationServer.set_locale("en")


func _cleanup() -> void:
	_view.size = Vector2i(1080, 2340)
	await _frames(2)
	var before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	for page: StringName in [&"hub", &"game", &"account", &"cloud_sync"]:
		var screen: SettingsScreen = await _open(page)
		screen._open(&"hub")
		screen.free()
	await _frames(3)
	var after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_check.call(after <= before, "settings pages free every node they create (%d -> %d orphans)" % [before, after])


func _routing() -> void:
	var tree: SceneTree = _runner.get_tree()
	SceneRouter.progression(&"profile")
	if not await _wait(tree, PROGRESSION):
		_check.call(false, "profile opens")
		return
	var actions := tree.current_scene.find_child("QuickActions", true, false)
	_check.call(actions != null and tree.current_scene.find_child("EditProfile", true, false) != null
		and _first(tree.current_scene, LineEdit) == null, "profile shows quick actions; name editing moved to Edit Profile")
	# OS-33: the Settings entry is a quick-action card beside Statistics and Customize.
	var settings_card := actions.find_child("Settings", false, false) as GradientCard if actions != null else null
	if settings_card != null:
		settings_card.pressed.emit()
	_check.call(await _wait(tree, SETTINGS), "profile opens Settings")
	(tree.current_scene as SettingsScreen)._open(&"game")
	# Android sends one Back press as two GO_BACK requests a frame apart (seen on Galaxy A53).
	AppState.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await tree.process_frame
	AppState.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(3)
	_check.call(tree.current_scene is SettingsScreen and tree.current_scene.get("page") == &"hub",
		"one Android Back press goes Game Settings -> hub, not two levels")
	(tree.current_scene as SettingsScreen).handle_back()
	_check.call(await _wait(tree, PROGRESSION) and tree.current_scene.get("page") == &"profile", "Settings returns to the profile")
	SceneRouter.settings(&"account")
	OnlineService.player = {}
	if await _wait(tree, SETTINGS):
		(tree.current_scene.find_child("SignIn", true, false) as Button).pressed.emit()
		_check.call(await _wait(tree, SceneRouter.AUTH_PATH) and tree.current_scene.get("page") == &"sign_in",
			"guest Sign In routes to the existing OS-28 sign-in screen")
	SceneRouter.menu()
	await _wait(tree, "res://scenes/main_menu.tscn")


func _wait(tree: SceneTree, path: String) -> bool:
	for attempt: int in range(30):
		if tree.current_scene != null and tree.current_scene.scene_file_path == path:
			await tree.process_frame
			return true
		await tree.process_frame
	return false


func _first(node: Node, type: Variant) -> Node:
	if is_instance_of(node, type):
		return node
	for child: Node in node.get_children():
		var found: Node = _first(child, type)
		if found != null:
			return found
	return null


func _frames(count: int) -> void:
	for frame: int in count:
		await _runner.get_tree().process_frame


## Mock store that reports a native store bridge, so Restore is offered like on a phone.
class StoreMock extends MockPurchaseProvider:
	func supports_store() -> bool:
		return true

	func restore_purchases() -> void:
		pass # The test drives restore_completed itself to observe the loading state first.
