class_name InvitePage
extends RefCounted

const T = preload("res://ui/design_system/arena_premium_theme.gd")

## OS-51 "Invite a Friend" settings page: the player's code, share/copy, invite stats and (for new players) a
## field to enter a friend's code. Rewards come from the server only.


static func build(screen: SettingsScreen) -> void:
	if not SupportClient.available():
		screen._info("OS32_ONLINE_UNAVAILABLE").name = "InviteUnavailable"
		return
	var loading := screen._info("OS45_LOADING")
	var generation: int = screen._generation
	var reply: OnlineHttp.Reply = await SupportClient._call("/referrals/me")
	if generation != screen._generation or screen.page != &"invite":
		return
	loading.queue_free()
	if not reply.ok() or not reply.data is Dictionary:
		screen._info("OS45_ERR_UNAVAILABLE", T.DANGER).name = "InviteError"
		screen._secondary("OS45_RETRY", screen._open.bind(&"invite"))
		return
	var me: Dictionary = reply.data
	var code: String = str(me.get("code", ""))
	var explain := screen._info("")
	explain.text = screen.tr("OS51_EXPLAIN") % [int(me.get("inviter_reward_sc", 100)), int(me.get("invitee_reward_sc", 300))]

	var code_label := T.label(screen, "", 30, T.CYAN)
	code_label.name = "InviteCode"
	code_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	code_label.text = code
	code_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	screen._body.add_child(code_label)
	screen._primary("OS51_SHARE", func() -> void: InviteService.share(code))
	var status := screen._status_label()
	screen._secondary("OS51_COPY_CODE", func() -> void:
		DisplayServer.clipboard_set(code)
		status.text = screen.tr("OS51_COPIED"))

	var stats := screen._info("")
	stats.name = "InviteStats"
	stats.text = screen.tr("OS51_STATS") % [int(me.get("invited", 0)), int(me.get("earned_sc", 0))]

	if not bool(me.get("can_redeem", false)):
		return
	var field_box := AuthWidgets.labeled_field(screen._body, "OS51_HAVE_CODE", "OS51_CODE_HINT", 16, &"profile")
	var field := field_box["field"] as LineEdit
	field.name = "InviteCodeField"
	var feedback := screen._info("")
	var redeem := screen._secondary("OS51_REDEEM", func() -> void: pass)
	redeem.pressed.connect(func() -> void:
		var entered: String = InviteService.normalize(field.text)
		if entered.is_empty():
			feedback.text = screen.tr("OS51_ERR_INVALID_CODE")
			return
		redeem.disabled = true
		var result: OnlineHttp.Reply = await InviteService.redeem(entered)
		if generation != screen._generation:
			return
		redeem.disabled = false
		if result.ok():
			screen._open(&"invite")
			return
		feedback.text = screen.tr(error_key(result.code)))


static func error_key(code: String) -> String:
	if code in ["INVALID_CODE", "OWN_CODE", "TOO_LATE", "CODE_NOT_FOUND", "MUTUAL_INVITE", "ALREADY_REDEEMED"]:
		return "OS51_ERR_" + code
	return "OS45_ERR_UNAVAILABLE"
