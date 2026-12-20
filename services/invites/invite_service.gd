extends Node
## OS-51 invite a friend. The inviter shares both store links and their code. On Android, Play's Install Referrer
## hands the code to the app, which redeems it once a session exists. The App Store has no equivalent, so it is typed.
## SC is granted only by the server (100 inviter / 300 invitee); the app just refreshes the wallet.

signal redeemed(reward_sc: int)

const SINGLETON: String = "OneSecondInvites"
const STATE_PATH: String = "user://invite.cfg"
const REFERRER_KEY: String = "invite"
## Server answers that make a code permanently unusable for this account; anything else is retried later.
const FINAL_ERRORS: Array[String] = ["INVALID_CODE", "OWN_CODE", "TOO_LATE", "CODE_NOT_FOUND", "MUTUAL_INVITE",
	"ALREADY_REDEEMED"]

var pending_code: String
var _referrer_checked: bool
var _redeeming: bool


func _ready() -> void:
	var state := ConfigFile.new()
	if state.load(STATE_PATH) == OK:
		pending_code = str(state.get_value("invite", "pending_code", ""))
		_referrer_checked = bool(state.get_value("invite", "referrer_checked", false))
	OnlineService.changed.connect(_try_pending.bind(false))
	if not _referrer_checked and Engine.has_singleton(SINGLETON):
		var plugin: Object = Engine.get_singleton(SINGLETON)
		plugin.connect("install_referrer", _on_install_referrer)
		plugin.call("readInstallReferrer")


static func code_from_referrer(referrer: String) -> String:
	for pair: String in referrer.split("&", false):
		var parts: PackedStringArray = pair.split("=", true, 1)
		if parts.size() == 2 and parts[0] == REFERRER_KEY:
			return normalize(parts[1].uri_decode())
	return ""


## The server stores "OS-K7M2QX"; players only see and type the 6 characters. Either spelling becomes the stored one.
static func normalize(raw: String) -> String:
	var found: RegExMatch = RegEx.create_from_string("^(?:OS[\\s-]?)?([A-HJ-NP-Z2-9]{6})$").search(raw.strip_edges().to_upper())
	return "OS-" + found.get_string(1) if found != null else ""


static func short_code(code: String) -> String:
	return code.trim_prefix("OS-")


static func invite_link(code: String) -> String:
	var store: String = str(ProjectSettings.get_setting("application/config/android_store_url", ""))
	return "%s&referrer=%s" % [store, ("%s=%s" % [REFERRER_KEY, code]).uri_encode()] if not store.is_empty() else ""


func share(code: String) -> bool:
	return ShareService.share_text(share_message(code), tr("OS51_SHARE_SUBJECT"))


## Without a code (no session) the message still carries both store links.
func share_message(code: String) -> String:
	var ios: String = str(ProjectSettings.get_setting("application/config/ios_store_url", ""))
	if code.is_empty():
		return tr("OS51_SHARE_TEXT_NO_CODE") % [ios, str(ProjectSettings.get_setting("application/config/android_store_url", ""))]
	return tr("OS51_SHARE_TEXT") % [short_code(code), ios, invite_link(code)]


## Returns the server reply; on success the wallet is refreshed and `redeemed` fires.
func redeem(code: String) -> OnlineHttp.Reply:
	var reply: OnlineHttp.Reply = await SupportClient._call("/referrals/redeem", HTTPClient.METHOD_POST, {"code": code})
	if reply.ok():
		_save("")
		MonetizationService.refresh_online_economy()
		redeemed.emit(int(reply.data.get("reward_sc", 0)) if reply.data is Dictionary else 0)
	elif reply.code in FINAL_ERRORS and code == pending_code:
		_save("")
	return reply


func _on_install_referrer(referrer: String) -> void:
	_referrer_checked = true
	_save(code_from_referrer(referrer))
	_try_pending(true)


## A fresh install starts the guest session itself (once); later attempts wait for an existing session so a
## failing sign-in cannot loop through OnlineService.changed.
func _try_pending(start_session: bool = false) -> void:
	if pending_code.is_empty() or _redeeming or (not start_session and OnlineService.player.is_empty()):
		return
	_redeeming = true
	await redeem(pending_code)
	_redeeming = false


func _save(code: String) -> void:
	pending_code = code
	var state := ConfigFile.new()
	state.set_value("invite", "pending_code", pending_code)
	state.set_value("invite", "referrer_checked", _referrer_checked)
	state.save(STATE_PATH)
