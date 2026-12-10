class_name SupportPages
extends RefCounted

## OS-45 Support Center pages, built into SettingsScreen with its own building blocks (sections, rows, neon
## buttons). Help & FAQ is bundled and offline; Contact Us / My Requests talk to /support/* when available.

const T = preload("res://ui/design_system/arena_premium_theme.gd")
const LOGO: String = "res://assets/branding/app_icon.svg"


# --- Help & FAQ --------------------------------------------------------------------------------------

static func help(screen: SettingsScreen) -> void:
	var search: Dictionary = AuthWidgets.labeled_field(screen._body, "OS45_FAQ_SEARCH", "OS45_FAQ_SEARCH_HINT", 64)
	var field := search["field"] as LineEdit
	field.name = "FaqSearch"
	var results := VBoxContainer.new()
	results.name = "FaqResults"
	results.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	results.add_theme_constant_override("separation", T.px(13))
	screen._body.add_child(results)
	_fill_faq(screen, results, "")
	field.text_changed.connect(func(text: String) -> void: _fill_faq(screen, results, text))
	var more := screen._section("lifebuoy", "OS45_STILL_NEED_HELP", T.TEXT)
	screen._row(more, "envelope", "OS31_CONTACT_US").pressed.connect(screen._open.bind(&"contact"))
	screen._row(more, "docs", "OS45_MY_REQUESTS").pressed.connect(screen._open.bind(&"tickets"))
	var tutorial := screen._row(more, "tutorial", "OS32_REPLAY_TUTORIAL")
	tutorial.name = "Row_tutorial"
	tutorial.pressed.connect(SceneRouter.tutorial)


static func _fill_faq(screen: SettingsScreen, results: VBoxContainer, query: String) -> void:
	for child: Node in results.get_children():
		results.remove_child(child)
		child.queue_free()
	var found: Dictionary = SupportFaq.search(query)
	if found.is_empty():
		var empty := T.label(screen, "OS45_FAQ_NO_RESULTS", 13.5, T.TEXT_SECONDARY)
		empty.name = "FaqEmpty"
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		results.add_child(empty)
		return
	for category: String in found:
		var section := SettingsSection.new(str(SupportFaq.CATEGORIES[category]["icon"]), SupportFaq.category_key(category), T.PURPLE_LIGHT)
		results.add_child(section)
		for entry: Dictionary in found[category]:
			var row := section.add_row(SettingsRow.new("docs", entry["q"], SettingsRow.Kind.ACTION)) as SettingsRow
			row.with_subtitle(entry["a"])
			screen._static(row)


# --- Contact Us ---------------------------------------------------------------------------------------

## Draft lives on the screen so a failed send never loses what the player typed.
static func contact(screen: SettingsScreen) -> void:
	if not _gate(screen):
		return
	var draft: Dictionary = screen.support_draft
	var form := screen._section("envelope", "OS45_NEW_REQUEST", T.PURPLE_LIGHT)
	var category := screen._row(form, "choices", "OS45_CATEGORY")
	category.name = "Row_category"
	category.with_value(SupportClient.category_key(str(draft.get("category", ""))) if draft.has("category") else "OS45_CHOOSE")
	category.pressed.connect(func() -> void:
		var dialog := screen._show_dialog("OS45_CATEGORY")
		var choices: Array = []
		for key: String in SupportClient.CATEGORIES:
			choices.append([SupportClient.category_key(key), key])
		dialog.options(choices, str(draft.get("category", "")), func(value: String) -> void:
			draft["category"] = value
			category.with_value(SupportClient.category_key(value))))
	var subject := AuthWidgets.labeled_field(screen._body, "OS45_SUBJECT", "OS45_SUBJECT_HINT", SupportClient.SUBJECT_MAX, &"challenges")
	(subject["field"] as LineEdit).name = "SubjectField"
	(subject["field"] as LineEdit).text = str(draft.get("subject", ""))
	(subject["field"] as LineEdit).text_changed.connect(func(text: String) -> void: draft["subject"] = text)
	var description := _text_area(screen, "DescriptionField", "OS45_DESCRIPTION_HINT", SupportClient.DESCRIPTION_MAX)
	description.text = str(draft.get("description", ""))
	description.text_changed.connect(func() -> void: draft["description"] = description.text)
	var extras := screen._section("choices", "OS45_OPTIONAL", T.TEXT)
	var attach := screen._row(extras, "copy", "OS45_ATTACH_SCREENSHOT", SettingsRow.Kind.ACTION)
	attach.name = "Row_screenshot"
	_show_attachment(attach, draft)
	if not DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		attach.with_status("OS32_UNAVAILABLE", T.TEXT_MUTED)
		attach.set_enabled(false)
	attach.pressed.connect(func() -> void: _pick_screenshot(screen, attach, draft))
	var diagnostics := screen._toggle(extras, "info", "OS45_SHARE_DIAGNOSTICS", bool(draft.get("diagnostics", false)),
		func(on: bool) -> void: draft["diagnostics"] = on)
	diagnostics.name = "Row_diagnostics"
	diagnostics.with_subtitle("OS45_SHARE_DIAGNOSTICS_HINT")
	screen._info("OS45_NO_SECRETS", T.WARNING)
	var status := screen._status_label()
	var send := screen._primary("OS45_SEND", func() -> void: pass)
	send.pressed.connect(func() -> void: _send(screen, send, status))
	screen._secondary("OS45_MY_REQUESTS", screen._open.bind(&"tickets"))


