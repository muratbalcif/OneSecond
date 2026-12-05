extends SafeScreen

## Statistics redesign: trophy hero, Round Duration, 2x2 duration stats, compact Recent Category Performance,
## Classic Records as five cards, Gameplay Statistics grid and per-mode records. Every number comes from the
## local profile (SaveStore statistics/records, PerformanceAnalyzer, ProgressionService); calculations are the
## same as before, only the presentation changed.

const T = preload("res://ui/design_system/arena_premium_theme.gd")
const CATEGORIES: Array[StringName] = [
	&"reaction", &"reflex", &"timing", &"color", &"shape", &"direction", &"memory", &"attention", &"logic",
]
const ASSET_DIR: String = "res://assets/statistics/"
const PAD: float = 16.0
const GAP: float = 12.0

var _filter: DurationSelector
var _details: VBoxContainer
var _analyzer := PerformanceAnalyzer.new()
var _chart_open: bool = false


func _ready() -> void:
	super()
	GameModesKit.neon_background(self)
	var page := MarginContainer.new()
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var side: int = maxi(0, T.px(PAD) - INSET)
	page.add_theme_constant_override("margin_left", side)
	page.add_theme_constant_override("margin_right", side)
	content.add_child(page)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", T.px(8))
	page.add_child(column)
	column.add_child(_header())
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	column.add_child(scroll)
	var body := VBoxContainer.new()
	body.name = "StatisticsBody"
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", T.px(GAP))
	scroll.add_child(body)
	var hero := TextureRect.new()
	hero.name = "TrophyHero"
	hero.texture = _art("stats_trophy_hero")
	hero.custom_minimum_size.y = T.px(140)
	hero.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hero.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hero.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(hero)
	var duration := VBoxContainer.new()
	duration.mouse_filter = Control.MOUSE_FILTER_IGNORE
	duration.add_theme_constant_override("separation", T.px(8))
	body.add_child(duration)
	duration.add_child(_section_title("st_stopwatch", "GM_ROUND_DURATION", 17.0))
	_filter = PremiumDurationSelector.new()
	_filter.selected_ms = SaveService.store.round_duration_ms
	duration.add_child(_filter)
	for option: Node in _filter.get_children():
		(option as Control).custom_minimum_size.y = T.px(46)
	_filter.duration_changed.connect(_refresh)
	_details = VBoxContainer.new()
	_details.name = "Details"
	_details.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_details.add_theme_constant_override("separation", T.px(GAP))
	body.add_child(_details)
	_analyzer.restore_profiles(SaveService.store.local_performance)
	_refresh(_filter.selected_ms)


func _notification(what: int) -> void:
	super(what)
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_instance_valid(_details):
		_refresh(_filter.selected_ms)


func _header() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "PageHeader"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(GameModesKit.back_button(SceneRouter.menu, "ACTION_MENU"))
	var title: Label = T.label(self, "STATISTICS", T.GM_TYPE["screen_title"], T.GM_TEXT)
	var slanted := FontVariation.new()
	slanted.base_font = get_theme_default_font()
	slanted.variation_embolden = 1.1
	slanted.variation_transform = Transform2D(Vector2(1.0, 0.2), Vector2(0.0, 1.0), Vector2.ZERO)
	title.add_theme_font_override("font", slanted)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(title)
	# Decorative badge balancing the back button (not a control: it has no action of its own).
	var badge := Panel.new()
	badge.custom_minimum_size = Vector2.ONE * T.px(44)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var circle := StyleBoxFlat.new()
	circle.bg_color = Color("#1A1240")
	circle.border_color = T.GM_NEON_PURPLE
	circle.set_border_width_all(2)
	circle.set_corner_radius_all(T.px(22))
	circle.shadow_color = Color(T.GM_NEON_PURPLE, 0.45)
	circle.shadow_size = T.px(4)
	badge.add_theme_stylebox_override("panel", circle)
	var bars := _icon("st_bars", 26)
	badge.add_child(bars)
	bars.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	bars.position -= bars.custom_minimum_size * 0.5
	row.add_child(badge)
	return row


func _refresh(duration_ms: int) -> void:
	for child: Node in _details.get_children():
		_details.remove_child(child)
		child.queue_free()
	var row: Dictionary = SaveService.store.statistics.snapshot(duration_ms)
	var profile: PlayerSkillProfile = _analyzer.profile(duration_ms)
	var total: int = int(row["runs"])
	var summary := _grid("DurationStats")
	_tile(summary, "st_trophy", "BEST_SCORE", str(SaveService.store.best_for_duration(duration_ms)), T.GM_GOLD)
	_tile(summary, "st_play", "STATS_TOTAL_RUNS", str(total), T.GM_CYAN)
	_tile(summary, "st_target", "SUCCESS_RATE",
		"%d%%" % (roundi(profile.success_rate * 100.0) if profile.sample_count > 0 else 0), T.GM_PINK)
	_tile(summary, "st_flame", "STATS_LONGEST_STREAK", str(row["streak"]), Color("#FF9F43"))
	_details.add_child(summary)
	_reaction_strip(row)
	_recent_categories(profile)
	_classic_records(duration_ms)
	_lifetime()
	_mode_records()


