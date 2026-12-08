extends Node

## OS-40 notifications: OS permission (explainer first, OS dialog at most once), FCM token registration, foreground
## and tapped notifications, allowlisted deep links (never during a run), unread count, preferences (server for
## signed-in players, local for guests), meaningful-activity pings and guest-only local reminders.
## Tokens stay in memory and go only to the backend; they are never persisted or logged here.

signal permission_changed(status: String)
## `registered` only; the token value is never exposed to the rest of the game.
signal token_updated(registered: bool)
signal notification_received(payload: Dictionary)
signal notification_opened(payload: Dictionary)
signal unread_count_changed(count: int)
signal preferences_changed(preferences: Dictionary)
signal registration_failed(code: String)
signal registration_completed

const STORE_PATH: String = "user://notifications.cfg"
const STORE_VERSION: int = 1
const PROMPT_COOLDOWN_SEC: int = 3 * 86400
const MAX_PROMPT_DECLINES: int = 2
const ACTIVITY_THROTTLE_MSEC: int = 10 * 60 * 1000
const CATEGORIES: Array[String] = ["social", "duels", "challenges", "rewards", "seasons", "achievements", "reminders", "announcements"]
const DEFAULT_PREFERENCES: Dictionary = {
	"enabled": true, "social": true, "duels": true, "challenges": true, "rewards": true, "seasons": true,
	"achievements": true, "reminders": true, "announcements": false,
	"quiet_hours_enabled": true, "quiet_hours_start": "22:00", "quiet_hours_end": "09:00",
}
const LEGACY_KEYS: Dictionary = {"social": "social", "duels": "duels", "challenges": "daily", "seasons": "seasons"}
const LOCAL_RETENTION_ID: int = 4002
const LOCAL_RETENTION_LATE_ID: int = 4005
const LOCAL_DAILY_ID: int = 4100
const PROMPT_SCENE: String = "res://ui/notifications/notification_permission_dialog.gd"

var provider: NotificationProvider
var unread_count: int = 0
var permission: String = "unsupported"
var analytics: Dictionary = {} # event -> count (session only)

var _store := ConfigFile.new()
var _token: String = ""
var _registered_player: String = ""
var _pending_link: Dictionary = {}
var _last_activity_msec: int = -ACTIVITY_THROTTLE_MSEC
var _banner: CanvasLayer


func _ready() -> void:
	_load_store()
	provider = _make_provider()
	provider.token_received.connect(_on_token)
	provider.token_failed.connect(_on_token_failed)
	provider.permission_result.connect(_on_permission_result)
	provider.message_received.connect(_on_message)
	provider.notification_opened.connect(_on_opened)
	provider.initialize()
	permission = provider.permission_status()
	_store.set_value("state", "permission", permission)
	var launch: Dictionary = provider.consume_launch_payload()
	if not launch.is_empty():
		_on_opened(launch)
	elif not str(_store.get_value("state", "pending_route", "")).is_empty():
		var saved: Variant = JSON.parse_string(str(_store.get_value("state", "pending_route", "")))
		if saved is Dictionary:
			_pending_link = DeepLinkRouter.parse(saved)
	OnlineService.changed.connect(_on_online_changed)
	get_tree().scene_changed.connect(_flush_pending_link)
	if permission == "granted":
		provider.fetch_token()


func _make_provider() -> NotificationProvider:
	if DisplayServer.get_name() == "headless":
		return NotificationProvider.new()
	if AndroidNotificationProvider.available():
		return AndroidNotificationProvider.new()
	return NotificationProvider.new()


func _notification(what: int) -> void:
	if provider == null:
		return
	if what == NOTIFICATION_APPLICATION_RESUMED:
		provider.cancel_all_local()
		var status: String = provider.permission_status()
		if status != permission:
			_on_permission_result(status)
		record_activity("foreground")
		refresh_unread()
	elif what == NOTIFICATION_APPLICATION_PAUSED:
		_schedule_local_reminders()
		_save_store()


# ------------------------------------------------------------------ installation + store

func installation_id() -> String:
	var id: String = str(_store.get_value("state", "installation_id", ""))
	if id.is_empty():
		var bytes: PackedByteArray = Crypto.new().generate_random_bytes(16)
		bytes[6] = (bytes[6] & 0x0f) | 0x40
		bytes[8] = (bytes[8] & 0x3f) | 0x80
		var hex: String = bytes.hex_encode()
		id = "%s-%s-%s-%s-%s" % [hex.substr(0, 8), hex.substr(8, 4), hex.substr(12, 4), hex.substr(16, 4), hex.substr(20, 12)]
		_store.set_value("state", "installation_id", id)
		_save_store()
	return id


