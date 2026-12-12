extends Node

signal changed
signal live_ops_changed
signal live_ad_policy_changed

enum State { OFFLINE, CONNECTING, AUTHENTICATING, ONLINE, DEGRADED, SESSION_EXPIRED }

const PREFIX: String = "/api/v1"
const AnalyticsUploader = preload("res://services/online/analytics_uploader.gd")
const ANALYTICS_FEATURE: String = "FEATURE_ANALYTICS_INGESTION"
const LiveOps = preload("res://services/online/live_ops_config.gd")
const CONFIG_REFRESH_SECONDS: float = 300.0
const CONFIG_MIN_REQUEST_MS: int = 15000
const AUTH_FEATURE: String = "FEATURE_ONLINE_AUTH"

var state: State = State.OFFLINE
var features: Dictionary = {}
var player: Dictionary = {}
var last_code: String
var sync_status: String = ""
## Unix seconds of the last successful cloud sync in this app session (0 = none yet). Not persisted.
var last_sync_unix: float = 0.0
var _base: String
var _http: OnlineHttp
var _auth: OnlineAuth
var _epoch: int
var _presence_timer: Timer
var _presence_paused: bool = false
var _live_ops: LiveOps
var _config_timer: Timer
var _config_fetching: bool = false
var _config_last_attempt_ms: int = -CONFIG_MIN_REQUEST_MS
var _config_last_ok: bool = false
var _analytics: AnalyticsUploader


func _ready() -> void:
	_http = OnlineHttp.new()
	_auth = OnlineAuth.new()
	add_child(_http)
	add_child(_auth)
	_presence_timer = Timer.new()
	_presence_timer.wait_time = 30.0
	_presence_timer.one_shot = false
	_presence_timer.timeout.connect(_presence_heartbeat)
	add_child(_presence_timer)
	_base = _setting("ONESECOND_API_BASE_URL", "online/api_base_url").trim_suffix("/")
	if not valid_origin(_base, OS.is_debug_build()):
		_base = ""
	_auth.api_key = _setting("ONESECOND_FIREBASE_API_KEY", "online/firebase_api_key")
	_load_ranked()
	var rules := load("res://data/game_rules.tres") as GameRules
	_live_ops = LiveOps.new(rules.registry if rules != null else null,
		str(ProjectSettings.get_setting("application/config/version", "")))
	_config_timer = Timer.new()
	_config_timer.wait_time = CONFIG_REFRESH_SECONDS
	_config_timer.ignore_time_scale = true
	_config_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	_config_timer.timeout.connect(_refresh_config)
	add_child(_config_timer)
	AppState.foreground_changed.connect(_on_config_foreground)
	if configured():
		_live_ops.load_cache(LiveOps.cache_path(_base), _base)
		features = _live_ops.features.duplicate()
		_config_timer.start()
		_setup_analytics(rules)
	discover.call_deferred()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_presence_paused = true
		if _presence_timer != null:
			_presence_timer.stop()
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_presence_paused = false
		_sync_presence_timer()



func _on_config_foreground(active: bool) -> void:
	if _config_timer == null or not configured():
		return
	if not active:
		_config_timer.stop()
		return
	_config_timer.start()
	_refresh_config.call_deferred()


static func valid_origin(origin: String, debug: bool = false) -> bool:
	var parts: PackedStringArray = origin.split("://", false, 1)
	if parts.size() != 2 or parts[1].is_empty() or parts[1].contains("@") \
			or parts[1].contains("?") or parts[1].contains("#") or parts[1].contains("/") \
			or parts[1].contains("\\") or parts[1].contains(" ") or parts[1].contains("\n") or parts[1].contains("\r"):
		return false
	if parts[0] == "https":
		return true
	return debug and parts[0] == "http" and parts[1].get_slice(":", 0) in ["127.0.0.1", "localhost"]


func configured() -> bool:
	return not _base.is_empty()


func enabled(feature: String) -> bool:
	return feature != "FEATURE_AI_RANKED_MATCHES" and configured() and features.get(feature, false) == true


func has_feature(feature: String) -> bool:
	return configured() and features.has(feature)


func discover() -> bool:
	return await _refresh_config(true)