static func _send(screen: SettingsScreen, send: NeonButton, status: Label) -> void:
	var draft: Dictionary = screen.support_draft
	var problem: String = SupportClient.validate(str(draft.get("category", "")), str(draft.get("subject", "")),
		str(draft.get("description", "")))
	if not problem.is_empty():
		status.add_theme_color_override("font_color", T.DANGER)
		status.text = problem
		return
	var generation: int = screen._generation
	screen._busy = true
	send.disabled = true
	status.add_theme_color_override("font_color", T.CYAN)
	status.text = "OS45_SENDING"
	var screenshot: PackedByteArray = draft.get("screenshot", PackedByteArray())
	var reply: OnlineHttp.Reply = await SupportClient.create(SupportClient.ticket_payload(str(draft["category"]),
		str(draft["subject"]), str(draft["description"]), screenshot, bool(draft.get("diagnostics", false))))
	if generation != screen._generation or not is_instance_valid(screen):
		return
	screen._busy = false
	send.disabled = false
	if reply.ok() and reply.data is Dictionary:
		screen.support_draft = {}
		screen.support_ticket_id = str((reply.data as Dictionary).get("id", ""))
		screen._open(&"ticket")
		return
	status.add_theme_color_override("font_color", T.DANGER)
	status.text = SupportClient.error_key(reply)


static func _show_attachment(row: SettingsRow, draft: Dictionary) -> void:
	var attached: bool = not (draft.get("screenshot", PackedByteArray()) as PackedByteArray).is_empty()
	row.with_subtitle("OS45_SCREENSHOT_ATTACHED" if attached else "OS45_SCREENSHOT_HINT")
	row.with_value("OS45_REMOVE" if attached else "", T.DANGER)


static func _pick_screenshot(screen: SettingsScreen, row: SettingsRow, draft: Dictionary) -> void:
	if not (draft.get("screenshot", PackedByteArray()) as PackedByteArray).is_empty():
		draft.erase("screenshot")
		_show_attachment(row, draft)
		return
	DisplayServer.file_dialog_show(TranslationServer.translate("OS45_ATTACH_SCREENSHOT"), "", "", false,
		DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, PackedStringArray(["*.png, *.jpg, *.jpeg ; Images"]),
		func(ok: bool, paths: PackedStringArray, _filter: int) -> void:
			if not ok or paths.is_empty() or not is_instance_valid(row):
				return
			var prepared: PackedByteArray = SupportClient.prepare_screenshot(FileAccess.get_file_as_bytes(paths[0]))
			if prepared.is_empty():
				row.with_subtitle("OS45_ERR_ATTACHMENT")
				return
			draft["screenshot"] = prepared
			_show_attachment(row, draft))


# --- My Requests --------------------------------------------------------------------------------------

static func tickets(screen: SettingsScreen) -> void:
	if not _gate(screen):
		return
	var loading := screen._info("OS45_LOADING")
	var generation: int = screen._generation
	var reply: OnlineHttp.Reply = await SupportClient.list()
	if not is_instance_valid(screen) or generation != screen._generation:
		return
	loading.queue_free()
	if not reply.ok() or not reply.data is Dictionary:
		screen._info(SupportClient.error_key(reply), T.DANGER).name = "TicketsError"
		screen._secondary("OS45_RETRY", screen._open.bind(&"tickets"))
		return
	var items: Array = (reply.data as Dictionary).get("items", [])
	if items.is_empty():
		screen._info("OS45_NO_REQUESTS").name = "TicketsEmpty"
		screen._primary("OS45_NEW_REQUEST", screen._open.bind(&"contact"))
		return
	var list := screen._section("docs", "OS45_MY_REQUESTS", T.PURPLE_LIGHT)
	for item: Variant in items:
		if not item is Dictionary:
			continue
		var ticket: Dictionary = item
		var row := screen._row(list, "envelope", "")
		row.name = "Ticket_" + str(ticket.get("id", ""))
		row.title_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		row.title_label.text = str(ticket.get("subject", ""))
		var meta: String = "%s · %s" % [TranslationServer.translate(SupportClient.category_key(str(ticket.get("category", "")))),
			_date(str(ticket.get("updated_at", "")))]
		if ticket.get("has_unread_reply", false):
			meta = TranslationServer.translate("OS45_NEW_REPLY") + " · " + meta
		row.with_subtitle(meta, false)
		var state: String = str(ticket.get("status", ""))
		row.with_status(SupportClient.status_key(state), SupportClient.status_color(state))
		var id: String = str(ticket.get("id", ""))
		row.pressed.connect(func() -> void:
			screen.support_ticket_id = id
			screen._open(&"ticket"))
	screen._primary("OS45_NEW_REQUEST", screen._open.bind(&"contact"))