func _load_store() -> void:
	if _store.load(STORE_PATH) != OK:
		_store = ConfigFile.new()
	var version: int = int(_store.get_value("meta", "version", STORE_VERSION))
	if version > STORE_VERSION:
		# Written by a newer build: keep the installation id, reset everything else rather than misread it.
		var keep: Variant = _store.get_value("state", "installation_id", "")
		_store = ConfigFile.new()
		_store.set_value("state", "installation_id", keep)
	_store.set_value("meta", "version", STORE_VERSION)


func _save_store() -> void:
	_store.save(STORE_PATH)


# ------------------------------------------------------------------ permission UX

## Whether the in-app explainer may be shown for `trigger` (onboarding, games, daily, social).
func should_prompt(trigger: StringName) -> bool:
	if not provider.supported() or provider.permission_status() != "not_determined":
		return false
	if not SaveService.store.onboarding_complete or not DeepLinkRouter.can_route_now(get_tree()):
		return false
	if int(_store.get_value("prompt", "declines", 0)) >= MAX_PROMPT_DECLINES:
		return false
	var last: int = int(_store.get_value("prompt", "last_unix", 0))
	if last > 0 and int(Time.get_unix_time_from_system()) - last < PROMPT_COOLDOWN_SEC:
		return false
	match trigger:
		&"games":
			return int(_store.get_value("state", "games_completed", 0)) >= 3
		&"onboarding", &"daily", &"social":
			return true
	return false


## Shows the explainer over `host` when allowed. Returns true if it was shown.
func maybe_prompt(trigger: StringName, host: Node) -> bool:
	if host == null or not should_prompt(trigger):
		return false
	_store.set_value("prompt", "last_unix", int(Time.get_unix_time_from_system()))
	_save_store()
	_track("permission_prompt_shown", {"trigger": String(trigger)})
	var dialog: Control = (load(PROMPT_SCENE) as GDScript).new()
	dialog.connect("accepted", enable_notifications)
	dialog.connect("declined", func() -> void:
		_store.set_value("prompt", "declines", int(_store.get_value("prompt", "declines", 0)) + 1)
		_save_store()
		_track("permission_prompt_declined", {}))
	host.add_child(dialog)
	return true


## Explainer "Enable": the OS dialog appears only if it never has; otherwise this reflects the saved choice.
func enable_notifications() -> void:
	_track("permission_requested", {})
	provider.request_permission()


func open_system_settings() -> void:
	provider.open_settings()


func note_game_completed() -> void:
	_store.set_value("state", "games_completed", int(_store.get_value("state", "games_completed", 0)) + 1)
	record_activity("game_completed")


func _on_permission_result(status: String) -> void:
	var changed: bool = status != permission
	permission = status
	_store.set_value("state", "permission", status)
	_save_store()
	if changed:
		permission_changed.emit(status)
		_track("permission_" + status, {})
	if status == "granted":
		provider.fetch_token()
	elif status == "denied" and not _registered_player.is_empty():
		# Respect the OS choice: the backend stops targeting this installation.
		_register({"permission": "denied"})


# ------------------------------------------------------------------ token + registration

func is_registered() -> bool:
	return not _registered_player.is_empty() and not _token.is_empty()


func _on_token(token: String) -> void:
	if token.is_empty() or token.length() > 512:
		return
	var rotated: bool = token != _token
	_token = token
	if rotated or _registered_player != _player_id():
		await _register({})


func _on_token_failed(code: String) -> void:
	_track("token_failed", {"code": code})
	registration_failed.emit(code)


func _player_id() -> String:
	return str(OnlineService.player.get("id", ""))


