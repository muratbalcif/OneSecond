extends RefCounted

## OS-40 notifications (client): deep-link allowlist, headless disabled provider, permission prompt gating,
## installation id, guest preferences + validation, registration body without tokens, local reminders default off,
## inbox day sections, EN/TR texts (spec wording) and the Android bridge manifest (no exact alarms / FSI / FGS).

const SPEC_EN: Dictionary = {
	"NOTIF_PERMISSION_TITLE": "Stay in the Game",
	"NOTIF_PERMISSION_BODY": "Get daily challenges, duel invitations, rewards, and important game updates.",
	"NOTIF_PERMISSION_ENABLE": "Enable Notifications",
	"NOTIF_PERMISSION_LATER": "Maybe Later",
}
const SPEC_TR: Dictionary = {
	"NOTIF_PERMISSION_TITLE": "Oyundan Kopma",
	"NOTIF_PERMISSION_BODY": "Günlük görevlerden, düello davetlerinden, ödüllerden ve önemli oyun gelişmelerinden haberdar ol.",
	"NOTIF_PERMISSION_ENABLE": "Bildirimleri Aç",
	"NOTIF_PERMISSION_LATER": "Daha Sonra",
}
const TYPES: Array[String] = [
	"FRIEND_REQUEST_RECEIVED", "FRIEND_REQUEST_ACCEPTED", "DUEL_INVITE_RECEIVED", "DUEL_INVITE_ACCEPTED",
	"DUEL_OPPONENT_COMPLETED", "DUEL_RESULT_READY", "DUEL_EXPIRING", "DAILY_CHALLENGE_AVAILABLE", "DAILY_CHALLENGE_INCOMPLETE",
	"WEEKLY_CHALLENGE_AVAILABLE", "WEEKLY_CHALLENGE_EXPIRING", "DAILY_REWARD_AVAILABLE", "REWARD_CLAIM_AVAILABLE",
	"SEASON_REWARD_AVAILABLE", "SEASON_STARTED", "SEASON_ENDING", "RANK_PROMOTION", "ACHIEVEMENT_UNLOCKED",
	"PERSONAL_RECORD_BROKEN", "RETENTION_DAY_2", "RETENTION_DAY_5", "RETENTION_DAY_10", "RETENTION_DAY_30",
]
const AAR: String = "res://addons/onesecond_ads/bin/onesecond-monetization-release.aar"

var _check: Callable