## Highest level and reaction times for the selected duration; shown only once there is data for them.
func _reaction_strip(row: Dictionary) -> void:
	var cells: Array[Array] = []
	if int(row["runs"]) > 0:
		cells.append(["st_level", tr("HIGHEST_LEVEL"), row["level"], T.GM_MINT])
	if row["best_reaction_usec"] >= 0:
		cells.append(["st_reaction", tr("BEST_REACTION_TIME"), roundi(row["best_reaction_usec"] / 1000.0), T.GM_CYAN])
	if row["reaction_count"] >= PerformanceAnalyzer.MIN_REACTION_SAMPLES:
		cells.append(["st_clock", tr("AVERAGE_REACTION_TIME"),
			roundi(float(row["reaction_total_usec"]) / row["reaction_count"] / 1000.0), Color("#329DFF")])
	if cells.is_empty():
		return
	var strip := HBoxContainer.new()
	strip.name = "DurationDetails"
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_theme_constant_override("separation", T.px(8))
	_details.add_child(strip)
	for cell: Array in cells:
		var parts: PackedStringArray = ProgressionWidgets.split_stat(cell[1], cell[2])
		var card := GradientCard.new(T.gm_card(Color(cell[3], 0.7), T.GM_BORDER, 0.0, 14.0), Vector4(8, 8, 8, 8))
		card.accessibility_name = String(cell[1]) % cell[2]
		strip.add_child(card)
		var line := VBoxContainer.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_theme_constant_override("separation", 0)
		card.content.add_child(line)
		var value: Label = T.label(card, parts[1], 17, T.GM_TEXT, 1.0)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.add_child(value)
		var caption: Label = T.label(card, parts[0], 12, T.GM_TEXT_SECONDARY)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.add_child(caption)


## Compact purple card; with data it opens the category chart, without data it carries the single empty message.
func _recent_categories(profile: PlayerSkillProfile) -> void:
	var entries: Array[Dictionary] = []
	var strongest: StringName
	var best_rate: float = -1.0
	for category: StringName in CATEGORIES:
		var count: int = profile.category_count(category)
		if count == 0:
			continue
		var rate: float = profile.category_rate(category)
		entries.append({"label": tr("CATEGORY_" + String(category).to_upper()), "rate": rate, "count": count})
		if count >= 3 and rate > best_rate:
			strongest = category
			best_rate = rate
	var card := GradientCard.new({"radius": 18.0, "border_width": 1.3, "fill_a": Color("#2A1758"),
		"fill_b": Color("#171338"), "gradient_angle": 0.0, "border_a": Color("#C084FC"), "border_b": T.GM_PURPLE,
		"glow_color": Color(T.GM_NEON_PURPLE, 0.4), "glow_size": 7.0, "inner_glow": 0.3}, Vector4(14, 12, 12, 12))
	card.name = "RecentPerformanceCard"
	_details.add_child(card)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", T.px(10))
	card.content.add_child(stack)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(12))
	stack.add_child(row)
	row.add_child(_icon("st_bars", 34))
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.add_theme_constant_override("separation", 0)
	row.add_child(lines)
	var title: Label = T.label(card, "STATS_RECENT_CATEGORIES", 15.5, T.GM_TEXT, 0.9)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lines.add_child(title)
	var subtitle_text: String = "NO_STATISTICS_YET"
	if not strongest.is_empty():
		subtitle_text = tr("STRONGEST_CATEGORY") % tr("CATEGORY_" + String(strongest).to_upper())
	elif not entries.is_empty():
		subtitle_text = tr("STATS_CATEGORY_ROW") % [entries[0]["label"], roundi(entries[0]["rate"] * 100.0), entries[0]["count"]]
	var subtitle: Label = T.label(card, subtitle_text, 12.5, T.GM_TEXT_SECONDARY)
	subtitle.name = "Subtitle"
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lines.add_child(subtitle)
	var chart := ArcadeBarChart.new()
	chart.name = "ArcadeBarChart"
	chart.set_entries(entries)
	chart.custom_minimum_size.y = 420
	chart.visible = false
	stack.add_child(chart)
	if entries.is_empty():
		return
	var chevron := _icon("", 20)
	chevron.texture = T.gm_texture("chevron_right")
	chevron.modulate = Color("#D8B4FE")
	row.add_child(chevron)
	card.make_pressable("STATS_RECENT_CATEGORIES", 18.0)
	card.pressed.connect(func() -> void:
		_chart_open = not _chart_open
		chart.visible = _chart_open
		chevron.rotation_degrees = 90.0 if _chart_open else 0.0)
	chevron.pivot_offset = chevron.custom_minimum_size * 0.5
	chart.visible = _chart_open
	chevron.rotation_degrees = 90.0 if _chart_open else 0.0


