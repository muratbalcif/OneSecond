class_name SettingsScreen
extends SafeScreen

## OS-31/OS-32 Settings: a navigation hub plus Game Settings, Account & Security and their detail pages.
## Every row reads and writes the existing services (SettingsService, OnlineService, MonetizationService);
## nothing here stores its own copy of a preference.

const T = preload("res://ui/design_system/arena_premium_theme.gd")
const MAX_CONTENT_WIDTH: float = 1180.0
const PRIVACY_URL: String = "application/config/privacy_policy_url"
const TERMS_URL: String = "application/config/terms_url"
const COMMUNITY_URL: String = "application/config/community_guidelines_url"
const DELETION_URL: String = "application/config/account_deletion_url"
const WEBSITE_URL: String = "application/config/website_url"
const NAME_PATTERN: String = "^[\\p{L}\\p{M}\\p{N} ._'’-]+$"
const TITLES: Dictionary = {
	&"hub": "ACTION_SETTINGS", &"game": "OS31_GAME_SETTINGS", &"account": "OS32_ACCOUNT_SECURITY",
	&"change_password": "OS32_CHANGE_PASSWORD", &"recovery_code": "OS32_RECOVERY_CODE",
	&"recovery_email": "OS52_RECOVERY_EMAIL",
	&"sessions": "OS32_SESSION_MANAGEMENT", &"cloud_sync": "OS10_CLOUD_SYNC",
	&"download_data": "OS32_DOWNLOAD_DATA", &"delete_account": "OS10_DELETE_ACCOUNT",
	&"notifications": "OS32_NOTIFICATIONS", &"help": "OS31_HELP_FAQ", &"about": "OS31_ABOUT",
	&"privacy": "OS32_PRIVACY_TERMS", &"live_ops": "OS43D_DIAGNOSTICS", &"analytics": "OS43G2_DIAGNOSTICS",
	&"contact": "OS31_CONTACT_US", &"tickets": "OS45_MY_REQUESTS", &"ticket": "OS45_REQUEST",
	&"data_collection": "OS45_DATA_COLLECTION", &"licenses": "OS32_LICENSES", &"invite": "OS51_INVITE_FRIEND",
}
## Set by the SUPPORT_TICKET notification deep link before routing to the ticket page.
static var pending_ticket_id: String = ""
const ACCOUNT_PAGES: Array[StringName] = [&"change_password", &"recovery_code", &"recovery_email", &"sessions", &"cloud_sync",
	&"download_data", &"delete_account"]

@export var page: StringName = &"hub"

var _backdrop: PremiumBackdrop
var _header: Control
var _scroll: ScrollContainer
var _pad: MarginContainer
var _body: VBoxContainer
var _status: Label
var _dialog: SettingsDialog
var _generation: int
var _busy: bool
var _pending_code: String = ""
## Shows the address form again while one waits for its link.
var _edit_email: bool
var _restore_state: StringName = &""
## OS-45 Support Center state kept across page rebuilds (language change, failed send).
var support_draft: Dictionary = {}
var support_ticket_id: String = ""


func _ready() -> void:
	super()
	if not TITLES.has(page):
		page = &"hub"
	if not pending_ticket_id.is_empty():
		support_ticket_id = pending_ticket_id
		pending_ticket_id = ""
	_backdrop = PremiumBackdrop.new(&"settings")
	add_child(_backdrop)
	move_child(_backdrop, _background.get_index() + 1)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	refresh_cosmetic_background()
	content.add_theme_constant_override("separation", T.px(6))
	_scroll = ScrollContainer.new()
	_scroll.name = "SettingsScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.follow_focus = true
	# Inner room so neon glow is not cut by the scroll clip.
	_pad = MarginContainer.new()
	_pad.name = "GlowRoom"
	_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_pad)
	_scroll.resized.connect(_fit_width)
	OnlineService.changed.connect(_on_online_changed)
	PlayGamesService.changed.connect(func() -> void: if page == &"hub" and not _busy: _open.call_deferred(page))
	if OS.is_debug_build():
		OnlineService.live_ops_changed.connect(_on_live_ops_changed)
	_open(page)


func _open(next: StringName) -> void:
	_generation += 1
	_busy = false
	page = &"hub" if next in [&"live_ops", &"analytics"] and not OS.is_debug_build() else next
	_close_dialog()
	if is_instance_valid(_header):
		content.remove_child(_header)
		_header.queue_free()
	_header = ProgressionDashboardView.header(content, handle_back, TITLES[page], "ACTION_BACK")
	content.move_child(_header, 0)
	if _scroll.get_parent() == null:
		content.add_child(_scroll)
	if is_instance_valid(_body):
		_pad.remove_child(_body)
		_body.queue_free()
	_body = VBoxContainer.new()
	_body.name = "SettingsBody"
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", T.px(13))
	_pad.add_child(_body)
	_status = null
	match page:
		&"game": _game()
		&"account": _account()
		&"change_password": _change_password()
		&"recovery_code": _recovery_code()
		&"recovery_email": _recovery_email()
		&"sessions": _sessions()
		&"cloud_sync": _cloud_sync()
		&"download_data": _download_data()
		&"delete_account": _delete_account()
		&"notifications": _notifications()
		&"help": _help()
		&"about": _about()
		&"privacy": _privacy()
		&"live_ops": _live_ops_diagnostics()
		&"analytics": _analytics_diagnostics()
		&"contact": SupportPages.contact(self)
		&"tickets": SupportPages.tickets(self)
		&"ticket": SupportPages.ticket(self)
		&"data_collection": SupportPages.data_collection(self)
		&"licenses": SupportPages.licenses(self)
		&"invite": InvitePage.build(self)
		_: _hub()
	ButtonFeedback.attach_tree(_body, FeedbackService.ui_click, _reduced)
	_scroll.scroll_vertical = 0


func handle_back() -> void:
	if is_instance_valid(_dialog):
		_close_dialog()
	elif page == &"hub":
		SceneRouter.progression(&"profile")
	elif page in ACCOUNT_PAGES:
		_open(&"account")
	elif page in [&"live_ops", &"analytics", &"licenses"]:
		_open(&"about")
	elif page == &"ticket":
		_open(&"tickets")
	elif page == &"data_collection":
		_open(&"privacy")
	else:
		_open(&"hub")


func _notification(what: int) -> void:
	super(what)
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_instance_valid(_body) and not _busy:
		_open.call_deferred(page)


func _on_online_changed() -> void:
	if page in [&"hub", &"account", &"cloud_sync"] and not _busy and not is_instance_valid(_dialog):
		_open.call_deferred(page)


# --- Hub ---------------------------------------------------------------------------------------------