## Inbox server double behind the screen's `inbox` seam: filters, pages (2 per page), read and delete like the API.
class FakeInbox extends RefCounted:
	signal unread_count_changed(count: int)
	var unread_count: int = 0
	var rows: Array[Dictionary] = []
	var page_size: int = 20
	var fail: int = -1
	var fetches: Array[Array] = []
	var opened: Array[String] = []
	var links: Array[Dictionary] = []
	var gate: Signal

	static func samples(locale: String) -> Array[Dictionary]:
		var tr_text: bool = locale == "tr"
		var out: Array[Dictionary] = []
		for row: Array in [
			["duels", "DUEL_RESULT_READY", "DUEL_RESULT", "Düello sonucun hazır!", "Your duel result is ready!", 5, false],
			["challenges", "DAILY_CHALLENGE_AVAILABLE", "DAILY_CHALLENGE", "Yeni günlük görev seni bekliyor!", "A new daily challenge is waiting!", 18, false],
			["social", "FRIEND_REQUEST_RECEIVED", "FRIEND_REQUESTS", "Yeni arkadaşlık isteği!", "New friend request!", 34, true],
			["seasons", "SEASON_STARTED", "SEASON_OVERVIEW", "Yeni sezon başladı!", "A new season has started!", 1500, true],
			["announcements", "SUPPORT_MESSAGE", "NOTIFICATION_CENTER", "Reflex Rush ekibinden bir mesaj.", "A message from the Reflex Rush team.", 4400, false],
		]:
			out.append({"id": "n%d" % out.size(), "category": row[0], "type": row[1], "destination": row[2], "title": "Reflex Rush",
				"body": row[3] if tr_text else row[4], "read": row[6], "entity_id": "d-1" if row[2] == "DUEL_RESULT" else "",
				"created_at": Time.get_datetime_string_from_unix_time(int(Time.get_unix_time_from_system()) - int(row[5]) * 60) + ".000Z"})
		return out

	func fetch_page(cursor: String = "", category: String = "", unread_only: bool = false) -> OnlineHttp.Reply:
		fetches.append([cursor, category, unread_only])
		if not gate.is_null():
			await gate
		var reply := OnlineHttp.Reply.new()
		if fail >= 0:
			reply.status = fail
			return reply
		var hits: Array = rows.filter(func(row: Dictionary) -> bool:
			return (category.is_empty() or row["category"] == category) and not (unread_only and row["read"]))
		var from: int = int(cursor)
		reply.status = 200
		reply.code = ""
		reply.data = {"items": hits.slice(from, from + page_size).map(func(row: Dictionary) -> Dictionary: return row.duplicate()),
			"next_cursor": str(from + page_size) if hits.size() > from + page_size else null}
		return reply

	func refresh_unread() -> void:
		unread_count = rows.filter(func(row: Dictionary) -> bool: return not row["read"]).size()
		unread_count_changed.emit(unread_count)

	func mark_all_read(category: String = "") -> bool:
		if fail >= 0:
			return false
		for row: Dictionary in rows:
			if category.is_empty() or row["category"] == category:
				row["read"] = true
		return true

	func mark_opened(id: String) -> bool:
		opened.append(id)
		return true

	func delete_notification(id: String) -> bool:
		if fail >= 0:
			return false
		rows = rows.filter(func(row: Dictionary) -> bool: return row["id"] != id)
		return true

	func open_link(link: Dictionary) -> void:
		links.append(link)


func run(runner: Node, check: Callable, _directory: String) -> void:
	_check = check
	_deep_links()
	_provider_and_prompt()
	_installation_and_body()
	_preferences()
	_sections()
	_translations()
	_android_manifest()
	await _center(runner)


func _deep_links() -> void:
	var ok: Dictionary = DeepLinkRouter.parse({"version": "1", "notification_id": "a-1", "type": "DUEL_RESULT_READY",
		"destination": "DUEL_RESULT", "entity_id": "0f6c1a2b-1111-4222-8333-444455556666"})
	_check.call(ok["destination"] == "DUEL_RESULT" and ok["entity_id"] == "0f6c1a2b-1111-4222-8333-444455556666",
		"allowlisted destination + entity id pass through")
	var unknown: Dictionary = DeepLinkRouter.parse({"version": "1", "destination": "ADMIN_PANEL", "entity_id": "x"})
	var old: Dictionary = DeepLinkRouter.parse({"version": "0", "destination": "HOME"})
	var hostile: Dictionary = DeepLinkRouter.parse({"version": "1", "destination": "DUEL_RESULT", "entity_id": "../../etc?x=1"})
	_check.call(unknown["destination"] == "NOTIFICATION_CENTER" and unknown["entity_id"] == "" \
		and old["destination"] == "NOTIFICATION_CENTER" and hostile["entity_id"] == "",
		"unknown destinations, other payload versions and unsafe ids fall back to the Notification Center")
	_check.call(DeepLinkRouter.DESTINATIONS.size() == 14 and "SUPPORT_TICKET" in DeepLinkRouter.DESTINATIONS and "res://scenes/gameplay.tscn" in DeepLinkRouter.BLOCKING_SCENES \
		and "res://scenes/ranked.tscn" in DeepLinkRouter.BLOCKING_SCENES, "14 allowlisted destinations (OS-45 support ticket included); runs are never interrupted")


