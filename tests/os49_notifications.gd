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


func run(_runner: Node, check: Callable, _directory: String) -> void:
	_check = check
	_deep_links()
	_provider_and_prompt()
	_installation_and_body()
	_preferences()
	_sections()
	_translations()
	_android_manifest()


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