func _hub() -> void:
	var game := SettingsHeroCard.new("gear", "OS31_GAME_SETTINGS", "OS32_GAME_SETTINGS_HINT", "gear_hero", true)
	game.name = "GameSettingsCard"
	game.pressed.connect(_open.bind(&"game"))
	_body.add_child(game)
	var account := SettingsHeroCard.new("shield_check", "OS32_ACCOUNT_SECURITY", "", "shield_hero", true)
	account.name = "AccountSecurityCard"
	account.description.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	account.description.text = account_summary()
	account.pressed.connect(_open.bind(&"account"))
	_body.add_child(account)

	var preferences := _section("choices", "OS32_PREFERENCES", T.PURPLE_LIGHT)
	_row(preferences, "globe", "OS31_LANGUAGE").with_value(language_name()) \
		.pressed.connect(_choose_language)
	_row(preferences, "bell", "OS32_NOTIFICATIONS").pressed.connect(_open.bind(&"notifications"))
	var invite := _row(preferences, "friends_group", "OS51_INVITE_FRIEND").with_value("+300 SC")
	invite.name = "Row_invite"
	invite.pressed.connect(_open.bind(&"invite"))
	if PlayGamesService.available():
		var play_games := _row(preferences, "gamepad", "OS50_PLAY_GAMES")
		play_games.name = "Row_play_games"
		if PlayGamesService.signed_in:
			play_games.with_status("OS50_CONNECTED", T.SUCCESS)
		else:
			play_games.with_value(tr("OS50_SIGN_IN"))
			play_games.pressed.connect(PlayGamesService.sign_in)

	var purchases := _section("restore", "OS32_PURCHASES", T.TEXT)
	var restore := _row(purchases, "restore", "OS31_RESTORE_PURCHASES", SettingsRow.Kind.ACTION)
	restore.name = "Row_restore"
	restore.pressed.connect(_restore.bind(restore))
	_show_restore(restore)

	var support := _section("lifebuoy", "OS31_SUPPORT", T.PURPLE_LIGHT)
	_row(support, "docs", "OS31_HELP_FAQ").pressed.connect(_open.bind(&"help"))
	_row(support, "envelope", "OS31_CONTACT_US").pressed.connect(_open.bind(&"contact"))
	_row(support, "docs", "OS45_MY_REQUESTS").pressed.connect(_open.bind(&"tickets"))
	_row(support, "privacy", "OS32_PRIVACY_TERMS").pressed.connect(_open.bind(&"privacy"))
	_privacy_choices_row(support)
	_row(support, "info", "OS31_ABOUT").pressed.connect(_open.bind(&"about"))


static func account_summary() -> String:
	if not OnlineService.configured() or not OnlineService.enabled("FEATURE_ONLINE_AUTH"):
		return TranslationServer.translate("OS32_ONLINE_UNAVAILABLE")
	if OnlineService.player.is_empty():
		return TranslationServer.translate("OS28_SIGNED_OUT")
	if OnlineService.is_guest_session():
		return TranslationServer.translate("OS28_GUEST")
	var username: String = OnlineService.account_name()
	if username.is_empty():
		return TranslationServer.translate("OS28_AUTHENTICATED")
	return TranslationServer.translate("OS32_SIGNED_IN_AS") % username


static func language_name() -> String:
	return "LANGUAGE_TR" if SaveService.store.language == "tr" else "LANGUAGE_EN"


func _choose_language() -> void:
	var dialog := _show_dialog("OS31_LANGUAGE")
	dialog.options([["LANGUAGE_EN", "en"], ["LANGUAGE_TR", "tr"]], SaveService.store.language,
		func(value: String) -> void: SettingsService.set_language(value))


func _show_restore(row: SettingsRow) -> void:
	var available: bool = restore_available()
	match _restore_state:
		&"running": row.with_status("OS32_RESTORING", T.CYAN)
		&"done": row.with_status("OS32_RESTORE_DONE", T.SUCCESS)
		&"failed": row.with_status("OS32_RESTORE_FAILED", T.DANGER)
		_:
			if not available:
				row.with_status("OS32_UNAVAILABLE", T.TEXT_MUTED)
	row.set_enabled(available and _restore_state != &"running")


static func restore_available() -> bool:
	var provider: PurchaseProvider = MonetizationService.purchase_provider
	return provider != null and provider.supports_store() and provider.is_available()


func _restore(row: SettingsRow) -> void:
	if _restore_state == &"running" or not restore_available():
		return
	_restore_state = &"running"
	_show_restore(row)
	var provider: PurchaseProvider = MonetizationService.purchase_provider
	var generation: int = _generation
	var finished := func(_transactions: Array = []) -> void:
		if _restore_state == &"running":
			_restore_state = &"done"
			if generation == _generation and is_instance_valid(row):
				_show_restore(row)
	provider.restore_completed.connect(finished, CONNECT_ONE_SHOT)
	# Purchases already verified are deduplicated by the MZG grant ledger; restore never re-grants.
	MonetizationService.restore_store_purchases()
	await get_tree().create_timer(20.0).timeout
	if provider.restore_completed.is_connected(finished):
		provider.restore_completed.disconnect(finished)
	if _restore_state == &"running":
		_restore_state = &"failed"
		if generation == _generation and is_instance_valid(row):
			_show_restore(row)


## Shown only where the consent provider requires a privacy options entry point (e.g. EEA/UK).
func _privacy_choices_row(section: SettingsSection) -> void:
	if not MonetizationService.privacy_options_available():
		return
	var choices := _row(section, "choices", "OS32_PRIVACY_CHOICES", SettingsRow.Kind.ACTION)
	choices.name = "Row_privacy_choices"
	choices.pressed.connect(func() -> void: MonetizationService.show_privacy_options())


## Contact, policy and terms rows open the configured URL; an empty setting is a release blocker,
## shown honestly as "Not configured" instead of a made-up address.
func _link_row(section: SettingsSection, icon_id: String, key: String, setting: String) -> SettingsRow:
	var url: String = setting_url(setting)
	var row := _row(section, icon_id, key, SettingsRow.Kind.NAVIGATION if not url.is_empty() else SettingsRow.Kind.ACTION)
	if url.is_empty():
		row.with_status("OS32_NOT_CONFIGURED", T.TEXT_MUTED)
		row.set_enabled(false)
	else:
		row.pressed.connect(func() -> void: OS.shell_open(url))
	return row


## Configured URL for the current language ({lang} → en/tr); empty when not configured or not https.
static func setting_url(setting: String) -> String:
	var url: String = str(ProjectSettings.get_setting(setting, "")).strip_edges()
	url = url.replace("{lang}", "tr" if TranslationServer.get_locale().begins_with("tr") else "en")
	return url if url.begins_with("https://") else ""


# --- Game Settings -----------------------------------------------------------------------------------

func _game() -> void:
	var store: SaveStore = SaveService.store
	var game := _section("gamepad", "OS31_GAME", T.TEXT)
	_toggle(game, "speaker", "OS31_SOUND_EFFECTS", store.sound, SettingsService.set_sound)
	_toggle(game, "music", "OS31_MUSIC", store.music_enabled, SettingsService.set_music_enabled)
	_toggle(game, "vibration", "OS31_VIBRATION", store.haptics, SettingsService.set_haptics)
	var effects := _row(game, "sparkles", "OS31_VISUAL_EFFECTS").with_value(effect_key(store.effect_intensity))
	effects.pressed.connect(_choose_effects.bind(effects))

	var gameplay := _section("target", "OS31_GAMEPLAY", T.PURPLE_LIGHT)
	var duration := _row(gameplay, "bars_up", "OS31_ROUND_DURATION") \
		.with_value(RoundDuration.label_key(store.round_duration_ms))
	duration.pressed.connect(_choose_duration.bind(duration))
	_toggle(gameplay, "warning_sound", "TIME_WARNINGS", store.time_warnings, SettingsService.set_time_warnings)
	_toggle(gameplay, "practice", "SETTINGS_ADAPTIVE_PRACTICE", SettingsService.adaptive_practice,
		func(on: bool) -> void: SettingsService.adaptive_practice = on)
	_toggle(gameplay, "hand", "SETTINGS_ONE_HANDED", SettingsService.one_handed, SettingsService.set_one_handed)

	var volume := _section("volume", "OS31_VOLUME", T.TEXT)
	for item: Array in [["MASTER_VOLUME", store.master_volume, SettingsService.set_master_volume],
			["SFX_VOLUME", store.sfx_volume, SettingsService.set_sfx_volume],
			["UI_VOLUME", store.ui_volume, SettingsService.set_ui_volume],
			["MUSIC_VOLUME", store.music_volume, SettingsService.set_music_volume]]:
		var slider := VolumeSettingRow.new()
		slider.configure(item[0], item[1])
		slider.adjusted.connect(item[2])
		volume.add_row(slider)

	var accessibility := _section("contrast", "SETTINGS_ACCESSIBILITY", T.PURPLE_LIGHT)
	_toggle(accessibility, "motion", "REDUCED_MOTION", SettingsService.reduced_motion, SettingsService.set_reduced_motion)
	_toggle(accessibility, "contrast", "HIGH_CONTRAST", SettingsService.high_contrast, SettingsService.set_high_contrast)