func _refresh_config(discovery: bool = false) -> bool:
	if not configured() or not AppState.foreground or _config_fetching or (discovery and state == State.AUTHENTICATING):
		return false
	var now: int = Time.get_ticks_msec()
	if now - _config_last_attempt_ms < CONFIG_MIN_REQUEST_MS:
		return _config_last_ok
	_config_last_attempt_ms = now
	_config_fetching = true
	var epoch: int = _epoch
	if discovery:
		_update(State.CONNECTING)
	var previous_ads: Dictionary = live_ad_policy()
	var previous_features: Dictionary = features
	var reply: OnlineHttp.Reply = await _request("/config", HTTPClient.METHOD_GET, {})
	_config_fetching = false
	_config_last_ok = reply.ok() and reply.data is Dictionary and _live_ops.ingest(reply.data, "network")
	if not _config_last_ok:
		if not reply.ok():
			_live_ops.errors["fetch"] = "OS43D_FETCH_FAILED"
		elif not reply.data is Dictionary:
			_live_ops.errors["fetch"] = "OS43D_INVALID_DOMAIN"
		live_ops_changed.emit()
		if discovery and epoch == _epoch and state == State.CONNECTING:
			_update(State.DEGRADED, reply.code if not reply.code.is_empty() else "INVALID_RESPONSE")
		return false
	features = _live_ops.features.duplicate()
	_live_ops.save_cache(LiveOps.cache_path(_base), _base)
	if previous_ads != live_ad_policy() or _ad_flags_changed(previous_features):
		live_ad_policy_changed.emit()
	live_ops_changed.emit()
	if epoch == _epoch and state != State.AUTHENTICATING:
		if discovery or (enabled(AUTH_FEATURE) and state == State.OFFLINE and player.is_empty()):
			_update(State.ONLINE if enabled(AUTH_FEATURE) and not player.is_empty() else State.OFFLINE)
			restore_session.call_deferred()
		elif not enabled(AUTH_FEATURE) and state == State.ONLINE:
			_update(State.OFFLINE)
		elif features != previous_features:
			_sync_presence_timer()
			changed.emit()
	return true


func _ad_flags_changed(previous: Dictionary) -> bool:
	for flag: String in ["FEATURE_REWARDED_ADS", "FEATURE_REWARDED_CONTINUE", "FEATURE_REWARDED_DOUBLE_SCORE", "FEATURE_ADMOB_SSV"]:
		if previous.get(flag) != features.get(flag):
			return true
	return false


func live_games_snapshot() -> Dictionary:
	return _live_ops.games_snapshot() if _live_ops != null else {}


## Publication version behind live_games_snapshot(); 0 means the bundled defaults.
func live_games_version() -> int:
	return _live_ops.version("minigames") if _live_ops != null else 0


func live_ad_policy() -> Dictionary:
	return _live_ops.ad_policy() if _live_ops != null else {}


func live_ad_allowed(toggle: String, placement: String) -> bool:
	return _live_ops == null or _live_ops.ad_allowed(toggle, placement)


func live_reward_cap(type: String, local_cap: int) -> int:
	return _live_ops.ad_reward_cap(type, local_cap) if _live_ops != null else local_cap


func live_ops_diagnostics() -> Dictionary:
	if not OS.is_debug_build() or _live_ops == null:
		return {}
	var flags: Dictionary = {}
	for flag: String in LiveOps.KNOWN_FEATURES:
		if flag not in LiveOps.DEPLOY_ONLY or flag == "FEATURE_AI_RANKED_MATCHES":
			flags[flag] = features.get(flag, null) if flag != "FEATURE_AI_RANKED_MATCHES" else false
	return {"minigames": _live_ops.version("minigames"), "minigames_source": _live_ops.source("minigames"),
		"ads": _live_ops.version("ads"), "ads_source": _live_ops.source("ads"),
		"flags_source": _live_ops.feature_source, "flags": flags,
		"last_fetch_unix": _live_ops.last_fetch_unix, "errors": _live_ops.errors.duplicate()}


## Launch: bring back the previous session (guest or username account) from the stored refresh token so the
## player stays signed in until they sign out or clear app data. Does nothing without a stored session.
func restore_session() -> bool:
	if not player.is_empty() or not enabled(AUTH_FEATURE) or not _auth.has_stored_session():
		return false
	return await sign_in()


func sign_in() -> bool:
	## Guest / anonymous Firebase bootstrap (existing OS-10 flow).
	if not enabled(AUTH_FEATURE) or state in [State.CONNECTING, State.AUTHENTICATING]:
		return false
	var epoch: int = _epoch
	_update(State.AUTHENTICATING)
	var authenticated: bool = await _auth.anonymous()
	if epoch != _epoch:
		return false
	if not authenticated:
		_update(State.SESSION_EXPIRED, _auth.error_code)
		return false
	return await _finish_authenticated_session(epoch)