func _register(extra: Dictionary) -> void:
	var player: String = _player_id()
	if player.is_empty() or OnlineService.state != OnlineService.State.ONLINE:
		return
	var body: Dictionary = device_body()
	body.merge(extra, true)
	if not _token.is_empty() and permission == "granted":
		body["push_token"] = _token
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/notifications/devices/register", HTTPClient.METHOD_POST, body)
	if reply.status == 404:
		# Older backend without the OS-40 route: legacy endpoint accepts the same body.
		reply = await OnlineService.call_api("/notifications/devices", HTTPClient.METHOD_POST, body)
	if reply.ok():
		_registered_player = player
		if body.has("push_token"):
			# Server push now covers this account: guest local reminders are reconciled away.
			provider.cancel_all_local()
		token_updated.emit(body.has("push_token"))
		registration_completed.emit()
		_track("device_registered", {"with_token": body.has("push_token")})
		refresh_unread()
	else:
		registration_failed.emit(reply.code)


## Registration body (also used by OnlineService heartbeats). No token here.
func device_body() -> Dictionary:
	return {
		"installation_id": installation_id(),
		"platform": provider.platform() if provider.supported() else ("android" if OS.has_feature("android") else "ios" if OS.has_feature("ios") else "unknown"),
		"app_version": str(ProjectSettings.get_setting("application/config/version", "")),
		"build_number": str(ProjectSettings.get_setting("application/config/build", "")),
		"locale": TranslationServer.get_locale().substr(0, 16),
		"timezone": provider.timezone_id(),
		"permission": permission if permission != "unsupported" else "unknown",
	}


func _on_online_changed() -> void:
	var player: String = _player_id()
	if player.is_empty():
		_registered_player = ""
		_set_unread(0)
		return
	if player != _registered_player and OnlineService.state == OnlineService.State.ONLINE:
		await _register({})
		await sync_preferences()


## Logout: forget the binding; OnlineService.sign_out already tells the backend to drop this device's token.
func on_signed_out() -> void:
	_registered_player = ""
	_set_unread(0)


# ------------------------------------------------------------------ messages + deep links

func _on_message(payload: Dictionary) -> void:
	_track("notification_received", {"type": str(payload.get("type", ""))})
	notification_received.emit(payload)
	refresh_unread()
	if DeepLinkRouter.can_route_now(get_tree()):
		_show_banner(payload)


func _on_opened(payload: Dictionary) -> void:
	var link: Dictionary = DeepLinkRouter.parse(payload)
	_track("notification_opened", {"type": link["type"], "destination": link["destination"]})
	notification_opened.emit(link)
	if not str(link["notification_id"]).is_empty() and OnlineService.enabled("FEATURE_NOTIFICATION_INBOX"):
		mark_opened(str(link["notification_id"]))
	open_link(link)


## Routes now, or keeps the link (also across restarts) until no run is in progress.
func open_link(link: Dictionary) -> void:
	_pending_link = link
	_store.set_value("state", "pending_route", JSON.stringify({"version": DeepLinkRouter.VERSION,
		"destination": link.get("destination", ""), "entity_id": link.get("entity_id", ""), "type": link.get("type", "")}))
	_save_store()
	_flush_pending_link.call_deferred()


func pending_link() -> Dictionary:
	return _pending_link.duplicate()


func _flush_pending_link() -> void:
	if _pending_link.is_empty() or not DeepLinkRouter.can_route_now(get_tree()):
		return
	# Cold start: wait for the first real screen (bootstrap still deciding onboarding/auth).
	var scene: Node = get_tree().current_scene
	if scene == null or scene.scene_file_path.is_empty() or scene.scene_file_path.ends_with("bootstrap.tscn"):
		return
	var link: Dictionary = _pending_link
	_pending_link = {}
	_store.set_value("state", "pending_route", "")
	_save_store()
	DeepLinkRouter.route(link)
	if link.get("destination", DeepLinkRouter.FALLBACK) != DeepLinkRouter.FALLBACK:
		OnlineService.track_analytics("notification", {"stage":"destination_viewed"})


func _show_banner(payload: Dictionary) -> void:
	if _banner != null and is_instance_valid(_banner):
		_banner.queue_free()
	_banner = CanvasLayer.new()
	_banner.layer = 90
	var button := Button.new()
	button.text = "%s\n%s" % [str(payload.get("title", "Reflex Rush")), str(payload.get("body", ""))]
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	button.offset_left = 24
	button.offset_right = -24
	button.offset_top = 48
	button.custom_minimum_size = Vector2(0, 96)
	button.pressed.connect(func() -> void:
		_banner.queue_free()
		_on_opened(payload))
	_banner.add_child(button)
	get_tree().root.add_child(_banner)
	var banner: CanvasLayer = _banner
	get_tree().create_timer(4.0).timeout.connect(func() -> void:
		if is_instance_valid(banner):
			banner.queue_free())


