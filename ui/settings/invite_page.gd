class_name InvitePage
extends RefCounted

const T = preload("res://ui/design_system/arena_premium_theme.gd")

## OS-51 "Invite a Friend" settings page: the player's code, share/copy, invite stats and (for new players) a
## field to enter a friend's code. Rewards come from the server only.


static func build(screen: SettingsScreen) -> void:
	if not SupportClient.available():
		_without_code(screen)
		return
	var loading := screen._info("OS45_LOADING")
	var generation: int = screen._generation
	var reply: OnlineHttp.Reply = await SupportClient._call("/referrals/me")
	if generation != screen._generation or screen.page != &"invite":
		return
	loading.queue_free()
	if not reply.ok() or not reply.data is Dictionary:
		_without_code(screen)
		return
	var me: Dictionary = reply.data
	var code: String = str(me.get("code", ""))
	var short_code: String = InviteService.short_code(code)
	var explain := screen._info("")
	explain.text = screen.tr("OS51_EXPLAIN") % [int(me.get("inviter_reward_sc", 100)), int(me.get("invitee_reward_sc", 300))]

	var code_label := T.label(screen, "", 36, T.CYAN)
	code_label.name = "InviteCode"
	code_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	code_label.text = short_code
	code_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	screen._body.add_child(code_label)
	screen._primary("OS51_SHARE", func() -> void: InviteService.share(code))
	var status := screen._status_label()
	screen._secondary("OS51_COPY_CODE", func() -> void:
		DisplayServer.clipboard_set(short_code)
		status.text = screen.tr("OS51_COPIED"))

	var stats := screen._info("")
	stats.name = "InviteStats"
	stats.text = screen.tr("OS51_STATS") % [int(me.get("invited", 0)), int(me.get("earned_sc", 0))]

	var heading := T.label(screen, "OS51_HAVE_CODE", 18, T.TEXT)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	screen._body.add_child(heading)
	if not bool(me.get("can_redeem", false)):
		var reason: String = "ALREADY_REDEEMED" if bool(me.get("redeemed", false)) else "TOO_LATE"
		screen._info(error_key(reason)).name = "InviteRedeemClosed"
		return
	# 9 characters leave room for a pasted "OS-K7M2QX".
	var field := AuthWidgets.labeled_field(screen._body, "OS51_HAVE_CODE", "OS51_CODE_HINT", 9, &"profile")["field"] as LineEdit
	field.name = "InviteCodeField"
	field.add_theme_font_size_override("font_size", T.px(20))
	var feedback := screen._info("")
	feedback.name = "InviteFeedback"
	var redeem := screen._secondary("OS51_REDEEM", func() -> void: pass)
	redeem.disabled = true
	field.text_changed.connect(func(typed: String) -> void:
		feedback.text = ""
		redeem.disabled = InviteService.normalize(typed).is_empty())
	var submit := func() -> void:
		var entered: String = InviteService.normalize(field.text)
		if entered.is_empty():
			feedback.text = screen.tr("OS51_ERR_INVALID_CODE")
			return
		redeem.disabled = true
		field.editable = false
		var result: OnlineHttp.Reply = await InviteService.redeem(entered)
		if generation != screen._generation:
			return
		if result.ok():
			feedback.add_theme_color_override("font_color", T.SUCCESS)
			feedback.text = screen.tr("OS51_REDEEMED") % int(me.get("invitee_reward_sc", 300))
			return
		redeem.disabled = false
		field.editable = true
		feedback.text = screen.tr(error_key(result.code))
	redeem.pressed.connect(submit)
	field.text_submitted.connect(func(_text: String) -> void:
		if not redeem.disabled or InviteService.normalize(field.text).is_empty():
			submit.call())


## No session or no server: the game can still be shared; only the code and its reward need an account.
static func _without_code(screen: SettingsScreen) -> void:
	var signed_out: bool = OnlineService.player.is_empty()
	screen._info("OS51_NO_CODE_SIGNED_OUT" if signed_out else "OS51_NO_CODE_RETRY").name = "InviteNoCode"
	screen._primary("OS51_SHARE", func() -> void: InviteService.share(""))
	if signed_out and SupportClient.available():
		screen._secondary("OS28_SIGN_IN", SceneRouter.auth.bind(&"sign_in"))
	else:
		screen._secondary("OS45_RETRY", screen._open.bind(&"invite"))


static func error_key(code: String) -> String:
	if code in ["INVALID_CODE", "OWN_CODE", "TOO_LATE", "CODE_NOT_FOUND", "MUTUAL_INVITE", "ALREADY_REDEEMED"]:
		return "OS51_ERR_" + code
	return "OS10_REQUEST_FAILED"