func register_username(username: String, password: String) -> Dictionary:
	if not enabled("FEATURE_USERNAME_AUTH"):
		return {"ok": false, "code": "FEATURE_DISABLED"}
	if state in [State.CONNECTING, State.AUTHENTICATING]:
		return {"ok": false, "code": "BUSY"}
	var epoch: int = _epoch
	_update(State.AUTHENTICATING)
	var headers := PackedStringArray(["Content-Type: application/json"])
	# Optional guest bearer so register can upgrade the current anonymous player.
	var token: String = await _auth.token()
	if not token.is_empty():
		headers.append("Authorization: Bearer %s" % token)
	var reply: OnlineHttp.Reply = await _http.send(
		_base + PREFIX + "/auth/register", HTTPClient.METHOD_POST, headers,
		JSON.stringify({"username": username, "password": password}))
	if epoch != _epoch:
		return {"ok": false, "code": "CANCELLED"}
	if not reply.ok() or not reply.data is Dictionary:
		_update(State.DEGRADED if state != State.ONLINE else state, reply.code)
		return {"ok": false, "code": reply.code}
	var finished: bool = await _complete_custom_token_login(str(reply.data.get("custom_token", "")), epoch)
	if not finished:
		return {"ok": false, "code": last_code if not last_code.is_empty() else "AUTH_FAILED"}
	return {
		"ok": true,
		"recovery_code": str(reply.data.get("recovery_code", "")),
		"player": player,
	}


func login_username(username: String, password: String) -> Dictionary:
	if not enabled("FEATURE_USERNAME_AUTH"):
		return {"ok": false, "code": "FEATURE_DISABLED"}
	if state in [State.CONNECTING, State.AUTHENTICATING]:
		return {"ok": false, "code": "BUSY"}
	var epoch: int = _epoch
	_update(State.AUTHENTICATING)
	var reply: OnlineHttp.Reply = await _request("/auth/login", HTTPClient.METHOD_POST, {
		"username": username, "password": password,
	}, "")
	if epoch != _epoch:
		return {"ok": false, "code": "CANCELLED"}
	if not reply.ok() or not reply.data is Dictionary:
		_update(State.SESSION_EXPIRED if reply.code == "INVALID_CREDENTIALS" else State.DEGRADED, reply.code)
		return {"ok": false, "code": reply.code}
	var finished: bool = await _complete_custom_token_login(str(reply.data.get("custom_token", "")), epoch)
	if not finished:
		return {"ok": false, "code": last_code if not last_code.is_empty() else "AUTH_FAILED"}
	return {"ok": true, "player": player}


func guest_upgrade(username: String, password: String) -> Dictionary:
	if not enabled("FEATURE_GUEST_ACCOUNT_UPGRADE"):
		return {"ok": false, "code": "FEATURE_DISABLED"}
	if player.is_empty() or state != State.ONLINE:
		return {"ok": false, "code": "AUTH_REQUIRED"}
	var epoch: int = _epoch
	var reply: OnlineHttp.Reply = await call_api("/auth/guest-upgrade", HTTPClient.METHOD_POST, {
		"username": username, "password": password,
	})
	if epoch != _epoch:
		return {"ok": false, "code": "CANCELLED"}
	if not reply.ok() or not reply.data is Dictionary:
		return {"ok": false, "code": reply.code}
	var finished: bool = await _complete_custom_token_login(str(reply.data.get("custom_token", "")), epoch)
	if not finished:
		return {"ok": false, "code": last_code if not last_code.is_empty() else "AUTH_FAILED"}
	return {
		"ok": true,
		"recovery_code": str(reply.data.get("recovery_code", "")),
		"player": player,
	}


func refresh_account_snapshot() -> Dictionary:
	var reply: OnlineHttp.Reply = await call_api("/auth/me")
	if reply.ok() and reply.data is Dictionary:
		player = reply.data
		changed.emit()
		return reply.data
	return {}


func change_password(current_password: String, new_password: String) -> Dictionary:
	var reply: OnlineHttp.Reply = await call_api("/auth/change-password", HTTPClient.METHOD_POST, {
		"current_password": current_password, "new_password": new_password,
	})
	if not reply.ok() or not reply.data is Dictionary:
		return {"ok": false, "code": reply.code}
	var token: String = str(reply.data.get("custom_token", ""))
	if not token.is_empty():
		var epoch: int = _epoch
		if not await _complete_custom_token_login(token, epoch):
			return {"ok": false, "code": last_code if not last_code.is_empty() else "AUTH_FAILED"}
	return {"ok": true, "player": player}


func reset_password_with_recovery(username: String, recovery_code: String, new_password: String) -> Dictionary:
	if not enabled("FEATURE_ACCOUNT_RECOVERY"):
		return {"ok": false, "code": "FEATURE_DISABLED"}
	var epoch: int = _epoch
	_update(State.AUTHENTICATING)
	var reply: OnlineHttp.Reply = await _request("/auth/recovery/reset-password", HTTPClient.METHOD_POST, {
		"username": username, "recovery_code": recovery_code, "new_password": new_password,
	}, "")
	if epoch != _epoch:
		return {"ok": false, "code": "CANCELLED"}
	if not reply.ok() or not reply.data is Dictionary:
		_update(State.DEGRADED, reply.code)
		return {"ok": false, "code": reply.code}
	var finished: bool = await _complete_custom_token_login(str(reply.data.get("custom_token", "")), epoch)
	if not finished:
		return {"ok": false, "code": last_code if not last_code.is_empty() else "AUTH_FAILED"}
	return {
		"ok": true,
		"recovery_code": str(reply.data.get("recovery_code", "")),
		"player": player,
	}