static func effect_key(intensity: int) -> String:
	match intensity:
		SaveStore.EffectIntensity.MINIMAL: return "EFFECT_MINIMAL"
		SaveStore.EffectIntensity.ENHANCED: return "EFFECT_ENHANCED"
	return "EFFECT_STANDARD"


func _choose_effects(row: SettingsRow) -> void:
	var dialog := _show_dialog("OS31_VISUAL_EFFECTS")
	dialog.message("OS31_VISUAL_EFFECTS_HINT")
	dialog.options([["EFFECT_MINIMAL", SaveStore.EffectIntensity.MINIMAL],
		["EFFECT_STANDARD", SaveStore.EffectIntensity.STANDARD],
		["EFFECT_ENHANCED", SaveStore.EffectIntensity.ENHANCED]], SaveService.store.effect_intensity,
		func(value: int) -> void:
			SettingsService.set_effect_intensity(value)
			row.with_value(effect_key(SaveService.store.effect_intensity)))


## Reflex Rush difficulty is the round duration (1–5 s); there is no separate difficulty setting.
func _choose_duration(row: SettingsRow) -> void:
	var dialog := _show_dialog("OS31_ROUND_DURATION")
	dialog.message("OS31_COMPETITIVE_RULES")
	var durations: Array = []
	for duration_ms: int in RoundDuration.VALUES:
		durations.append([RoundDuration.label_key(duration_ms), duration_ms])
	dialog.options(durations, SaveService.store.round_duration_ms, func(duration_ms: int) -> void:
		SettingsService.set_round_duration(duration_ms)
		row.with_value(RoundDuration.label_key(SaveService.store.round_duration_ms)))


# --- Account & Security ------------------------------------------------------------------------------

func _account() -> void:
	_body.add_child(SettingsHeroCard.new("shield_check", "OS32_ACCOUNT_SECURITY", "OS32_ACCOUNT_HINT", "shield_hero"))
	if OnlineService.player.is_empty() or OnlineService.is_guest_session():
		_guest_state()
		return
	var player: Dictionary = OnlineService.player
	var account := _section("player", "OS31_ACCOUNT", T.PURPLE_LIGHT)
	var username: String = OnlineService.account_name()
	if not username.is_empty():
		# The login identifier cannot be changed; shown read-only (no chevron).
		var login := _row(account, "player", "OS28_USERNAME", SettingsRow.Kind.ACTION).with_subtitle(username, false)
		login.name = "Row_username"
		_static(login)
	var public_name: String = str(player.get("displayName", "")) if player.get("displayName") is String else ""
	var display := _row(account, "name_tag", "OS32_DISPLAY_NAME") \
		.with_subtitle(public_name if not public_name.is_empty() else "OS10_ANONYMOUS", public_name.is_empty())
	display.name = "Row_display_name"
	display.pressed.connect(_edit_display_name)
	if not OnlineService.recovery_email_enabled() and OnlineService.recovery_email_verified():
		var email := _row(account, "envelope", "OS32_EMAIL", SettingsRow.Kind.ACTION) \
			.with_subtitle(OnlineService.recovery_email(), false)
		email.name = "Row_email"
		_static(email)

	if OnlineService.has_username_account():
		var security := _section("shield_check", "OS32_SECURITY", T.PURPLE_LIGHT)
		_row(security, "lock", "OS32_CHANGE_PASSWORD").pressed.connect(_open.bind(&"change_password"))
		if OnlineService.enabled("FEATURE_ACCOUNT_RECOVERY"):
			_row(security, "key", "OS32_RECOVERY_CODE").with_subtitle("OS32_RECOVERY_HINT") \
				.pressed.connect(_open.bind(&"recovery_code"))
		if OnlineService.recovery_email_enabled():
			var email: String = OnlineService.recovery_email()
			_row(security, "envelope", "OS52_RECOVERY_EMAIL") \
				.with_subtitle(email if OnlineService.recovery_email_verified() else \
					("OS52_EMAIL_NOT_SET" if email.is_empty() else "OS52_EMAIL_PENDING"), not OnlineService.recovery_email_verified()) \
				.pressed.connect(_open.bind(&"recovery_email"))
		_row(security, "devices", "OS32_SESSION_MANAGEMENT").with_subtitle("OS32_SESSIONS_HINT") \
			.pressed.connect(_open.bind(&"sessions"))

	var data := _section("cloud_check", "OS32_DATA_SYNC", T.PURPLE_LIGHT)
	if OnlineService.enabled("FEATURE_CLOUD_SYNC"):
		var sync: Array = sync_presentation()
		var row := _row(data, "cloud_check", "OS10_CLOUD_SYNC").with_status(sync[0], sync[1])
		var last: String = last_sync_text()
		if not last.is_empty():
			row.with_subtitle(last, false)
		row.pressed.connect(_open.bind(&"cloud_sync"))
	_row(data, "download", "OS32_DOWNLOAD_DATA").pressed.connect(_open.bind(&"download_data"))
	_row(data, "trash", "OS10_DELETE_ACCOUNT").with_subtitle("OS32_DELETE_HINT").danger() \
		.pressed.connect(_open.bind(&"delete_account"))

	var sign_out := NeonButton.new("OS32_SIGN_OUT", T.danger_button(), 48)
	sign_out.name = "SignOut"
	sign_out.icon = T.texture("logout")
	sign_out.expand_icon = true
	sign_out.add_theme_constant_override("icon_max_width", T.px(20))
	sign_out.pressed.connect(_confirm_sign_out)
	_body.add_child(sign_out)


func _guest_state() -> void:
	var card := GradientCard.new(T.settings_section(), Vector4(16, 16, 16, 16))
	card.name = "GuestCard"
	_body.add_child(card)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", T.px(10))
	card.content.add_child(column)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", T.px(12))
	column.add_child(top)
	top.add_child(IllustratedIcon.new("avatar_guest", 52, T.icon_tile(Color("#1C2245"), Color(T.CYAN, 0.35)), 0.7))
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	top.add_child(lines)
	var title := T.label(self, "OS28_GUEST" if OnlineService.is_guest_session() else \
		(OnlineService.account_name() if not OnlineService.account_name().is_empty() else "OS30_LOCAL_PLAYER"), 19, T.TEXT)
	title.name = "GuestTitle"
	title.add_theme_font_override("font", T.font(self, 1.0))
	lines.add_child(title)
	lines.add_child(T.label(self, "OS28_SIGNED_OUT" if OnlineService.player.is_empty() else "OS28_GUEST", 13, T.TEXT_MUTED))
	var benefits := T.label(self, "OS32_GUEST_BENEFITS", 13.5, T.TEXT_SECONDARY)
	benefits.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(benefits)
	var available: bool = OnlineService.configured() and OnlineService.enabled("FEATURE_ONLINE_AUTH") \
		and OnlineService.enabled("FEATURE_USERNAME_AUTH")
	var upgrade: bool = OnlineService.is_guest_session() and OnlineService.enabled("FEATURE_GUEST_ACCOUNT_UPGRADE")
	var create := NeonButton.new("OS28_CREATE_ACCOUNT", T.purple_button(), 46)
	create.name = "CreateAccount"
	create.disabled = not available
	create.pressed.connect(SceneRouter.auth.bind(&"upgrade" if upgrade else &"register"))
	column.add_child(create)
	var sign_in := NeonButton.new("OS28_SIGN_IN", {"fill_a": Color("#1A1F3D"), "fill_b": Color("#161A36"),
		"border_a": T.CYAN, "border_b": Color("#3D8BFF"), "glow_size": 0.0, "top_highlight": 0.0}, 46)
	sign_in.name = "SignIn"
	sign_in.disabled = not available
	sign_in.pressed.connect(SceneRouter.auth.bind(&"sign_in"))
	column.add_child(sign_in)
	if not available:
		var note := T.label(self, "OS32_ONLINE_UNAVAILABLE", 12.5, T.TEXT_MUTED)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(note)