# ------------------------------------------------------------------ inbox API (Notification Center)

func inbox_available() -> bool:
	return OnlineService.enabled("FEATURE_NOTIFICATION_INBOX") and not _player_id().is_empty()


func fetch_page(cursor: String = "", category: String = "", unread_only: bool = false) -> OnlineHttp.Reply:
	var query: PackedStringArray = ["limit=20", "locale=" + ("tr" if TranslationServer.get_locale().begins_with("tr") else "en")]
	if not cursor.is_empty():
		query.append("cursor=" + cursor.uri_encode())
	if category in CATEGORIES:
		query.append("category=" + category)
	if unread_only:
		query.append("unread=true")
	return await OnlineService.call_api("/notifications?" + "&".join(query))


func refresh_unread() -> void:
	if not inbox_available():
		return
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/notifications/unread-count")
	if reply.ok() and reply.data is Dictionary:
		_set_unread(int(reply.data.get("unread", 0)))


func mark_read(id: String) -> bool:
	return await _inbox_post("/notifications/%s/read" % id.uri_encode())


func mark_opened(id: String) -> bool:
	return await _inbox_post("/notifications/%s/opened" % id.uri_encode())


func mark_all_read(category: String = "") -> bool:
	var body: Dictionary = {"category": category} if category in CATEGORIES else {}
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/notifications/read-all", HTTPClient.METHOD_POST, body)
	_apply_unread(reply)
	if reply.ok():
		provider.clear_delivered()
	return reply.ok()


func delete_notification(id: String) -> bool:
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/notifications/%s" % id.uri_encode(), HTTPClient.METHOD_DELETE)
	_apply_unread(reply)
	return reply.ok()


func _inbox_post(path: String) -> bool:
	if not inbox_available():
		return false
	var reply: OnlineHttp.Reply = await OnlineService.call_api(path, HTTPClient.METHOD_POST)
	_apply_unread(reply)
	return reply.ok()


func _apply_unread(reply: OnlineHttp.Reply) -> void:
	if reply.ok() and reply.data is Dictionary and reply.data.has("unread"):
		_set_unread(int(reply.data["unread"]))


func _set_unread(count: int) -> void:
	if count != unread_count:
		unread_count = count
		unread_count_changed.emit(count)


# ------------------------------------------------------------------ preferences

func preferences() -> Dictionary:
	var stored: Variant = _store.get_value("prefs", "values", {})
	var merged: Dictionary = DEFAULT_PREFERENCES.duplicate()
	if stored is Dictionary:
		for key: String in DEFAULT_PREFERENCES:
			if stored.has(key) and typeof(stored[key]) == typeof(DEFAULT_PREFERENCES[key]):
				merged[key] = stored[key]
	return merged


func set_preference(key: String, value: Variant) -> bool:
	if not DEFAULT_PREFERENCES.has(key) or typeof(value) != typeof(DEFAULT_PREFERENCES[key]):
		return false
	if key in ["quiet_hours_start", "quiet_hours_end"] and RegEx.create_from_string("^([01]\\d|2[0-3]):[0-5]\\d$").search(str(value)) == null:
		return false
	var prefs: Dictionary = preferences()
	prefs[key] = value
	_store.set_value("prefs", "values", prefs)
	_save_store()
	preferences_changed.emit(prefs)
	_track("preference_changed", {"key": key})
	if _player_id().is_empty():
		return true
	if OnlineService.enabled("FEATURE_NOTIFICATION_PREFERENCES"):
		var patch: Dictionary = {key: value}
		var reply: OnlineHttp.Reply = await OnlineService.call_api("/notifications/preferences", HTTPClient.METHOD_PATCH, patch)
		if not reply.ok():
			_store.set_value("prefs", "dirty", true)
			_save_store()
	elif LEGACY_KEYS.has(key):
		# Pre-OS-40 backend contract (PUT) keeps working while the new preferences flag is off.
		await OnlineService.update_push_preferences({LEGACY_KEYS[key]: value})
	return true