func regenerate_recovery_code(password: String) -> Dictionary:
	if not enabled("FEATURE_ACCOUNT_RECOVERY"):
		return {"ok": false, "code": "FEATURE_DISABLED"}
	var reply: OnlineHttp.Reply = await call_api("/auth/recovery/regenerate", HTTPClient.METHOD_POST, {
		"password": password,
	})
	if not reply.ok() or not reply.data is Dictionary:
		return {"ok": false, "code": reply.code}
	return {"ok": true, "recovery_code": str(reply.data.get("recovery_code", ""))}


func recovery_email_enabled() -> bool:
	return enabled("FEATURE_ACCOUNT_RECOVERY") and enabled("FEATURE_RECOVERY_EMAIL")


## The account's recovery address, verified or still waiting for its link, or "".
func recovery_email() -> String:
	var email: Variant = player.get("recovery_email")
	return email if email is String else ""


func recovery_email_verified() -> bool:
	return not recovery_email().is_empty() and bool(player.get("recovery_email_verified", false))


## Firebase emails a verification link; the address works for resets only after it is opened.
func add_recovery_email(email: String, password: String) -> String:
	return await _store_recovery_email("/auth/recovery/email", {
		"email": email, "password": password, "language": _mail_language(),
	})


func verify_recovery_email() -> String:
	return await _store_recovery_email("/auth/recovery/email/verify", {})


func remove_recovery_email(password: String) -> String:
	return await _store_recovery_email("/auth/recovery/email/remove", {"password": password})


## The server answers the same for every username, so success does not mean the account has an email.
func request_password_reset(username: String) -> String:
	var reply: OnlineHttp.Reply = await call_api("/auth/recovery/request-reset", HTTPClient.METHOD_POST, {
		"username": username, "language": _mail_language(),
	}, false)
	return "" if reply.ok() else reply.code


func _store_recovery_email(path: String, payload: Dictionary) -> String:
	var reply: OnlineHttp.Reply = await call_api(path, HTTPClient.METHOD_POST, payload)
	if not reply.ok() or not reply.data is Dictionary:
		return reply.code if not reply.code.is_empty() else "NETWORK_ERROR"
	player.merge(reply.data, true)
	changed.emit()
	return ""


func _mail_language() -> String:
	return "tr" if TranslationServer.get_locale().begins_with("tr") else "en"


func logout_all_devices(password: String) -> Dictionary:
	var reply: OnlineHttp.Reply = await call_api("/auth/logout-all", HTTPClient.METHOD_POST, {
		"password": password,
	})
	if not reply.ok():
		return {"ok": false, "code": reply.code}
	sign_out()
	return {"ok": true}


## Username of the signed-in account, or "" for guests and offline play. Shown wherever a
## profile has no local display name, so signed-in players are never called "local player".
func account_name() -> String:
	var name: Variant = player.get("username")
	return name if name is String else ""


func has_username_account() -> bool:
	return bool(player.get("has_password", false)) or not account_name().is_empty()


func is_guest_session() -> bool:
	return not player.is_empty() and str(player.get("accountState", "anonymous")) == "anonymous" \
		and not has_username_account()


func account_switch_required(incoming_player_id: String) -> bool:
	if player.is_empty() or incoming_player_id.is_empty():
		return false
	return str(player.get("id", "")) != incoming_player_id


func clear_local_account_cache() -> void:
	if _analytics != null:
		_analytics.suspend()
	## Prevent previous player's private cache from leaking after account switch.
	if _cloud != null:
		_cloud.owners.clear()
		_cloud.busy = false
	_ranked_queue.clear()
	_ranked_receipts.clear()
	_ranked_receipt_payloads.clear()
	_persist_ranked()
	sync_status = ""
	last_sync_unix = 0.0


func _complete_custom_token_login(custom_token: String, epoch: int) -> bool:
	if custom_token.is_empty():
		_update(State.SESSION_EXPIRED, "INVALID_TOKEN")
		return false
	var previous_id: String = str(player.get("id", ""))
	var authenticated: bool = await _auth.sign_in_with_custom_token(custom_token)
	if epoch != _epoch:
		return false
	if not authenticated:
		_update(State.SESSION_EXPIRED, _auth.error_code)
		return false
	# Drop previous local private state before binding the new Firebase session.
	if not previous_id.is_empty():
		clear_local_account_cache()
		player = {}
	return await _finish_authenticated_session(epoch)


