extends Node

## Manual capture for the OS-31/OS-32 reports (needs a window, not headless):
## godot --path . res://tests/os31_capture.tscn -- /absolute/output/folder prefix [WxH] [name ...]
## Account data below is a capture-only fixture with a made-up username; production reads /auth/me.

const FIXTURE_PLAYER: Dictionary = {
	"id": "capture-player", "publicCode": "RR-CAPTURE", "username": "reflex_ace", "displayName": "Reflex Ace",
	"has_password": true, "accountState": "linked",
}
## [file name, settings page, account fixture, locale]
const SHOTS: Array[Array] = [
	["settings", &"hub", &"signed_in", "en"],
	["settings_tr", &"hub", &"signed_in", "tr"],
	["game_settings", &"game", &"signed_in", "en"],
	["game_settings_tr", &"game", &"signed_in", "tr"],
	["game_settings_toggles_off", &"game", &"signed_in", "en"],
	["account_security", &"account", &"signed_in", "en"],
	["account_security_tr", &"account", &"signed_in", "tr"],
	["account_guest", &"account", &"signed_out", "en"],
	["settings_signed_out", &"hub", &"signed_out", "en"],
	["change_password", &"change_password", &"signed_in", "en"],
	["recovery_code", &"recovery_code", &"signed_in", "en"],
	["recovery_email_tr", &"recovery_email", &"signed_in", "tr"],
	["recovery_email_pending_tr", &"recovery_email", &"signed_in", "tr"],
	["cloud_sync", &"cloud_sync", &"signed_in", "en"],
	["session_management", &"sessions", &"signed_in", "en"],
	["delete_account_confirmation", &"delete_account", &"signed_in", "en"],
	["notifications", &"notifications", &"signed_in", "en"],
	["help", &"help", &"signed_in", "en"],
	["about", &"about", &"signed_in", "en"],
]

var _folder: String


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].is_absolute_path():
		get_tree().quit(1)
		return
	_folder = args[0]
	var prefix: String = args[1] if args.size() > 1 else "after"
	var window_size := Vector2i(390, 844)
	if args.size() > 2 and "x" in args[2]:
		var parts: PackedStringArray = args[2].split("x")
		window_size = Vector2i(int(parts[0]), int(parts[1]))
	var only: PackedStringArray = args.slice(3) if args.size() > 3 else PackedStringArray()
	get_window().size = window_size
	# Throwaway profile: captures never touch the player's save.
	SaveService.store = SaveStore.new(_folder.path_join("capture-profile.json"))
	SaveService.store.onboarding_complete = true
	SaveService.store.music_enabled = true
	for flag: String in ["FEATURE_ONLINE_AUTH", "FEATURE_USERNAME_AUTH", "FEATURE_ACCOUNT_RECOVERY",
			"FEATURE_CLOUD_SYNC", "FEATURE_GUEST_ACCOUNT_UPGRADE", "FEATURE_RECOVERY_EMAIL"]:
		OnlineService.features[flag] = true
	if prefix == "before":
		for locale: String in ["en", "tr"]:
			TranslationServer.set_locale(locale)
			var legacy: Control = (load("res://scenes/settings.tscn") as PackedScene).instantiate() as Control
			add_child(legacy)
			await _image("settings_before" + ("" if locale == "en" else "_tr"))
			legacy.free()
		get_tree().quit()
		return
	for shot: Array in SHOTS:
		if not only.is_empty() and not only.has(shot[0]):
			continue
		TranslationServer.set_locale(shot[3])
		SaveService.store.language = shot[3]
		var signed_in: bool = shot[2] == &"signed_in"
		OnlineService.player = FIXTURE_PLAYER.duplicate() if signed_in else {}
		OnlineService.state = OnlineService.State.ONLINE if signed_in else OnlineService.State.OFFLINE
		OnlineService.sync_status = "completed" if signed_in else ""
		OnlineService.last_sync_unix = Time.get_unix_time_from_system() - 300.0 if signed_in else 0.0
		var off: bool = shot[0] == "game_settings_toggles_off"
		SaveService.store.sound = not off
		SaveService.store.music_enabled = not off
		SaveService.store.haptics = not off
		var screen: Control = (load("res://scenes/settings.tscn") as PackedScene).instantiate() as Control
		screen.set("page", shot[1])
		if shot[0] == "recovery_email_pending_tr":
			OnlineService.player["recovery_email"] = "player@example.test"
		add_child(screen)
		if shot[0] == "delete_account_confirmation":
			await _settle()
			(screen.find_child("Row_delete_understand", true, false) as Button).pressed.emit()
			(screen.find_child("DeleteAccount", true, false) as Button).pressed.emit()
		await _image("%s%s" % [shot[0], "" if prefix == "after" else "_" + prefix])
		screen.free()
	get_tree().quit()


func _settle() -> void:
	for frame: int in range(10):
		await get_tree().process_frame


func _image(name: String) -> void:
	await _settle()
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	if image.save_png(_folder.path_join("%s.png" % name)) != OK:
		push_error("Screenshot could not be saved for %s" % name)
