extends Node

## Native share + deep-link helpers (OS-25). Never embeds tokens or secrets.

const DEEP_LINK_HOST := "https://mzgstudio.com"
const APP_SCHEME := "reflexrush"


func _ready() -> void:
	# Cold-start deep links only — never auto-accept friends/purchases.
	# Skip under headless/CI so SceneRouter navigation cannot hang smoke quit.
	if DisplayServer.get_name() == "headless" or OS.has_feature("editor"):
		return
	var args := OS.get_cmdline_user_args()
	for arg in args:
		if typeof(arg) == TYPE_STRING and (str(arg).begins_with(APP_SCHEME) or str(arg).begins_with(DEEP_LINK_HOST)):
			navigate_deep_link.call_deferred(str(arg))
			break


func share_text(text: String, subject: String = "") -> bool:
	if text.strip_edges().is_empty():
		return false
	if OS.has_feature("android"):
		return _android_share(text, subject)
	if OS.has_feature("ios"):
		return _ios_share(text, subject)
	DisplayServer.clipboard_set(text)
	return true


func share_username(username: String) -> bool:
	return share_text(tr("OS25_SHARE_FRIEND") % username, tr("OS25_SHARE_SUBJECT_FRIEND"))


func share_record(score: int, mode_key: String) -> bool:
	return share_text(tr("OS25_SHARE_RECORD") % [score, tr(mode_key)], tr("OS25_SHARE_SUBJECT_RECORD"))


func share_league_promotion(league_key: String) -> bool:
	return share_text(tr("OS25_SHARE_LEAGUE") % tr(league_key), tr("OS25_SHARE_SUBJECT_LEAGUE"))


func share_daily_result(score: int) -> bool:
	return share_text(tr("OS25_SHARE_DAILY") % score, tr("OS25_SHARE_SUBJECT_DAILY"))


func share_duel_result(won: bool, score: int) -> bool:
	var key := "OS25_SHARE_DUEL_WIN" if won else "OS25_SHARE_DUEL_LOSS"
	return share_text(tr(key) % score, tr("OS25_SHARE_SUBJECT_DUEL"))


func share_season_result(season_title_key: String, league_key: String, rp: int) -> bool:
	return share_text(tr("OS25_SHARE_SEASON") % [tr(season_title_key), tr(league_key), rp],
		tr("OS25_SHARE_SUBJECT_SEASON"))


func share_invite() -> bool:
	return share_text(tr("OS25_SHARE_INVITE") % invite_url(), tr("OS25_SHARE_SUBJECT_INVITE"))


func invite_url(friend_code: String = "") -> String:
	if friend_code.is_empty():
		return "%s/app/reflex-rush" % DEEP_LINK_HOST
	return "%s/app/reflex-rush/friend/%s" % [DEEP_LINK_HOST, friend_code.uri_encode()]


func duel_url(duel_id: String) -> String:
	return "%s/app/reflex-rush/duel/%s" % [DEEP_LINK_HOST, duel_id.uri_encode()]


func daily_url(challenge_id: String = "") -> String:
	if challenge_id.is_empty():
		return "%s/app/reflex-rush/daily" % DEEP_LINK_HOST
	return "%s/app/reflex-rush/daily/%s" % [DEEP_LINK_HOST, challenge_id.uri_encode()]


func season_url(season_id: String = "") -> String:
	if season_id.is_empty():
		return "%s/app/reflex-rush/seasons" % DEEP_LINK_HOST
	return "%s/app/reflex-rush/seasons/%s" % [DEEP_LINK_HOST, season_id.uri_encode()]


func profile_url(public_code: String) -> String:
	return "%s/app/reflex-rush/player/%s" % [DEEP_LINK_HOST, public_code.uri_encode()]


## Parse https://mzgstudio.com/app/reflex-rush/... or reflexrush://...
func parse_deep_link(url: String) -> Dictionary:
	var cleaned := url.strip_edges()
	if cleaned.is_empty():
		return {}
	var path := cleaned
	if cleaned.begins_with(APP_SCHEME + "://"):
		path = cleaned.substr(APP_SCHEME.length() + 3)
	elif cleaned.begins_with(DEEP_LINK_HOST + "/app/reflex-rush"):
		path = cleaned.substr((DEEP_LINK_HOST + "/app/reflex-rush").length())
		if path.begins_with("/"):
			path = path.substr(1)
	else:
		return {}
	var parts: PackedStringArray = path.split("/", false)
	if parts.is_empty():
		return { "type": "home" }
	match parts[0]:
		"friend":
			if parts.size() < 2 or not _safe_code(parts[1]):
				return {}
			return { "type": "friend", "code": parts[1].to_upper() }
		"duel":
			if parts.size() < 2 or not _safe_uuid(parts[1]):
				return {}
			return { "type": "duel", "id": parts[1].to_lower() }
		"daily":
			return { "type": "daily", "challenge_id": parts[1] if parts.size() > 1 else "" }
		"seasons", "season":
			return { "type": "season", "id": parts[1] if parts.size() > 1 and _safe_uuid(parts[1]) else "" }
		"player":
			if parts.size() < 2 or not _safe_code(parts[1]):
				return {}
			return { "type": "profile", "code": parts[1].to_upper() }
	return {}


func navigate_deep_link(url: String) -> bool:
	var parsed: Dictionary = parse_deep_link(url)
	if parsed.is_empty():
		return false
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return false
	var router: Node = tree.root.get_node_or_null("SceneRouter")
	var online: Node = tree.root.get_node_or_null("OnlineService")
	if router == null:
		return false
	# Never auto-accept friends/purchases from links — only navigate.
	match str(parsed.get("type", "")):
		"friend":
			router.call("friends_dashboard")
			return true
		"duel":
			if online != null and online.call("enabled", "FEATURE_DUELS"):
				router.call("duel_result", str(parsed.get("id", "")))
				return true
		"daily":
			if online != null and online.call("enabled", "FEATURE_ONLINE_DAILY_CHALLENGES"):
				router.call("daily_dashboard")
				return true
		"season":
			if online != null and online.call("enabled", "FEATURE_SEASONS"):
				router.call("season_dashboard")
				return true
		"profile":
			router.call("friends_dashboard")
			return true
		"home":
			router.call("competition")
			return true
	return false


func _safe_code(value: String) -> bool:
	# Friend / public codes are OS-XXXXXX (Crockford alphabet, length 9).
	var upper := value.to_upper()
	if not upper.begins_with("OS-") or upper.length() != 9:
		return false
	for i in range(3, 9):
		var ch := upper[i]
		if not ((ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9")):
			return false
	return true


func _safe_uuid(value: String) -> bool:
	if value.length() != 36:
		return false
	for i in range(value.length()):
		var ch := value[i].to_lower()
		if i in [8, 13, 18, 23]:
			if ch != "-":
				return false
		elif not ((ch >= "a" and ch <= "f") or (ch >= "0" and ch <= "9")):
			return false
	return true


func _android_share(text: String, subject: String) -> bool:
	var plugin := Engine.get_singleton("OneSecondMonetization")
	if plugin != null and plugin.has_method("shareText"):
		plugin.call("shareText", text, subject)
		return true
	# Intent fallback via Godot OS (clipboard if plugin unavailable).
	DisplayServer.clipboard_set(text)
	return true


func _ios_share(text: String, subject: String) -> bool:
	var plugin := Engine.get_singleton("OneSecondMonetization")
	if plugin != null and plugin.has_method("shareText"):
		plugin.call("shareText", text, subject)
		return true
	DisplayServer.clipboard_set(text)
	return true