func _finish_authenticated_session(epoch: int) -> bool:
	var reply: OnlineHttp.Reply = await _request("/auth/bootstrap", HTTPClient.METHOD_POST, {}, _auth.id_token)
	if epoch != _epoch:
		return false
	if not reply.ok() or not reply.data is Dictionary or not reply.data.get("id") is String:
		_update(State.DEGRADED, reply.code)
		return false
	player = reply.data
	var me: Dictionary = await refresh_account_snapshot()
	if not me.is_empty():
		player = me
	_update(State.ONLINE)
	retry_ranked.call_deferred()
	_register_push_after_sign_in.call_deferred()
	_hydrate_server_authoritative.call_deferred()
	if enabled("FEATURE_CLOUD_SYNC"):
		run_cloud_sync.call_deferred()
	return true


func _hydrate_server_authoritative() -> void:
	if player.is_empty():
		return
	if MonetizationService.has_method("refresh_online_economy"):
		await MonetizationService.refresh_online_economy()


func run_cloud_sync() -> void:
	if sync_status == "pending":
		return # One sync at a time; a second tap while syncing is ignored.
	sync_status = "pending"
	changed.emit()
	var code: String = await sync_cloud()
	sync_status = "completed" if code.is_empty() else code
	if code.is_empty():
		last_sync_unix = Time.get_unix_time_from_system()
	changed.emit()


func sign_out() -> void:
	unregister_push_device()
	NotificationService.on_signed_out()
	_epoch += 1
	_auth.sign_out()
	clear_local_account_cache()
	player = {}
	_update(State.OFFLINE)


func _register_push_after_sign_in() -> void:
	await register_push_device()


## Registers or refreshes this device. push_token empty = lifecycle heartbeat only (the server keeps the stored token).
func register_push_device(push_token: String = "") -> bool:
	if player.is_empty() or state != State.ONLINE:
		return false
	var body: Dictionary = NotificationService.device_body()
	if not push_token.is_empty():
		body["push_token"] = push_token
	var reply: OnlineHttp.Reply = await call_api("/notifications/devices", HTTPClient.METHOD_POST, body)
	return reply.ok()


func register_push_token(push_token: String) -> bool:
	return await register_push_device(push_token)


func unregister_push_device() -> void:
	if player.is_empty() or not configured():
		return
	var device_id: String = NotificationService.installation_id().uri_encode()
	await call_api("/notifications/devices/%s" % device_id, HTTPClient.METHOD_DELETE)


func push_preferences() -> Dictionary:
	var reply: OnlineHttp.Reply = await call_api("/notifications/preferences")
	if reply.ok() and reply.data is Dictionary:
		return reply.data.get("preferences", {}) as Dictionary
	return {}


func update_push_preferences(prefs: Dictionary) -> bool:
	var reply: OnlineHttp.Reply = await call_api("/notifications/preferences", HTTPClient.METHOD_PUT, prefs)
	return reply.ok()


func provider_available(provider: String) -> bool:
	return _auth.identity.supported(provider)


func link(provider: String) -> bool:
	if player.is_empty() or state != State.ONLINE:
		return false
	var epoch: int = _epoch
	var linked: bool = await _auth.link(provider)
	if epoch != _epoch:
		return false
	if not linked:
		_update(state, _auth.error_code)
		return false
	var reply: OnlineHttp.Reply = await call_api("/auth/bootstrap", HTTPClient.METHOD_POST)
	if epoch != _epoch or not reply.ok() or not reply.data is Dictionary:
		return false
	player = reply.data
	changed.emit()
	return true


func firebase_id_token(force_refresh: bool = false) -> String:
	return await _auth.token(force_refresh)


func call_api(path: String, method: HTTPClient.Method = HTTPClient.METHOD_GET,
		payload: Dictionary = {}, authenticated: bool = true) -> OnlineHttp.Reply:
	if authenticated and path == "/players/me" and method == HTTPClient.METHOD_DELETE and _analytics != null:
		_analytics.suspend()
	var rejected := OnlineHttp.Reply.new()
	if not configured() or not path.begins_with("/") or path.begins_with("//"):
		rejected.code = "OFFLINE"
		return rejected
	var epoch: int = _epoch
	var token: String = await _auth.token() if authenticated else ""
	if epoch != _epoch:
		rejected.code = "CANCELLED"
		return rejected
	if authenticated and token.is_empty():
		rejected.code = "AUTH_REQUIRED"
		if not player.is_empty():
			_update(State.SESSION_EXPIRED, rejected.code)
		return rejected
	var reply: OnlineHttp.Reply = await _request(path, method, payload, token)
	if epoch != _epoch:
		rejected.code = "CANCELLED"
		return rejected
	if authenticated and reply.status == 401:
		token = await _auth.token(true)
		if not token.is_empty() and epoch == _epoch:
			reply = await _request(path, method, payload, token)
	if epoch != _epoch:
		rejected.code = "CANCELLED"
		return rejected
	if authenticated:
		if reply.status == 401:
			_update(State.SESSION_EXPIRED, reply.code)
		elif reply.status == 0:
			_update(State.DEGRADED, reply.code)
		elif reply.ok() and not player.is_empty():
			_update(State.ONLINE)
	return reply