## Signed-in: server is the source of truth, except unsynced local edits (dirty) which are pushed first.
func sync_preferences() -> void:
	if _player_id().is_empty() or not OnlineService.enabled("FEATURE_NOTIFICATION_PREFERENCES"):
		return
	var local: Dictionary = preferences()
	if bool(_store.get_value("prefs", "dirty", false)):
		var patch: Dictionary = local.duplicate()
		patch["timezone"] = provider.timezone_id()
		var pushed: OnlineHttp.Reply = await OnlineService.call_api("/notifications/preferences", HTTPClient.METHOD_PATCH, patch)
		if pushed.ok():
			_store.set_value("prefs", "dirty", false)
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/notifications/preferences")
	if reply.ok() and reply.data is Dictionary and reply.data.get("notification_preferences") is Dictionary:
		var server: Dictionary = reply.data["notification_preferences"]
		var merged: Dictionary = preferences()
		for key: String in DEFAULT_PREFERENCES:
			if server.has(key) and typeof(server[key]) == typeof(DEFAULT_PREFERENCES[key]):
				merged[key] = server[key]
		_store.set_value("prefs", "values", merged)
		_save_store()
		preferences_changed.emit(merged)


# ------------------------------------------------------------------ activity + local reminders

## Meaningful activity only (never background polling or token refresh).
func record_activity(kind: String) -> void:
	if _player_id().is_empty() or not OnlineService.enabled("FEATURE_PUSH_NOTIFICATIONS"):
		return
	var now: int = Time.get_ticks_msec()
	if kind == "foreground" and now - _last_activity_msec < ACTIVITY_THROTTLE_MSEC:
		return
	_last_activity_msec = now
	await OnlineService.call_api("/notifications/activity", HTTPClient.METHOD_POST,
		{"kind": kind, "timezone": provider.timezone_id(), "locale": TranslationServer.get_locale().substr(0, 16)})


func local_reminders_enabled() -> bool:
	var flag: bool = OnlineService.enabled("FEATURE_NOTIFICATION_LOCAL_REMINDERS") if OnlineService.configured() \
		else bool(ProjectSettings.get_setting("onesecond/notifications/local_reminders", false))
	var prefs: Dictionary = preferences()
	return flag and provider.supported() and permission == "granted" and bool(prefs["enabled"]) and not is_registered()


## Guest / offline only: an inactivity nudge and today's unfinished daily missions, both from real local state.
func _schedule_local_reminders() -> void:
	provider.cancel_all_local()
	if not local_reminders_enabled():
		return
	var prefs: Dictionary = preferences()
	if bool(prefs["reminders"]):
		provider.schedule_local(LOCAL_RETENTION_ID, "reminders", "Reflex Rush", tr("NOTIF_RETENTION_DAY_2"),
			2 * 86400, {"version": "1", "type": "RETENTION_DAY_2", "destination": "HOME"})
		provider.schedule_local(LOCAL_RETENTION_LATE_ID, "reminders", "Reflex Rush", tr("NOTIF_RETENTION_DAY_5"),
			5 * 86400, {"version": "1", "type": "RETENTION_DAY_5", "destination": "DAILY_CHALLENGE"})
	if bool(prefs["challenges"]) and _daily_missions_open():
		var delay: int = _seconds_until_local(18 * 60)
		if delay > 0:
			provider.schedule_local(LOCAL_DAILY_ID, "challenges", "Reflex Rush", tr("NOTIF_DAILY_CHALLENGE_INCOMPLETE"),
				delay, {"version": "1", "type": "DAILY_CHALLENGE_INCOMPLETE", "destination": "DAILY_CHALLENGE"})


func _daily_missions_open() -> bool:
	if ProgressionService.progression == null:
		return false
	for item: Dictionary in ProgressionService.progression.daily_missions():
		if not bool(item.get("completed", false)):
			return true
	return false


## Seconds until the next local wall-clock minute today (≤ 0 when already past or inside quiet hours).
func _seconds_until_local(minute_of_day: int) -> int:
	var now: Dictionary = Time.get_time_dict_from_system()
	var current: int = int(now["hour"]) * 60 + int(now["minute"])
	return (minute_of_day - current) * 60


# ------------------------------------------------------------------ analytics

## Privacy-conscious funnel counters: event names and coarse params only (no ids, no tokens).
func _track(event: String, params: Dictionary) -> void:
	if event == "notification_opened":
		OnlineService.track_analytics("notification", {"stage":"opened"})
	analytics[event] = int(analytics.get(event, 0)) + 1
	if OS.is_debug_build() or OnlineService.enabled("FEATURE_NOTIFICATION_ANALYTICS"):
		print("[NOTIF] %s %s" % [event, JSON.stringify(params)])