func _edit_display_name() -> void:
	var dialog := _show_dialog("OS32_DISPLAY_NAME")
	dialog.message("OS32_DISPLAY_NAME_HINT")
	var field := LineEdit.new()
	field.name = "NameField"
	field.max_length = 24
	field.text = str(OnlineService.player.get("displayName", "")) if OnlineService.player.get("displayName") is String else ""
	field.custom_minimum_size.y = T.px(T.TOUCH_MIN)
	field.add_theme_font_size_override("font_size", T.px(15))
	dialog.body.add_child(field)
	var feedback := dialog.message("", T.DANGER)
	var save := dialog.button("OS32_SAVE", true, func() -> void: pass)
	save.pressed.connect(func() -> void:
		var error: String = display_name_error(field.text)
		if not error.is_empty():
			feedback.text = error
			return
		save.disabled = true
		var generation: int = _generation
		var reply: OnlineHttp.Reply = await OnlineService.call_api("/players/me", HTTPClient.METHOD_PATCH,
			{"displayName": field.text.strip_edges()})
		if generation != _generation or not is_instance_valid(dialog):
			return
		save.disabled = false
		if not reply.ok():
			feedback.text = "OS32_DISPLAY_NAME_INVALID" if reply.code == "INVALID_DISPLAY_NAME" else _error_key(reply.code)
			return
		if reply.data is Dictionary:
			OnlineService.player.merge(reply.data, true)
		dialog.close()
		_open(&"account"))
	dialog.button("OS10_CANCEL", false, dialog.close)
	field.grab_focus.call_deferred()


## Mirrors the server rule (1–24 letters, digits, spaces, . _ ' -) so most mistakes never leave the device.
static func display_name_error(value: String) -> String:
	var clean: String = value.strip_edges()
	if clean.is_empty() or clean.length() > 24:
		return "OS32_DISPLAY_NAME_LENGTH"
	var pattern := RegEx.new()
	pattern.compile(NAME_PATTERN)
	return "" if pattern.search(clean) != null else "OS32_DISPLAY_NAME_INVALID"


func _confirm_sign_out() -> void:
	var dialog := _show_dialog("OS32_SIGN_OUT")
	# Unsynchronized progress warning only when there is something pending.
	dialog.message("OS32_SIGN_OUT_PENDING" if OnlineService.sync_status == "pending" or _has_pending_sync() \
		else "OS32_SIGN_OUT_HINT")
	var confirm := func() -> void:
		dialog.close()
		OnlineService.sign_out()
		_open(&"account")
	dialog.button("OS32_SIGN_OUT", false, confirm, true)
	dialog.button("OS10_CANCEL", false, dialog.close)


func _has_pending_sync() -> bool:
	var cloud: Variant = OnlineService.get("_cloud")
	if cloud == null or OnlineService.player.is_empty():
		return false
	var record: Variant = cloud.owners.get(str(OnlineService.player.get("id", "")))
	return record is Dictionary and record.get("pending") is Array and not (record["pending"] as Array).is_empty()


## [status key, color] from the real sync state; never "Synced" unless a sync just succeeded.
static func sync_presentation() -> Array:
	var state: StringName = sync_state(OnlineService.configured() and OnlineService.enabled("FEATURE_CLOUD_SYNC"),
		not OnlineService.player.is_empty(), OnlineService.state, OnlineService.last_code, OnlineService.sync_status)
	match state:
		&"synced": return ["OS31_SYNCED", T.SUCCESS]
		&"syncing": return ["OS31_SYNCING", T.CYAN]
		&"offline": return ["OS10_OFFLINE", T.TEXT_MUTED]
		&"failed": return ["OS32_SYNC_FAILED", T.DANGER]
		&"sign_in": return ["OS32_SIGN_IN_REQUIRED", T.TEXT_MUTED]
		&"unavailable": return ["OS32_UNAVAILABLE", T.TEXT_MUTED]
	return ["OS32_SYNC_PENDING", T.WARNING]


static func sync_state(available: bool, signed_in: bool, online_state: int, code: String, status: String) -> StringName:
	if not available:
		return &"unavailable"
	if not signed_in:
		return &"sign_in"
	if online_state == OnlineService.State.DEGRADED and code in ["OFFLINE", "NETWORK_ERROR", ""] \
			or online_state == OnlineService.State.OFFLINE:
		return &"offline"
	match status:
		"pending": return &"syncing"
		"completed": return &"synced"
		"": return &"pending"
		"OFFLINE", "NETWORK_ERROR": return &"offline"
	return &"failed"


static func last_sync_text() -> String:
	if OnlineService.last_sync_unix <= 0.0:
		return ""
	var local: Dictionary = Time.get_datetime_dict_from_unix_time(int(OnlineService.last_sync_unix)
		+ Time.get_time_zone_from_system().get("bias", 0) * 60)
	return TranslationServer.translate("OS32_LAST_SYNC") % ("%02d:%02d" % [local["hour"], local["minute"]])


# --- Account detail pages ----------------------------------------------------------------------------

func _require_password_account() -> bool:
	if OnlineService.has_username_account() and not OnlineService.player.is_empty():
		return true
	_info("OS10_AUTH_REQUIRED")
	_primary("OS32_ACCOUNT_SECURITY", _open.bind(&"account"))
	return false


func _change_password() -> void:
	if not _require_password_account():
		return
	_info("OS32_PASSWORD_RULES")
	var current := SecurePasswordField.new("OS28_CURRENT_PASSWORD")
	var next := SecurePasswordField.new("OS28_NEW_PASSWORD")
	var confirm := SecurePasswordField.new("OS28_CONFIRM_PASSWORD")
	for field: SecurePasswordField in [current, next, confirm]:
		_body.add_child(field)
	_status = _status_label()
	var submit := _primary("OS32_CHANGE_PASSWORD", func() -> void: pass)
	submit.pressed.connect(func() -> void:
		var error: String = password_error(next.text(), confirm.text())
		if current.text().is_empty():
			error = "OS32_CURRENT_PASSWORD_REQUIRED"
		if not error.is_empty():
			_status.text = error
			return
		_busy = true
		submit.disabled = true
		_status.text = "OS28_AUTHENTICATING"
		var generation: int = _generation
		var result: Dictionary = await OnlineService.change_password(current.text(), next.text())
		if generation != _generation:
			return
		_busy = false
		submit.disabled = false
		for field: SecurePasswordField in [current, next, confirm]:
			field.clear()
		_status.text = "OS28_PASSWORD_CHANGED" if result.get("ok", false) else _auth_error(str(result.get("code", ""))))