func _setup_analytics(rules: GameRules) -> void:
	_analytics = AnalyticsUploader.new()
	add_child(_analytics)
	var games: Array[StringName] = []
	if rules != null and rules.registry != null:
		for definition: MiniGameDefinition in rules.registry.definitions:
			if definition != null:
				games.append(definition.id)
	var platform: String = "android" if OS.has_feature("android") else ("ios" if OS.has_feature("ios") else "desktop")
	_analytics.setup("user://os43g_analytics_" + _base.sha256_text().substr(0, 24) + ".json", platform,
		str(ProjectSettings.get_setting("application/config/version", "")), games, _send_analytics, _analytics_idle)
	AppState.foreground_changed.connect(_analytics.foreground)
	_analytics.foreground(AppState.foreground)
	live_ops_changed.connect(_sync_analytics)
	changed.connect(_sync_analytics)
	_sync_analytics()


func _sync_analytics() -> void:
	var id: String = str(player.get("id", ""))
	var owner: String = (_base + "|" + id).sha256_text() if not id.is_empty() else ""
	_analytics.update_account(owner, enabled(ANALYTICS_FEATURE) and enabled(AUTH_FEATURE))


func _analytics_idle() -> bool:
	var current: Node = get_tree().current_scene
	if current == null or current.scene_file_path.ends_with("bootstrap.tscn"):
		return false
	return current.scene_file_path not in [SceneRouter.GAMEPLAY_PATH, SceneRouter.RANKED_PATH, "res://scenes/tutorial.tscn"]



func _send_analytics(body: Dictionary, permitted: Callable) -> OnlineHttp.Reply:
	var rejected := OnlineHttp.Reply.new()
	rejected.code = "CANCELLED"
	if not permitted.call() or player.is_empty() or not configured() or state not in [State.ONLINE, State.DEGRADED]:
		return rejected
	var epoch: int = _epoch
	var owner: Variant = player.get("id")
	var token: String = await _auth.token()
	if epoch != _epoch or owner != player.get("id") or not permitted.call() or state not in [State.ONLINE, State.DEGRADED]:
		return rejected
	if token.is_empty():
		rejected.status = 401
		rejected.code = "AUTH_REQUIRED"
		return rejected
	var reply: OnlineHttp.Reply = await _request("/analytics/events", HTTPClient.METHOD_POST, body, token)
	if reply.status != 401 or epoch != _epoch or not permitted.call():
		return reply
	token = await _auth.token(true)
	if token.is_empty() or epoch != _epoch or owner != player.get("id") or not permitted.call() \
			or state not in [State.ONLINE, State.DEGRADED]:
		return rejected
	return await _request("/analytics/events", HTTPClient.METHOD_POST, body, token)


func set_analytics_consent(value: bool) -> void:
	if _analytics != null:
		_analytics.set_consent(value)


func analytics_consent() -> bool:
	return _analytics != null and _analytics.queue.consent


func track_analytics(event: String, fields: Dictionary = {}) -> void:
	if _analytics != null:
		_analytics.queue.track(event, fields)


func analytics_diagnostics() -> Dictionary:
	return _analytics.diagnostics() if _analytics != null and OS.is_debug_build() else {}


func _request(path: String, method: HTTPClient.Method, payload: Dictionary,
		token: String = "") -> OnlineHttp.Reply:
	var headers := PackedStringArray(["Accept: application/json"])
	if not token.is_empty():
		headers.append("Authorization: Bearer " + token)
	var body: String = ""
	if method in [HTTPClient.METHOD_POST, HTTPClient.METHOD_PATCH, HTTPClient.METHOD_PUT]:
		headers.append("Content-Type: application/json")
		body = JSON.stringify(payload)
	return await _http.send(_base + PREFIX + path, method, headers, body,
		method == HTTPClient.METHOD_GET)


static func query(parameters: Dictionary) -> String:
	var parts := PackedStringArray()
	for key: Variant in parameters:
		parts.append(str(key).uri_encode() + "=" + str(parameters[key]).uri_encode())
	return "?" + "&".join(parts) if not parts.is_empty() else ""


func _update(next: State, code: String = "") -> void:
	state = next
	last_code = code
	_sync_presence_timer()
	changed.emit()