## Classic best per duration as five cards; the selected duration is highlighted.
func _classic_records(selected_ms: int) -> void:
	_details.add_child(_section_title("st_crown", "STATS_CLASSIC_RECORDS"))
	var row := HBoxContainer.new()
	row.name = "ClassicRecords"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(8))
	_details.add_child(row)
	for duration_ms: int in RoundDuration.VALUES:
		var selected: bool = duration_ms == selected_ms
		var score: int = SaveService.store.best_for_duration(duration_ms)
		var card := GradientCard.new(_record_style(selected), Vector4(4, 8, 4, 8))
		card.name = "Record_%d" % duration_ms
		card.accessibility_name = tr("BEST_FOR_DURATION") % [tr(RoundDuration.label_key(duration_ms)), score]
		row.add_child(card)
		var cell := VBoxContainer.new()
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_theme_constant_override("separation", 0)
		card.content.add_child(cell)
		var label: Label = T.label(card, RoundDuration.label_key(duration_ms), 13, T.GM_TEXT_SECONDARY, 0.4)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(label)
		var value: Label = T.label(card, str(score), 19, T.GM_MINT_LIGHT if selected else T.GM_TEXT, 1.0)
		value.name = "Value"
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		value.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		cell.add_child(value)


func _record_style(selected: bool) -> Dictionary:
	if selected:
		return {"radius": 12.0, "border_width": 1.4, "fill_a": Color("#0F3B39"), "fill_b": Color("#0C2A2C"),
			"border_a": T.GM_MINT, "border_b": T.GM_MINT_LIGHT, "glow_color": Color(T.GM_MINT, 0.4), "glow_size": 5.0}
	return {"radius": 12.0, "border_width": 1.0, "fill_a": T.GM_SURFACE, "fill_b": T.GM_SURFACE.darkened(0.15),
		"border_a": Color("#343B61"), "border_b": Color("#343B61"), "glow_size": 0.0}


## Lifetime totals (OS-31 §16) in a two-column grid.
func _lifetime() -> void:
	var data: Dictionary = ProgressionService.progression.data
	var profile: Dictionary = data["profile"]
	_details.add_child(_section_title("st_gamepad", "PROG_PROFILE_STATS"))
	var grid := _grid("LifetimeStats")
	_details.add_child(grid)
	var tiles: Array[Array] = [
		["total_completed_runs", "st_play", T.GM_CYAN], ["total_successful_rounds", "st_check", T.GM_MINT],
		["total_failed_rounds", "st_cross", T.GM_PINK], ["longest_correct_streak", "st_bolt", T.GM_GOLD],
		["longest_daily_streak", "st_flame", Color("#FF9F43")], ["completed_daily_challenges", "st_calendar", T.GM_CYAN],
		["completed_weekly_challenges", "st_medal", T.GM_GOLD],
	]
	for tile: Array in tiles:
		var key: String = tile[0]
		_format_tile(grid, tile[1], tr("PROG_PROFILE_" + key.to_upper()), profile[key], tile[2])
	var elapsed: int = floori(float(profile["total_active_playtime_ms"]) / 1000.0)
	var minutes: Array = [floori(float(elapsed) / 60.0), elapsed % 60]
	# Same minutes/seconds as before, written m:ss so it fits the tile.
	var playtime: GradientCard = _tile(grid, "st_clock", ProgressionWidgets.split_stat(tr("PROG_PLAYTIME"), minutes)[0],
		"%d:%02d" % minutes, Color("#329DFF"))
	playtime.accessibility_name = tr("PROG_PLAYTIME") % minutes
	_format_tile(grid, "st_star", tr("PROG_ACHIEVEMENT_TOTAL"), data["unlocked_achievements"].size(), T.GM_NEON_PURPLE)