static func ticket(screen: SettingsScreen) -> void:
	if not _gate(screen):
		return
	if screen.support_ticket_id.is_empty():
		screen._info("OS45_ERR_NOT_FOUND")
		screen._secondary("OS45_MY_REQUESTS", screen._open.bind(&"tickets"))
		return
	var loading := screen._info("OS45_LOADING")
	var generation: int = screen._generation
	var reply: OnlineHttp.Reply = await SupportClient.detail(screen.support_ticket_id)
	if not is_instance_valid(screen) or generation != screen._generation:
		return
	loading.queue_free()
	if not reply.ok() or not reply.data is Dictionary:
		screen._info(SupportClient.error_key(reply), T.DANGER).name = "TicketError"
		screen._secondary("OS45_RETRY", screen._open.bind(&"ticket"))
		return
	var data: Dictionary = reply.data
	var state: String = str(data.get("status", ""))
	var head := screen._section("envelope", SupportClient.category_key(str(data.get("category", ""))), T.PURPLE_LIGHT)
	var subject := screen._row(head, "docs", "", SettingsRow.Kind.ACTION)
	subject.name = "Row_subject"
	subject.title_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	subject.title_label.text = str(data.get("subject", ""))
	subject.with_status(SupportClient.status_key(state), SupportClient.status_color(state))
	subject.with_subtitle(TranslationServer.translate("OS45_OPENED_ON") % _date(str(data.get("created_at", ""))), false)
	screen._static(subject)
	var thread := VBoxContainer.new()
	thread.name = "Conversation"
	thread.add_theme_constant_override("separation", T.px(8))
	screen._body.add_child(thread)
	for message: Variant in data.get("messages", []):
		if message is Dictionary:
			thread.add_child(_bubble(screen, message))
	var history := screen._section("restore", "OS45_STATUS_HISTORY", T.TEXT)
	for event: Variant in data.get("status_history", []):
		if event is Dictionary:
			var step := screen._row(history, "check_badge", SupportClient.status_key(str((event as Dictionary).get("status", ""))),
				SettingsRow.Kind.ACTION).with_subtitle(_date(str((event as Dictionary).get("at", ""))), false)
			screen._static(step)
	if state == "CLOSED":
		screen._info("OS45_CLOSED_HINT")
		screen._primary("OS45_NEW_REQUEST", screen._open.bind(&"contact"))
		return
	var answer := _text_area(screen, "ReplyField", "OS45_REPLY_HINT", SupportClient.DESCRIPTION_MAX)
	var status := screen._status_label()
	var send := screen._primary("OS45_SEND_REPLY", func() -> void: pass)
	send.pressed.connect(func() -> void:
		if answer.text.strip_edges().is_empty():
			status.text = "OS45_ERR_MESSAGE"
			return
		send.disabled = true
		status.text = "OS45_SENDING"
		var sent: OnlineHttp.Reply = await SupportClient.reply(screen.support_ticket_id, answer.text)
		if not is_instance_valid(screen) or generation != screen._generation:
			return
		send.disabled = false
		if sent.ok():
			screen._open(&"ticket")
		else:
			status.text = SupportClient.error_key(sent))
	screen._secondary("OS45_CLOSE_REQUEST", func() -> void:
		var dialog := screen._show_dialog("OS45_CLOSE_REQUEST")
		dialog.message("OS45_CLOSE_CONFIRM")
		dialog.button("OS45_CLOSE_REQUEST", true, func() -> void:
			screen._close_dialog()
			var closed: OnlineHttp.Reply = await SupportClient.close(screen.support_ticket_id)
			if is_instance_valid(screen) and generation == screen._generation:
				if closed.ok():
					screen._open(&"ticket")
				else:
					status.text = SupportClient.error_key(closed))
		dialog.button("OS10_CANCEL", false, screen._close_dialog))