## OS-28 client rule; the server applies the authoritative policy.
static func password_error(password: String, confirm: String) -> String:
	if password.length() < 6:
		return "OS28_ERR_PASSWORD_SHORT"
	if password != confirm:
		return "OS28_ERR_PASSWORD_MISMATCH"
	return ""


func _recovery_code() -> void:
	if not _require_password_account():
		return
	if not _pending_code.is_empty():
		_show_new_code()
		return
	_info("OS32_RECOVERY_EXPLAIN")
	_info("OS32_RECOVERY_ROTATE_WARNING", T.WARNING)
	var password := SecurePasswordField.new("OS28_PASSWORD")
	_body.add_child(password)
	_status = _status_label()
	var generate := _primary("OS28_REGENERATE_RECOVERY", func() -> void: pass)
	generate.pressed.connect(func() -> void:
		if password.text().is_empty():
			_status.text = "OS32_CURRENT_PASSWORD_REQUIRED"
			return
		var dialog := _show_dialog("OS28_REGENERATE_RECOVERY")
		dialog.message("OS32_RECOVERY_ROTATE_WARNING")
		dialog.button("OS32_CONFIRM", true, func() -> void:
			dialog.close()
			_busy = true
			generate.disabled = true
			var generation: int = _generation
			var result: Dictionary = await OnlineService.regenerate_recovery_code(password.text())
			if generation != _generation:
				return
			_busy = false
			password.clear()
			if result.get("ok", false) and not str(result.get("recovery_code", "")).is_empty():
				_pending_code = str(result["recovery_code"])
				_open(&"recovery_code")
			else:
				generate.disabled = false
				_status.text = _auth_error(str(result.get("code", ""))))
		dialog.button("OS10_CANCEL", false, dialog.close))


## Shown exactly once: leaving the page forgets the code (the server keeps only its hash).
func _show_new_code() -> void:
	var code: String = _pending_code
	_pending_code = ""
	_info("OS28_RECOVERY_WARN", T.WARNING)
	var card := GradientCard.new(T.ranked_teal(), Vector4(14, 14, 14, 14))
	card.name = "RecoveryCodeCard"
	_body.add_child(card)
	var value := T.label(self, code, 22, T.MINT)
	value.name = "RecoveryCode"
	value.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	card.content.add_child(value)
	_status = _status_label()
	var copy := _primary("OS28_COPY_RECOVERY", func() -> void:
		DisplayServer.clipboard_set(code)
		_status.text = "OS28_RECOVERY_COPIED")
	copy.icon = T.texture("copy")
	_secondary("OS28_RECOVERY_SAVED", _open.bind(&"account"))


## Optional second way back in: add, replace or remove the address that receives reset links.
func _recovery_email() -> void:
	if not _require_password_account():
		return
	var current: String = OnlineService.recovery_email()
	if not current.is_empty() and not OnlineService.recovery_email_verified() and not _edit_email:
		_recovery_email_pending(current)
		return
	_edit_email = false
	_info("OS52_EMAIL_EXPLAIN")
	if not current.is_empty():
		var shown := _info("", T.MINT)
		shown.name = "CurrentEmail"
		shown.text = current
		shown.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	var email: LineEdit = AuthWidgets.labeled_field(_body, "OS52_EMAIL_ADDRESS", "OS52_EMAIL_ADDRESS", 254)["field"]
	email.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS
	var password := SecurePasswordField.new("OS28_CURRENT_PASSWORD")
	_body.add_child(password)
	_status = _status_label()
	var send := _primary("OS52_SEND_LINK", func() -> void: pass)
	send.pressed.connect(func() -> void:
		var address: String = email.text.strip_edges()
		if not address.contains("@") or address.contains(" "):
			_status.text = "OS52_ERR_EMAIL"
		elif password.text().is_empty():
			_status.text = "OS32_CURRENT_PASSWORD_REQUIRED"
		else:
			await _run_email_step(send, OnlineService.add_recovery_email.bind(address, password.text()),
				_open.bind(&"recovery_email")))
	if current.is_empty():
		return
	var remove := _secondary("OS52_REMOVE_EMAIL", func() -> void: pass)
	remove.pressed.connect(func() -> void:
		if password.text().is_empty():
			_status.text = "OS32_CURRENT_PASSWORD_REQUIRED"
			return
		var dialog := _show_dialog("OS52_REMOVE_EMAIL")
		dialog.message("OS52_REMOVE_CONFIRM")
		dialog.button("OS52_REMOVE_EMAIL", false, func() -> void:
			dialog.close()
			await _run_email_step(remove, OnlineService.remove_recovery_email.bind(password.text()),
				_open.bind(&"account")), true)
		dialog.button("OS10_CANCEL", false, dialog.close))


func _recovery_email_pending(address: String) -> void:
	var sent := _info("", T.TEXT_SECONDARY)
	sent.name = "PendingEmail"
	sent.text = tr("OS52_LINK_SENT") % address
	sent.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_status = _status_label()
	var verify := _primary("OS52_VERIFIED", func() -> void: pass)
	verify.pressed.connect(func() -> void:
		await _run_email_step(verify, OnlineService.verify_recovery_email, _open.bind(&"account")))
	_secondary("OS52_CHANGE_EMAIL", func() -> void:
		_edit_email = true
		_open(&"recovery_email"))


## Runs one request that answers "" or an error code; blocks repeat taps meanwhile.
func _run_email_step(button: Button, request: Callable, done: Callable) -> void:
	if _busy:
		return
	_busy = true
	button.disabled = true
	_status.text = "OS52_SENDING"
	var generation: int = _generation
	var code: String = await request.call()
	if generation != _generation:
		return
	_busy = false
	button.disabled = false
	if code.is_empty():
		done.call()
	else:
		_status.text = _auth_error(code)


func _sessions() -> void:
	if not _require_password_account():
		return
	_info("OS32_SESSIONS_EXPLAIN")
	_info("OS32_SESSIONS_LIST_UNAVAILABLE", T.TEXT_MUTED)
	var password := SecurePasswordField.new("OS28_PASSWORD")
	_body.add_child(password)
	_status = _status_label()
	var sign_out_all := NeonButton.new("OS32_SIGN_OUT_ALL", T.danger_button(), 48)
	sign_out_all.name = "SignOutAll"
	_body.add_child(sign_out_all)
	sign_out_all.pressed.connect(func() -> void:
		if password.text().is_empty():
			_status.text = "OS32_CURRENT_PASSWORD_REQUIRED"
			return
		var dialog := _show_dialog("OS32_SIGN_OUT_ALL")
		dialog.message("OS32_SIGN_OUT_ALL_CONFIRM")
		var confirm := func() -> void:
			dialog.close()
			await _perform_sign_out_all(password, sign_out_all)
		dialog.button("OS32_SIGN_OUT_ALL", false, confirm, true)
		dialog.button("OS10_CANCEL", false, dialog.close))


func _perform_sign_out_all(password: SecurePasswordField, button: Button) -> void:
	if _busy:
		return
	_busy = true
	button.disabled = true
	var generation: int = _generation
	var result: Dictionary = await OnlineService.logout_all_devices(password.text())
	if generation != _generation:
		return
	_busy = false
	password.clear()
	if result.get("ok", false):
		_open(&"account")
	else:
		button.disabled = false
		_status.text = _auth_error(str(result.get("code", "")))