func _sync_presence_timer() -> void:
	if _presence_timer == null:
		return
	var active: bool = not _presence_paused and enabled("FEATURE_FRIENDS") and not player.is_empty() \
		and state == State.ONLINE
	if active:
		if _presence_timer.is_stopped():
			_presence_timer.start()
			_presence_heartbeat.call_deferred()
	else:
		_presence_timer.stop()


func _presence_heartbeat() -> void:
	if _presence_paused or not enabled("FEATURE_FRIENDS") or player.is_empty() or state != State.ONLINE:
		return
	await call_api("/presence/heartbeat", HTTPClient.METHOD_POST, {"status": "ONLINE"})


static func _setting(environment: String, project: String) -> String:
	var value: String = OS.get_environment(environment).strip_edges()
	return value if not value.is_empty() else str(ProjectSettings.get_setting(project, "")).strip_edges()


func status_key() -> String:
	match state:
		State.CONNECTING: return "OS10_CONNECTING"
		State.AUTHENTICATING: return "OS28_AUTHENTICATING"
		State.ONLINE:
			if sync_status == "pending":
				return "OS28_SYNC_PENDING"
			if is_guest_session():
				return "OS28_GUEST"
			if not player.is_empty():
				return "OS28_AUTHENTICATED"
			return "OS10_ONLINE"
		State.DEGRADED: return "OS28_SERVER_UNAVAILABLE"
		State.SESSION_EXPIRED: return "OS10_SESSION_EXPIRED"
	if not configured():
		return "OS28_NETWORK_UNAVAILABLE"
	return "OS28_SIGNED_OUT"


const RANKED_QUEUE: String = "user://ranked-pending-v1.json"
const MAX_QUEUED_RUNS: int = 8
var _ranked_queue: Array = []
var _ranked_receipts: Dictionary = {}
var _ranked_receipt_payloads: Dictionary = {}
var _uploading: bool


func begin_ranked(ticket: RankedTicket) -> bool:
	if player.is_empty() or ticket == null:
		return false
	var reply: OnlineHttp.Reply = await call_api(
		"/competitive-runs/%s/begin" % ticket.id.uri_encode(),
		HTTPClient.METHOD_POST,
		{"ticket": ticket.proof},
	)
	return reply.ok() and reply.data is Dictionary and str(reply.data.get("status", "")) == "STARTED"


func abandon_ranked(ticket: RankedTicket, reason: String) -> Dictionary:
	if player.is_empty() or ticket == null:
		return {}
	var key: String = "abandon-%s-%s" % [ticket.id, reason]
	var reply: OnlineHttp.Reply = await call_api(
		"/competitive-runs/%s/abandon" % ticket.id.uri_encode(),
		HTTPClient.METHOD_POST,
		{"ticket": ticket.proof, "reason": reason, "idempotency_key": key},
	)
	if reply.ok() and reply.data is Dictionary:
		_ranked_receipts[ticket.id] = str(reply.data.get("status", "ABANDONED"))
		_ranked_receipt_payloads[ticket.id] = reply.data
		changed.emit()
		return reply.data
	return {}


func queue_ranked(ticket: RankedTicket, rounds: Array[Dictionary], score: int, session_ms: int) -> bool:
	if player.is_empty() or _ranked_queue.size() >= MAX_QUEUED_RUNS:
		return false
	var ruleset: int = ticket.ruleset_version if ticket.uses_catalog() else 1
	var entry: Dictionary = {
		"owner": player["id"], "id": ticket.id, "expiry": ticket.expires_at,
		"payload": {"ticket": ticket.proof, "ruleset_version": ruleset, "final_score": score,
			"rounds": rounds.duplicate(true), "session_duration_ms": session_ms,
			"completion_reason": "completed" if ticket.uses_fixed_round_count() else "failed",
			"idempotency_key": Crypto.new().generate_random_bytes(16).hex_encode()},
	}
	_ranked_queue.append(entry)
	if not _persist_ranked():
		_ranked_queue.pop_back()
		return false
	retry_ranked.call_deferred()
	return true


func ranked_status(run_id: String) -> String:
	return str(_ranked_receipts.get(run_id, "PENDING"))


func ranked_receipt(run_id: String) -> Dictionary:
	var payload: Variant = _ranked_receipt_payloads.get(run_id, {})
	return payload if payload is Dictionary else {}