func _provider_and_prompt() -> void:
	var service: Node = NotificationService
	_check.call(not service.provider.supported() and service.permission == "unsupported",
		"headless/desktop uses the disabled provider (no OS permission calls)")
	_check.call(not service.should_prompt(&"games") and not service.should_prompt(&"daily"),
		"explainer is never shown where notifications are unsupported")
	var probe := NotificationProvider.new()
	var statuses: Array[String] = []
	probe.permission_result.connect(func(s: String) -> void: statuses.append(s))
	probe.request_permission()
	_check.call(statuses == ["unsupported"], "disabled provider answers permission requests without an OS dialog")
	var zone: String = probe.timezone_id()
	_check.call(zone == "UTC" or zone.begins_with("Etc/GMT"), "timezone fallback is a valid IANA id (%s)" % zone)


func _installation_and_body() -> void:
	var first: String = NotificationService.installation_id()
	var uuid := RegEx.create_from_string("^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$")
	_check.call(uuid.search(first) != null and NotificationService.installation_id() == first,
		"stable random installation id (UUID v4), not the hardware id")
	var body: Dictionary = NotificationService.device_body()
	_check.call(body["installation_id"] == first and not body.has("push_token") and body.has("timezone") \
		and body.has("locale") and body.has("permission"), "registration body carries metadata, never a token by default")


func _preferences() -> void:
	var prefs: Dictionary = NotificationService.preferences()
	_check.call(prefs["enabled"] and prefs["reminders"] and not prefs["announcements"] and prefs["quiet_hours_start"] == "22:00",
		"defaults: on, promotional opt-in off, quiet hours 22:00–09:00")
	_check.call(not await NotificationService.set_preference("social", "yes") \
		and not await NotificationService.set_preference("quiet_hours_start", "25:61") \
		and not await NotificationService.set_preference("player_id", "x"), "invalid preference values are rejected")
	var before: bool = bool(NotificationService.preferences()["duels"])
	var changed: Array[Dictionary] = []
	var listener := func(p: Dictionary) -> void: changed.append(p)
	NotificationService.preferences_changed.connect(listener)
	await NotificationService.set_preference("duels", not before)
	var stored: bool = bool(NotificationService.preferences()["duels"])
	await NotificationService.set_preference("duels", before)
	NotificationService.preferences_changed.disconnect(listener)
	_check.call(stored == (not before) and changed.size() == 2, "guest preferences persist locally and emit preferences_changed")
	_check.call(not NotificationService.local_reminders_enabled(), "local reminders are off by default (flag false, no permission)")


func _sections() -> void:
	var screen: GDScript = load("res://ui/notifications/notification_center_screen.gd")
	var now: int = int(Time.get_unix_time_from_system())
	var stamp := func(seconds_ago: int) -> String: return Time.get_datetime_string_from_unix_time(now - seconds_ago) + "Z"
	_check.call(screen.call("section_for", stamp.call(60), now) == "NOTIF_TODAY" \
		and screen.call("section_for", stamp.call(3 * 86400), now) == "NOTIF_EARLIER",
		"inbox groups items into Today / Yesterday / Earlier")


func _translations() -> void:
	var missing: Array[String] = []
	for locale: String in ["en", "tr"]:
		TranslationServer.set_locale(locale)
		var spec: Dictionary = SPEC_EN if locale == "en" else SPEC_TR
		for key: String in spec:
			if TranslationServer.translate(key) != spec[key]:
				missing.append("%s:%s" % [locale, key])
		for type: String in TYPES:
			if TranslationServer.translate("NOTIF_" + type) == "NOTIF_" + type:
				missing.append("%s:NOTIF_%s" % [locale, type])
		for key: String in ["NOTIF_CENTER_TITLE", "NOTIF_EMPTY", "NOTIF_OFFLINE", "NOTIF_RETRY", "NOTIF_QUIET_HOURS",
				"NOTIF_PERMISSION_DENIED_HINT", "NOTIF_CATEGORY_ANNOUNCEMENTS", "NOTIF_MARK_ALL_READ"]:
			if TranslationServer.translate(key) == key:
				missing.append("%s:%s" % [locale, key])
	TranslationServer.set_locale("en")
	_check.call(missing.is_empty(), "permission explainer uses the spec wording; catalog + inbox strings exist in EN and TR (%s)" % ", ".join(missing))