func _cloud_sync() -> void:
	if OnlineService.player.is_empty():
		_info("OS32_SIGN_IN_REQUIRED")
		_primary("OS32_ACCOUNT_SECURITY", _open.bind(&"account"))
		return
	var sync: Array = sync_presentation()
	var summary := _section("cloud_check", "OS10_CLOUD_SYNC", T.PURPLE_LIGHT)
	var state := _row(summary, "sync", "OS32_SYNC_STATUS", SettingsRow.Kind.ACTION).with_status(sync[0], sync[1])
	state.name = "Row_sync_status"
	var last: String = last_sync_text()
	state.with_subtitle(last if not last.is_empty() else "OS32_NOT_SYNCED_YET", last.is_empty())
	_static(state)
	# Only what the sync contract actually carries (cloud_projection.gd) and what the server owns.
	var items := _section("docs", "OS32_SYNCED_DATA", T.TEXT)
	for item: Array in [["choices", "OS32_DATA_PREFERENCES", "OS32_DATA_CLOUD"],
			["bar_chart", "OS32_DATA_STATISTICS", "OS32_DATA_CLOUD"],
			["restore", "OS32_DATA_WALLET", "OS32_DATA_SERVER"]]:
		var row := _row(items, item[0], item[1], SettingsRow.Kind.ACTION).with_status(item[2], T.CYAN)
		_static(row)
	_info("OS32_DATA_DEVICE_ONLY", T.TEXT_MUTED)
	var now := _primary("OS32_SYNC_NOW", func() -> void: pass)
	now.name = "SyncNow"
	now.icon = T.texture("sync")
	now.disabled = OnlineService.sync_status == "pending" or not OnlineService.enabled("FEATURE_CLOUD_SYNC")
	now.pressed.connect(func() -> void:
		now.disabled = true
		await OnlineService.run_cloud_sync())


func _download_data() -> void:
	if OnlineService.player.is_empty():
		_info("OS32_SIGN_IN_REQUIRED")
		return
	_info("OS32_EXPORT_EXPLAIN")
	_status = _status_label()
	var request := _primary("OS32_REQUEST_EXPORT", func() -> void: pass)
	request.icon = T.texture("download")
	request.pressed.connect(func() -> void:
		request.disabled = true
		_busy = true
		_status.text = "OS32_EXPORTING"
		var generation: int = _generation
		var reply: OnlineHttp.Reply = await OnlineService.call_api("/players/me/export", HTTPClient.METHOD_POST)
		if generation != _generation:
			return
		_busy = false
		request.disabled = false
		if not reply.ok() or not reply.data is Dictionary:
			_status.text = _error_key(reply.code)
			return
		var text: String = JSON.stringify(reply.data, "  ")
		_status.text = "OS32_EXPORT_READY"
		var viewer := TextEdit.new()
		viewer.name = "ExportViewer"
		viewer.editable = false
		viewer.custom_minimum_size.y = T.px(220)
		viewer.text = text
		_body.add_child(viewer)
		var copy := _secondary("OS32_COPY_EXPORT", func() -> void:
			DisplayServer.clipboard_set(text)
			_status.text = "OS32_COPIED")
		copy.icon = T.texture("copy"))


func _delete_account() -> void:
	if OnlineService.player.is_empty():
		_info("OS32_SIGN_IN_REQUIRED")
		return
	var warning := GradientCard.new(T.settings_section(), Vector4(14, 12, 14, 12))
	warning.surface.apply({"border_a": T.DANGER, "border_b": T.PINK, "glow_color": Color(T.DANGER, 0.25)})
	_body.add_child(warning)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", T.px(8))
	warning.content.add_child(column)
	var heading := HBoxContainer.new()
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_constant_override("separation", T.px(10))
	column.add_child(heading)
	heading.add_child(T.icon("trash", 26))
	var title := T.label(self, "OS32_DELETE_TITLE", 18, T.DANGER)
	title.add_theme_font_override("font", T.font(self, 1.0))
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	var consequences := T.label(self, "OS32_DELETE_CONSEQUENCES", 13.5, T.TEXT_SECONDARY)
	consequences.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(consequences)
	var understood := _section("check_badge", "OS32_CONFIRMATION", T.TEXT)
	var agree := _toggle(understood, "info", "OS32_DELETE_UNDERSTAND", false, func(_on: bool) -> void: pass)
	agree.name = "Row_delete_understand"
	_status = _status_label()
	var delete := NeonButton.new("OS10_DELETE_ACCOUNT", T.danger_button(), 48)
	delete.name = "DeleteAccount"
	delete.disabled = true
	delete.icon = T.texture("trash")
	_body.add_child(delete)
	agree.switched.connect(func(on: bool) -> void: delete.disabled = not on or _busy)
	delete.pressed.connect(func() -> void:
		if not agree.is_on():
			return
		var dialog := _show_dialog("OS10_DELETE_ACCOUNT")
		dialog.message("OS10_CONFIRM_DELETE")
		var confirm := func() -> void:
			dialog.close()
			await _perform_delete(delete)
		dialog.button("OS10_DELETE_ACCOUNT", false, confirm, true)
		dialog.button("OS10_CANCEL", false, dialog.close))


func _perform_delete(delete: Button) -> void:
	if _busy:
		return
	_busy = true
	delete.disabled = true
	_status.text = "OS32_DELETING"
	var generation: int = _generation
	var reply: OnlineHttp.Reply = await OnlineService.call_api("/players/me", HTTPClient.METHOD_DELETE)
	if generation != _generation:
		return
	_busy = false
	if not reply.ok():
		delete.disabled = false
		_status.text = _error_key(reply.code)
		return
	# Server deletion succeeded: drop this account's cached sync/ranked data and every session token.
	OnlineService.clear_local_account_cache()
	OnlineService.sign_out()
	_open(&"account")


# --- Preferences and support pages -------------------------------------------------------------------