func retry_ranked() -> void:
	if _uploading or player.is_empty():
		return
	_uploading = true
	var epoch: int = _epoch
	var owner: String = player["id"]
	for entry: Variant in _ranked_queue.duplicate():
		if epoch != _epoch:
			break
		if not entry is Dictionary or entry.get("owner") != owner:
			continue
		var id: String = str(entry.get("id", ""))
		if not id.replace("-", "").is_valid_hex_number() or id.length() != 36 or not entry.get("payload") is Dictionary:
			_ranked_queue.erase(entry)
			continue
		var status: String = await _upload_ranked(entry)
		if epoch != _epoch:
			break
		if status == "PENDING":
			break
		_ranked_receipts[id] = status
		if _ranked_receipts.size() > 16:
			var oldest: Variant = _ranked_receipts.keys()[0]
			_ranked_receipts.erase(oldest)
			_ranked_receipt_payloads.erase(oldest)
		_ranked_queue.erase(entry)
	_persist_ranked()
	_uploading = false
	changed.emit()


func _upload_ranked(entry: Dictionary) -> String:
	var path: String = "/competitive-runs/" + String(entry["id"]).uri_encode()
	var saved: Dictionary = entry["payload"]
	var all_rounds: Variant = saved.get("rounds")
	if not all_rounds is Array or all_rounds.size() > RankedTicket.MAX_ROUNDS:
		return "REJECTED"
	var epoch: int = _epoch
	var start: int = 0
	var chunk_index: int = 0
	var previous_digest: String = ""
	while all_rounds.size() - start > 64:
		var rounds: Array = all_rounds.slice(start, start + 64)
		var digest: String = JSON.stringify([previous_digest, chunk_index, rounds]).sha256_text()
		var chunk: OnlineHttp.Reply = await call_api(path + "/evidence", HTTPClient.METHOD_POST, {
			"ticket": saved["ticket"], "index": chunk_index, "previous_digest": previous_digest,
			"digest": digest, "rounds": rounds,
		})
		if epoch != _epoch:
			return "PENDING"
		if not chunk.ok():
			if chunk.code == "TICKET_USED":
				return await _ranked_receipt(path, String(entry["id"]))
			return _ranked_failure(chunk)
		previous_digest = digest
		start += 64
		chunk_index += 1
	var payload: Dictionary = saved.duplicate()
	payload["rounds"] = all_rounds.slice(start)
	var reply: OnlineHttp.Reply = await call_api(path + "/submit", HTTPClient.METHOD_POST, payload)
	if epoch != _epoch:
		return "PENDING"
	if not reply.ok():
		return _ranked_failure(reply)
	if reply.data is Dictionary:
		_ranked_receipt_payloads[String(entry["id"])] = reply.data
		return _receipt_value(reply.data)
	return "REJECTED"


func _ranked_receipt(path: String, run_id: String = "") -> String:
	var reply: OnlineHttp.Reply = await call_api(path + "/status")
	if reply.ok() and reply.data is Dictionary:
		var id: String = run_id if not run_id.is_empty() else str(reply.data.get("run_id", ""))
		if not id.is_empty():
			_ranked_receipt_payloads[id] = reply.data
		return _receipt_value(reply.data)
	return _ranked_failure(reply)


static func _receipt_value(data: Dictionary) -> String:
	var value: String = str(data.get("status", ""))
	return value if value in ["ACCEPTED", "REJECTED", "PENDING", "REVIEW_REQUIRED", "ABANDONED", "EXPIRED"] else "REJECTED"


static func _ranked_failure(reply: OnlineHttp.Reply) -> String:
	return "PENDING" if reply.status in [0, 401, 429, 500, 502, 503, 504] else "REJECTED"


func _persist_ranked() -> bool:
	if _ranked_queue.is_empty():
		if FileAccess.file_exists(RANKED_QUEUE):
			return DirAccess.remove_absolute(RANKED_QUEUE) == OK
		return true
	var temporary: String = RANKED_QUEUE + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(_ranked_queue))
	file.flush()
	var error: Error = file.get_error()
	file.close()
	if error != OK:
		return false
	return DirAccess.rename_absolute(temporary, RANKED_QUEUE) == OK


func _load_ranked() -> void:
	if not FileAccess.file_exists(RANKED_QUEUE) or FileAccess.get_file_as_bytes(RANKED_QUEUE).size() > 4_000_000:
		return
	var decoded: Variant = JSON.parse_string(FileAccess.get_file_as_string(RANKED_QUEUE))
	if decoded is Array and decoded.size() <= MAX_QUEUED_RUNS:
		_ranked_queue = decoded


var _cloud: OnlineCloudProjection


func sync_cloud() -> String:
	if not enabled("FEATURE_CLOUD_SYNC") or player.is_empty():
		return "FEATURE_DISABLED"
	if _cloud == null:
		_cloud = OnlineCloudProjection.new()
	var epoch: int = _epoch
	return await _cloud.sync(player["id"], func() -> bool: return epoch == _epoch)


func apply_cloud_preferences() -> bool:
	return _cloud != null and not player.is_empty() and _cloud.apply_preferences(player["id"])