func _android_manifest() -> void:
	var zip := ZIPReader.new()
	if zip.open(AAR) != OK:
		_check.call(false, "bridge AAR is present")
		return
	var manifest: String = zip.read_file("AndroidManifest.xml").get_string_from_utf8()
	var classes: PackedByteArray = zip.read_file("classes.jar")
	zip.close()
	_check.call("android.permission.POST_NOTIFICATIONS" in manifest and "com.google.firebase.MESSAGING_EVENT" in manifest \
		and "OneSecondNotificationsPlugin" in manifest and "firebase_messaging_auto_init_enabled" in manifest,
		"bridge declares POST_NOTIFICATIONS, the FCM service, the Godot plugin and opt-in auto-init")
	_check.call(not "USE_FULL_SCREEN_INTENT" in manifest and not "SCHEDULE_EXACT_ALARM" in manifest \
		and not "USE_EXACT_ALARM" in manifest and not "FOREGROUND_SERVICE" in manifest,
		"no full-screen intents, exact alarms or foreground services")
	_check.call(classes.size() > 0, "bridge classes are packaged")


signal _release


func _center(runner: Node) -> void:
	var saved_features: Dictionary = OnlineService.features.duplicate()
	var saved_player: Dictionary = OnlineService.player
	OnlineService.features["FEATURE_NOTIFICATION_INBOX"] = true
	OnlineService.player = {"id": "me"}
	var tree: SceneTree = runner.get_tree()
	var view := SubViewport.new()
	view.size = Vector2i(1080, 2337)
	runner.add_child(view)
	var inbox := FakeInbox.new()
	inbox.rows = FakeInbox.samples("en")
	var screen: Control = await _open_center(view, inbox)
	_check.call(_ids(screen) == ["n0", "n1", "n2", "n3", "n4"] and (screen.get("_count") as Label).text == "3 unread"
		and _has(screen, "Notification_n0", "UnreadDot") and not _has(screen, "Notification_n2", "UnreadDot"),
		"inbox lists every item, the header shows the unread count and only unread cards carry a dot")
	var chips: Dictionary = screen.get("_chips")
	_check.call(chips.size() == 9, "all eight server categories plus All are offered")
	(chips["duels"] as Button).pressed.emit()
	await tree.process_frame
	_check.call(_ids(screen) == ["n0"] and inbox.fetches[-1] == ["", "duels", false]
		and (chips["duels"] as Button).button_pressed and not (chips[""] as Button).button_pressed, "a chip filters by its category")
	(chips["rewards"] as Button).pressed.emit()
	await tree.process_frame
	_check.call(_ids(screen).is_empty() and screen.find_child("State_Empty", true, false) != null, "a category without items shows the empty state")
	(chips[""] as Button).pressed.emit()
	(screen.find_child("UnreadOnly", true, false) as GradientCard).pressed.emit()
	await tree.process_frame
	_check.call(_ids(screen) == ["n0", "n1", "n4"] and inbox.fetches[-1] == ["", "", true], "Unread only hides read items")
	inbox.fail = 0
	(screen.find_child("MarkAllRead", true, false) as GradientCard).pressed.emit()
	await tree.process_frame
	_check.call(_ids(screen).size() == 3 and (screen.get("_status") as Label).visible, "a failed Mark all keeps the list and says so")
	inbox.fail = -1
	(screen.find_child("MarkAllRead", true, false) as GradientCard).pressed.emit()
	await tree.process_frame
	await tree.process_frame
	_check.call(_ids(screen).is_empty() and not (screen.get("_count") as Label).visible
		and not (screen.get("_status") as Label).visible, "Mark all empties the unread list and the header count")
	screen.free()

	inbox = FakeInbox.new()
	inbox.rows = FakeInbox.samples("en")
	inbox.page_size = 2
	screen = await _open_center(view, inbox)
	_check.call(_ids(screen) == ["n0", "n1"], "first page")
	inbox.fail = 0
	(screen.find_child("LoadMore", true, false) as Button).pressed.emit()
	await tree.process_frame
	_check.call(_ids(screen) == ["n0", "n1"] and (screen.find_child("LoadMore", true, false) as Button).text == "NOTIF_RETRY",
		"a failed next page keeps the loaded items and offers a retry")
	inbox.fail = -1
	for page: int in 2:
		(screen.find_child("LoadMore", true, false) as Button).pressed.emit()
		await tree.process_frame
	_check.call(_ids(screen) == ["n0", "n1", "n2", "n3", "n4"] and screen.find_child("LoadMore", true, false) == null,
		"pages append without duplicates until the cursor ends")
	(screen.find_child("Notification_n0", true, false) as GradientCard).pressed.emit()
	_check.call(inbox.opened == ["n0"] and inbox.links.size() == 1 and inbox.links[0]["destination"] == "DUEL_RESULT"
		and inbox.links[0]["entity_id"] == "d-1", "a card marks itself opened and follows its deep link")
	(screen.find_child("Notification_n4", true, false) as GradientCard).pressed.emit()
	_check.call(inbox.links.size() == 1 and not _has(screen, "Notification_n4", "UnreadDot"), "a message without a destination is only marked read")
	(screen.find_child("Notification_n1", true, false).find_child("Delete", true, false) as Button).pressed.emit()
	await tree.process_frame
	_check.call(_ids(screen) == ["n0", "n2", "n3", "n4"], "the bin deletes one item")
	# A filter change while a page is loading must not leave the list on its skeleton.
	inbox.gate = _release
	(screen.get("_chips")["duels"] as Button).pressed.emit()
	(screen.get("_chips")["social"] as Button).pressed.emit()
	inbox.gate = Signal()
	_release.emit()
	await tree.process_frame
	_check.call(_ids(screen) == ["n2"], "changing the filter during a load shows the newest filter %s" % [_ids(screen)])
	screen.free()

	for failure: Array in [[0, "State_Offline"], [500, "State_LoadError"]]:
		inbox = FakeInbox.new()
		inbox.rows = FakeInbox.samples("en")
		inbox.fail = failure[0]
		screen = await _open_center(view, inbox)
		var shown: bool = screen.find_child(failure[1], true, false) != null
		inbox.fail = -1
		(screen.find_child("StateAction", true, false) as Button).pressed.emit()
		await tree.process_frame
		_check.call(shown and _ids(screen).size() == 5, "%s is designed and Retry recovers" % failure[1])
		screen.free()

	var spill: Array[String] = []
	for language: String in ["en", "tr"]:
		TranslationServer.set_locale(language)
		for logical: Vector2i in [Vector2i(360, 640), Vector2i(390, 844), Vector2i(430, 932), Vector2i(768, 1024)]:
			view.size = Vector2i(1080, roundi(1080.0 * logical.y / logical.x))
			inbox = FakeInbox.new()
			inbox.rows = FakeInbox.samples(language)
			screen = await _open_center(view, inbox)
			for node_name: String in ["Toolbar", "NotificationList", "Notification_n1"]:
				var rect: Rect2 = (screen.find_child(node_name, true, false) as Control).get_global_rect()
				if rect.position.x < 0.0 or rect.end.x > 1081.0:
					spill.append("%s %s %s" % [language, logical, node_name])
			screen.free()
	TranslationServer.set_locale("en")
	_check.call(spill.is_empty(), "Notification Center fits EN/TR from 360x640 to tablet %s" % [spill])
	view.queue_free()
	OnlineService.features = saved_features
	OnlineService.player = saved_player


func _open_center(view: Node, inbox: FakeInbox) -> Control:
	var screen := (load("res://scenes/notification_center.tscn") as PackedScene).instantiate() as Control
	screen.set("inbox", inbox)
	view.add_child(screen)
	for frame: int in 3:
		await view.get_tree().process_frame
	return screen


func _ids(screen: Node) -> Array:
	return screen.find_child("NotificationList", true, false).get_children().filter(func(node: Node) -> bool:
		return node.name.begins_with("Notification_")).map(func(node: Node) -> String: return str(node.name).trim_prefix("Notification_"))


func _has(screen: Node, card: String, child: String) -> bool:
	return screen.find_child(card, true, false).find_child(child, true, false) != null