## OS-40: OS permission status, master switch, categories, promotional opt-in and quiet hours. Guests keep the
## choices on the device; signed-in players sync them (server is the source of truth once synced).
func _notifications() -> void:
	_info("OS32_NOTIFICATIONS_DELIVERY", T.TEXT_MUTED)
	_status = _status_label()
	var generation: int = _generation
	if not OnlineService.player.is_empty():
		_status.text = "OS32_LOADING"
		await NotificationService.sync_preferences()
		if generation != _generation:
			return
		_status.text = ""
	var prefs: Dictionary = NotificationService.preferences()
	var device := _section("bell", "NOTIF_PERMISSION_STATUS", T.PURPLE_LIGHT)
	var status: String = NotificationService.provider.permission_status()
	var permission := _row(device, "shield_check", "NOTIF_PERMISSION_STATUS", SettingsRow.Kind.ACTION) \
		.with_value("NOTIF_PERMISSION_" + status.to_upper())
	permission.name = "Row_permission"
	if status == "denied":
		permission.with_subtitle("NOTIF_PERMISSION_DENIED_HINT")
		permission.pressed.connect(NotificationService.open_system_settings)
	elif status == "not_determined":
		permission.pressed.connect(NotificationService.enable_notifications)
	else:
		_static(permission)
	var general := _section("bell", "OS32_NOTIFICATIONS", T.PURPLE_LIGHT)
	var rows: Array[SettingsRow] = []
	var master := _toggle(general, "bell", "NOTIF_PREF_ENABLED", bool(prefs["enabled"]), func(on: bool) -> void:
		_save_notification_pref("enabled", on)
		for row: SettingsRow in rows:
			row.set_enabled(on))
	master.name = "Row_enabled"
	var categories := _section("choices", "NOTIF_CATEGORIES", T.TEXT)
	for item: Array in [["social", "player"], ["duels", "target"], ["challenges", "stopwatch"], ["rewards", "sparkles"],
			["seasons", "bars_up"], ["achievements", "check_badge"], ["reminders", "tutorial"], ["announcements", "envelope"]]:
		var key: String = item[0]
		var row := _toggle(categories, item[1], "NOTIF_CATEGORY_" + key.to_upper(), bool(prefs[key]),
			func(on: bool) -> void: _save_notification_pref(key, on))
		row.name = "Row_" + key
		if key == "announcements":
			row.with_subtitle("NOTIF_PREF_PROMO_HINT")
		rows.append(row)
	var quiet := _section("stopwatch", "NOTIF_QUIET_HOURS", T.TEXT)
	var quiet_toggle := _toggle(quiet, "stopwatch", "NOTIF_QUIET_HOURS", bool(prefs["quiet_hours_enabled"]),
		func(on: bool) -> void: _save_notification_pref("quiet_hours_enabled", on))
	quiet_toggle.with_subtitle("NOTIF_QUIET_HOURS_HINT")
	rows.append(quiet_toggle)
	for spec: Array in [["quiet_hours_start", "NOTIF_QUIET_START", ["21:00", "22:00", "23:00", "00:00"]],
			["quiet_hours_end", "NOTIF_QUIET_END", ["07:00", "08:00", "09:00", "10:00"]]]:
		var key: String = spec[0]
		var options: Array = spec[2]
		var row := _row(quiet, "stopwatch", spec[1], SettingsRow.Kind.ACTION).with_value(str(prefs[key]), T.TEXT_SECONDARY, false)
		row.name = "Row_" + key
		row.pressed.connect(func() -> void:
			var current: String = str(NotificationService.preferences()[key])
			var next: String = str(options[(options.find(current) + 1) % options.size()])
			row.with_value(next, T.TEXT_SECONDARY, false)
			_save_notification_pref(key, next))
		rows.append(row)
	for row: SettingsRow in rows:
		row.set_enabled(bool(prefs["enabled"]))
	ButtonFeedback.attach_tree(device, FeedbackService.ui_click, _reduced)
	ButtonFeedback.attach_tree(general, FeedbackService.ui_click, _reduced)
	ButtonFeedback.attach_tree(categories, FeedbackService.ui_click, _reduced)
	ButtonFeedback.attach_tree(quiet, FeedbackService.ui_click, _reduced)


func _save_notification_pref(key: String, value: Variant) -> void:
	var saved: bool = await NotificationService.set_preference(key, value)
	if not saved and is_instance_valid(_status):
		_status.text = "OS10_REQUEST_FAILED"


func _help() -> void:
	SupportPages.help(self)


func _about() -> void:
	SupportPages.logo(self)
	var card := _section("info", "OS31_ABOUT", T.PURPLE_LIGHT)
	var version: String = str(ProjectSettings.get_setting("application/config/version", ""))
	var build: String = str(ProjectSettings.get_setting("application/config/build", ""))
	var label: String = ""
	if not version.is_empty():
		label = TranslationServer.translate("APP_VERSION") % version
		if not build.is_empty():
			label += " · " + TranslationServer.translate("OS45_BUILD") % build
	var app := _row(card, "gamepad", "OS32_APP_NAME", SettingsRow.Kind.ACTION).with_subtitle(label, false)
	app.name = "Row_app"
	_static(app)
	_static(_row(card, "info", "OS32_DEVELOPER", SettingsRow.Kind.ACTION).with_subtitle("OS32_COPYRIGHT"))
	_link_row(card, "globe", "OS45_WEBSITE", WEBSITE_URL).name = "Row_website"
	var store: String = SupportPages.store_url()
	var rate := _row(card, "sparkles", "OS45_RATE_APP", SettingsRow.Kind.NAVIGATION if store.begins_with("https://") else SettingsRow.Kind.ACTION)
	rate.name = "Row_rate"
	var share := _row(card, "copy", "OS45_SHARE_APP", SettingsRow.Kind.ACTION)
	share.name = "Row_share"
	if store.begins_with("https://"):
		rate.pressed.connect(func() -> void: OS.shell_open(store))
		share.pressed.connect(func() -> void: ShareService.share_text(tr("OS45_SHARE_APP_TEXT") % store, tr("OS32_APP_NAME")))
	else:
		for row: SettingsRow in [rate, share]:
			row.with_status("OS32_NOT_CONFIGURED", T.TEXT_MUTED)
			row.set_enabled(false)
	_row(card, "docs", "OS32_LICENSES").pressed.connect(_open.bind(&"licenses"))
	if OS.is_debug_build():
		_row(card, "info", "OS43D_DIAGNOSTICS").pressed.connect(_open.bind(&"live_ops"))
		_row(card, "info", "OS43G2_DIAGNOSTICS").pressed.connect(_open.bind(&"analytics"))


func _on_live_ops_changed() -> void:
	if page == &"live_ops":
		_open.call_deferred(page)


func _live_ops_diagnostics() -> void:
	if not OS.is_debug_build():
		return
	var status: Dictionary = OnlineService.live_ops_diagnostics()
	var last_fetch: int = int(status.get("last_fetch_unix", 0))
	var fetched: String = Time.get_datetime_string_from_unix_time(last_fetch, true) + " UTC" \
		if last_fetch > 0 else tr("OS43D_UNKNOWN")
	_info(tr("OS43D_LAST_FETCH") % fetched)
	_info(tr("OS43D_MINIGAMES_STATUS") % [int(status.get("minigames", 0)), _live_ops_source(status.get("minigames_source", ""))])
	_info(tr("OS43D_ADS_STATUS") % [int(status.get("ads", 0)), _live_ops_source(status.get("ads_source", ""))])
	var problems: Dictionary = status.get("errors", {})
	_info("OS43D_VALIDATION")
	if problems.is_empty():
		_info("OS43D_NO_ERRORS")
	for domain: String in problems:
		_info("%s · %s" % [domain, tr(str(problems[domain]))], T.PURPLE_LIGHT)
	_info(tr("OS43D_FLAGS_STATUS") % _live_ops_source(status.get("flags_source", "")))
	var flags: Dictionary = status.get("flags", {})
	for flag: String in flags:
		var state_key: String = "OS43D_UNKNOWN" if flags[flag] == null else ("OS43D_ENABLED" if flags[flag] else "OS43D_DISABLED")
		_info("%s · %s" % [flag.trim_prefix("FEATURE_"), tr(state_key)])


func _live_ops_source(source: String) -> String:
	match source:
		"network": return tr("OS43D_NETWORK")
		"cache": return tr("OS43D_CACHE")
	return tr("OS43D_BUNDLED")


func _analytics_diagnostics() -> void:
	if not OS.is_debug_build():
		return
	var snapshot: Dictionary = OnlineService.analytics_diagnostics()
	_info(tr("OS43G2_CONSENT_STATE") % tr("OS43D_ENABLED" if snapshot.get("enabled", false) else "OS43D_DISABLED"))
	_info(tr("OS43G2_SERVER_STATE") % tr("OS43D_ENABLED" if snapshot.get("available", false) else "OS43D_DISABLED"))
	_info(tr("OS43G2_QUEUE_STATE") % [int(snapshot.get("queued", 0)), int(snapshot.get("dropped", 0))])
	_info(tr("OS43G2_RETRY_STATE") % int(snapshot.get("retry_seconds", 0)))
	var last_ack: int = int(snapshot.get("last_ack", 0))
	var timestamp: String = Time.get_datetime_string_from_unix_time(last_ack, true) + " UTC" if last_ack > 0 else tr("OS43D_UNKNOWN")
	_info(tr("OS43G2_LAST_ACK") % timestamp)
	_info(str(snapshot.get("status", "OS43G2_IDLE")))
	_secondary("OS10_REFRESH", _open.bind(&"analytics"))