static func _bubble(screen: SettingsScreen, message: Dictionary) -> PanelContainer:
	var mine: bool = str(message.get("author", "")) == "player"
	var card := PanelContainer.new()
	card.name = "Message"
	var face := StyleBoxFlat.new()
	face.bg_color = T.SURFACE_PURPLE if mine else T.SURFACE_CYAN
	face.border_color = Color(T.PURPLE_LIGHT if mine else T.CYAN, 0.55)
	face.set_border_width_all(2)
	face.set_corner_radius_all(T.px(16))
	face.set_content_margin_all(T.px(12))
	card.add_theme_stylebox_override("panel", face)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", T.px(4))
	card.add_child(column)
	var who := T.label(screen, "", 12.5, T.PURPLE_LIGHT if mine else T.CYAN)
	who.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	who.text = "%s · %s" % [TranslationServer.translate("OS45_YOU" if mine else "OS45_SUPPORT_TEAM"), _date(str(message.get("created_at", "")))]
	column.add_child(who)
	var body := T.label(screen, "", 14, T.TEXT)
	body.name = "Body"
	body.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.text = str(message.get("body", ""))
	column.add_child(body)
	if not (message.get("attachments", []) as Array).is_empty():
		column.add_child(T.label(screen, "OS45_SCREENSHOT_ATTACHED", 12, T.TEXT_MUTED))
	return card


# --- Privacy, About -----------------------------------------------------------------------------------

static func data_collection(screen: SettingsScreen) -> void:
	for index: int in range(1, 6):
		var section := screen._section(["privacy", "devices", "cloud_check", "bell", "trash"][index - 1], "OS45_DATA_%d_TITLE" % index, T.PURPLE_LIGHT)
		var row := screen._row(section, "info", "OS45_DATA_%d_BODY" % index, SettingsRow.Kind.ACTION)
		row.title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		screen._static(row)


static func att_status_key() -> String:
	var consent: ConsentService = MonetizationService.consent
	var state: String = consent.att_authorization if consent != null else "NOT_APPLICABLE"
	return "OS45_ATT_" + state


static func licenses(screen: SettingsScreen) -> void:
	var section := screen._section("docs", "OS32_LICENSES", T.PURPLE_LIGHT)
	var row := screen._row(section, "docs", "ABOUT_LICENSES", SettingsRow.Kind.ACTION)
	row.title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	screen._static(row)
	var engine := screen._row(section, "gamepad", "OS45_ENGINE_LICENSE", SettingsRow.Kind.ACTION)
	engine.with_subtitle(Engine.get_license_text().left(600), false)
	screen._static(engine)


static func logo(screen: SettingsScreen) -> void:
	var image := TextureRect.new()
	image.name = "Logo"
	image.texture = load(LOGO) as Texture2D
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.custom_minimum_size = Vector2.ONE * T.px(84)
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen._body.add_child(image)


static func store_url() -> String:
	var key: String = "application/config/ios_store_url" if OS.get_name() == "iOS" else "application/config/android_store_url"
	return str(ProjectSettings.get_setting(key, "")).strip_edges()


# --- helpers ------------------------------------------------------------------------------------------

## Open to everyone; only explains when online services are off. Guests are told requests stay with this device.
static func _gate(screen: SettingsScreen) -> bool:
	if not SupportClient.available():
		screen._info("OS45_ERR_UNAVAILABLE").name = "SupportUnavailable"
		screen._secondary("OS31_HELP_FAQ", screen._open.bind(&"help"))
		return false
	if not SupportClient.signed_in() or OnlineService.is_guest_session():
		screen._info("OS45_GUEST_NOTE").name = "SupportGuestNote"
	return true


static func _text_area(screen: SettingsScreen, node_name: String, placeholder: String, max_length: int) -> TextEdit:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", AuthWidgets._field_face(false))
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	screen._body.add_child(card)
	var area := TextEdit.new()
	area.name = node_name
	area.placeholder_text = placeholder
	area.accessibility_name = TranslationServer.translate(placeholder)
	area.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	area.custom_minimum_size.y = T.px(140)
	area.add_theme_font_size_override("font_size", T.px(15))
	area.add_theme_color_override("font_color", T.TEXT)
	area.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	area.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	area.text_changed.connect(func() -> void:
		if area.text.length() > max_length:
			area.text = area.text.left(max_length)
			area.set_caret_column(area.get_line(area.get_line_count() - 1).length(), false, 0))
	card.add_child(area)
	return area


static func _date(iso: String) -> String:
	if iso.length() < 10:
		return ""
	var unix: int = Time.get_unix_time_from_datetime_string(iso.left(19))
	return Time.get_datetime_string_from_unix_time(unix + int(Time.get_time_zone_from_system().get("bias", 0)) * 60, true).left(16)