## Records of the other modes, one compact card per mode with its own icon.
func _mode_records() -> void:
	var registry: MiniGameRegistry = (load("res://data/game_rules.tres") as GameRules).registry
	_details.add_child(_section_title("st_trophy", "PROG_MODE_RECORDS"))
	var records := VBoxContainer.new()
	records.name = "ModeRecords"
	records.mouse_filter = Control.MOUSE_FILTER_IGNORE
	records.add_theme_constant_override("separation", T.px(8))
	_details.add_child(records)
	for definition: GameModeDefinition in GameModeRegistry.CATALOG:
		if not definition.record_eligible:
			continue
		var mode: StringName = definition.id
		var accents: Array = T.gm_accents(mode)
		var card := GradientCard.new(T.gm_card(accents[0], accents[1], 0.0, 16.0), Vector4(10, 8, 10, 8))
		records.add_child(card)
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", T.px(10))
		card.content.add_child(row)
		var art := _icon("", 36)
		art.texture = T.gm_texture("icon_" + String(mode))
		row.add_child(art)
		var lines := VBoxContainer.new()
		lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lines.add_theme_constant_override("separation", T.px(4))
		row.add_child(lines)
		lines.add_child(T.label(card, String(definition.name_key), 15, T.GM_TEXT, 0.9))
		var chips := HFlowContainer.new()
		chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chips.add_theme_constant_override("h_separation", T.px(6))
		chips.add_theme_constant_override("v_separation", T.px(6))
		lines.add_child(chips)
		for duration: int in definition.supported_durations:
			var duration_label: String = tr(RoundDuration.label_key(duration))
			if definition.category_required:
				for category: StringName in GameModeRegistry.categories(registry):
					var best: int = SaveService.store.best_for_mode(mode, duration, category)
					if best > 0:
						_chip(chips, tr("PROG_CATEGORY_RECORD") % [tr(ModePresentation.category_key(category)),
							duration_label, best], true)
			else:
				var best: int = SaveService.store.best_for_mode(mode, duration)
				_chip(chips, "%s · %d" % [duration_label, best], best > 0)
		if chips.get_child_count() == 0:
			_chip(chips, "—", false)


func _chip(parent: Container, text: String, earned: bool) -> void:
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var face := StyleBoxFlat.new()
	face.bg_color = Color("#2A2618") if earned else T.GM_SURFACE
	face.border_color = Color(T.GM_GOLD, 0.55) if earned else Color("#343B61")
	face.set_border_width_all(maxi(2, T.px(0.8)))
	face.set_corner_radius_all(T.px(10))
	face.content_margin_left = T.px(8)
	face.content_margin_right = T.px(8)
	face.content_margin_top = T.px(2)
	face.content_margin_bottom = T.px(2)
	chip.add_theme_stylebox_override("panel", face)
	chip.add_child(T.label(chip, text, 12, T.GM_GOLD if earned else T.GM_TEXT_SECONDARY, 0.5))
	parent.add_child(chip)


func _grid(node_name: String) -> GridContainer:
	var grid := GridContainer.new()
	grid.name = node_name
	grid.columns = 2
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	grid.add_theme_constant_override("h_separation", T.px(GAP))
	grid.add_theme_constant_override("v_separation", T.px(GAP))
	return grid


## Value and label from one localized "Label: %d" format, so EN/TR keys stay the source of truth.
func _format_tile(parent: Container, glyph: String, format: String, value: Variant, accent: Color) -> void:
	var parts: PackedStringArray = ProgressionWidgets.split_stat(format, value)
	var tile: GradientCard = _tile(parent, glyph, parts[0], parts[1], accent)
	tile.accessibility_name = format % value


func _tile(parent: Container, glyph: String, label_text: String, value_text: String, accent: Color) -> GradientCard:
	var tile := GradientCard.new(T.gm_card(Color(accent, 0.85), Color("#2DD4BF").lerp(accent, 0.35), 0.16, 18.0),
		Vector4(12, 10, 10, 10))
	tile.name = "StatTile"
	tile.custom_minimum_size.y = T.px(70)
	tile.accessibility_name = "%s %s" % [tr(label_text), value_text]
	parent.add_child(tile)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(10))
	tile.content.add_child(row)
	row.add_child(_icon(glyph, 38))
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_theme_constant_override("separation", 0)
	row.add_child(lines)
	var value: Label = T.label(tile, value_text, 28.0 if value_text.length() <= 6 else 20.0, T.GM_TEXT, 1.0)
	value.name = "Value"
	value.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	ArcadeTypography.use_tabular(value)
	lines.add_child(value)
	var caption: Label = T.label(tile, label_text, 12.5, T.GM_TEXT_SECONDARY)
	caption.name = "Label"
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lines.add_child(caption)
	return tile


func _section_title(glyph: String, key: String, logical_size: float = 20.0) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", T.px(8))
	row.add_child(_icon(glyph, logical_size + 6.0))
	var title: Label = T.label(self, key, logical_size, T.GM_TEXT, 1.0)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(title)
	return row


func _icon(id: String, logical_edge: float) -> TextureRect:
	var art: TextureRect = T.icon("", logical_edge)
	art.name = "Icon_" + id
	art.texture = _art(id)
	return art


func _art(id: String) -> Texture2D:
	var path: String = ASSET_DIR + id + ".svg"
	return ResourceLoader.load(path) as Texture2D if ResourceLoader.exists(path) else null