func _privacy() -> void:
	_info("OS32_PRIVACY_SUMMARY")
	var links := _section("privacy", "OS32_PRIVACY_TERMS", T.PURPLE_LIGHT)
	_link_row(links, "privacy", "OS31_PRIVACY_POLICY", PRIVACY_URL)
	# Optional documents appear only once a real, published URL is configured (see OS45 report).
	for entry: Array in [["terms", "OS32_TERMS", TERMS_URL], ["docs", "OS45_COMMUNITY_GUIDELINES", COMMUNITY_URL],
			["trash", "OS45_ACCOUNT_DELETION_WEB", DELETION_URL]]:
		if not setting_url(entry[2]).is_empty():
			_link_row(links, entry[0], entry[1], entry[2])
	_row(links, "info", "OS45_DATA_COLLECTION").pressed.connect(_open.bind(&"data_collection"))
	_row(links, "trash", "OS32_DELETION_INFO").with_subtitle("OS32_DELETION_INFO_HINT") \
		.pressed.connect(_open.bind(&"account"))
	var choices := _section("choices", "OS32_PRIVACY_CHOICES", T.TEXT)
	_privacy_choices_row(choices)
	if OS.get_name() == "iOS":
		var att := _row(choices, "privacy", "OS45_ATT_TITLE", SettingsRow.Kind.ACTION).with_value(SupportPages.att_status_key())
		att.name = "Row_att"
		att.with_subtitle("OS45_ATT_HINT")
		_static(att)
	_toggle(choices, "privacy", "OS43G2_CONSENT", OnlineService.analytics_consent(), OnlineService.set_analytics_consent) \
		.with_subtitle("OS43G2_CONSENT_DETAIL")


# --- Building blocks ---------------------------------------------------------------------------------

func _section(icon_id: String, key: String, color: Color) -> SettingsSection:
	var section := SettingsSection.new(icon_id, key, color)
	_body.add_child(section)
	return section


func _row(section: SettingsSection, icon_id: String, key: String,
		kind: SettingsRow.Kind = SettingsRow.Kind.NAVIGATION) -> SettingsRow:
	return section.add_row(SettingsRow.new(icon_id, key, kind)) as SettingsRow


func _toggle(section: SettingsSection, icon_id: String, key: String, on: bool, apply: Callable) -> SettingsRow:
	var row := _row(section, icon_id, key, SettingsRow.Kind.TOGGLE)
	row.set_on(on, false)
	row.switched.connect(func(value: bool) -> void: apply.call(value))
	return row


## Information rows look like the others but are not buttons.
func _static(row: SettingsRow) -> void:
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.focus_mode = Control.FOCUS_NONE


func _info(key: String, color: Color = T.TEXT_SECONDARY) -> Label:
	var label := T.label(self, key, 13.5, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(label)
	return label


func _status_label() -> Label:
	var label := T.label(self, "", 13, T.CYAN)
	label.name = "Status"
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(label)
	return label


func _primary(key: String, run: Callable) -> NeonButton:
	var item := NeonButton.new(key, T.purple_button(), 48)
	item.name = "Primary_" + key.to_lower()
	item.expand_icon = true
	item.add_theme_constant_override("icon_max_width", T.px(20))
	item.pressed.connect(run)
	_body.add_child(item)
	return item


func _secondary(key: String, run: Callable) -> NeonButton:
	var item := NeonButton.new(key, {"fill_a": Color("#1A1F3D"), "fill_b": Color("#161A36"),
		"border_a": T.CYAN, "border_b": Color("#3D8BFF"), "glow_size": 0.0, "top_highlight": 0.0}, 46)
	item.name = "Secondary_" + key.to_lower()
	item.expand_icon = true
	item.add_theme_constant_override("icon_max_width", T.px(20))
	item.pressed.connect(run)
	_body.add_child(item)
	return item


func _show_dialog(title_key: String) -> SettingsDialog:
	_close_dialog()
	_dialog = SettingsDialog.new(title_key)
	add_child(_dialog)
	_attach_feedback.call_deferred(_dialog.get_instance_id())
	return _dialog


## By id: the dialog may already be closed when the deferred call runs.
func _attach_feedback(id: int) -> void:
	var dialog := instance_from_id(id) as Node
	if is_instance_valid(dialog):
		ButtonFeedback.attach_tree(dialog, FeedbackService.ui_click, _reduced)


func _close_dialog() -> void:
	if is_instance_valid(_dialog):
		_dialog.close()
	_dialog = null


static func _error_key(code: String) -> String:
	match code:
		"OFFLINE", "NETWORK_ERROR": return "OS10_OFFLINE"
		"AUTH_REQUIRED", "UNAUTHORIZED": return "OS10_AUTH_REQUIRED"
		"FEATURE_DISABLED": return "OS10_DISABLED"
	return "OS10_REQUEST_FAILED"


static func _auth_error(code: String) -> String:
	match code:
		"INVALID_CREDENTIALS", "UNAUTHORIZED": return "OS28_ERR_INVALID_CREDENTIALS"
		"INVALID_PASSWORD", "WEAK_PASSWORD": return "OS28_ERR_PASSWORD_SHORT"
		"FEATURE_DISABLED": return "OS10_DISABLED"
		"OFFLINE", "NETWORK_ERROR": return "OS28_NETWORK_UNAVAILABLE"
		"SESSION_REVOKED": return "OS10_SESSION_EXPIRED"
		"PLAYER_SUSPENDED": return "OS43_ERR_ACCOUNT_SUSPENDED"
		"EMAIL_NOT_VERIFIED": return "OS52_ERR_NOT_VERIFIED"
		"EMAIL_IN_USE": return "OS52_ERR_IN_USE"
		"INVALID_REQUEST": return "OS52_ERR_EMAIL"
		"EMAIL_UNAVAILABLE": return "OS52_ERR_SEND"
		"RATE_LIMITED": return "OS52_ERR_RATE_LIMITED"
	return "OS10_REQUEST_FAILED"


func _reduced() -> bool:
	return T.reduced_motion()


# --- Layout ------------------------------------------------------------------------------------------

## Tablets keep the phone composition centered; the pad doubles as glow room.
func _fit_width() -> void:
	var side: int = T.px(5) + int(maxf(0.0, _scroll.size.x - MAX_CONTENT_WIDTH) * 0.5)
	for edge: String in ["left", "right"]:
		_pad.add_theme_constant_override("margin_" + edge, side)
	_pad.add_theme_constant_override("margin_top", T.px(6))
	_pad.add_theme_constant_override("margin_bottom", T.px(16))


func _apply_safe_rect(safe: Rect2, bounds: Rect2) -> void:
	super(safe, bounds)
	var edge: int = T.px(T.PAD_H - 3.0)
	_margin.add_theme_constant_override("margin_left", edge + ceili(maxf(0, safe.position.x)))
	_margin.add_theme_constant_override("margin_right", edge + ceili(maxf(0, bounds.end.x - safe.end.x)))
	_margin.add_theme_constant_override("margin_top", T.px(6) + ceili(maxf(0, safe.position.y)))
	_margin.add_theme_constant_override("margin_bottom", T.px(4) + ceili(maxf(0, bounds.end.y - safe.end.y)))


func refresh_cosmetic_background() -> void:
	super()
	if is_instance_valid(_backdrop):
		_backdrop.visible = not SettingsService.high_contrast
		_backdrop.sync_motion()
