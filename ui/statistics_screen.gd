extends SafeScreen

const CATEGORIES: Array[StringName] = [
	&"reaction", &"reflex", &"timing", &"color", &"shape", &"direction", &"memory", &"attention", &"logic",
]

var _filter: DurationSelector
var _details: VBoxContainer
var _analyzer := PerformanceAnalyzer.new()


func _ready() -> void:
	super()
	var header := HBoxContainer.new()
	content.add_child(header)
	var back: Button = button("ACTION_MENU", SceneRouter.menu)
	back.icon = ArcadeIcons.texture(&"back")
	back.expand_icon = true
	back.add_theme_constant_override("icon_max_width", 42)
	back.reparent(header, false)
	var heading: Label = label("STATISTICS", DesignTokens.HEADING)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.reparent(header, false)
	label("SELECT_DURATION", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
	_filter = DurationSelector.new()
	_filter.selected_ms = SaveService.store.round_duration_ms
	content.add_child(_filter)
	_filter.duration_changed.connect(_refresh)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	content.add_child(scroll)
	_details = VBoxContainer.new()
	_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_details)
	_analyzer.restore_profiles(SaveService.store.local_performance)
	_refresh(_filter.selected_ms)


func _notification(what: int) -> void:
	super(what)
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_instance_valid(_details):
		_refresh(_filter.selected_ms)


func _refresh(duration_ms: int) -> void:
	for child: Node in _details.get_children():
		_details.remove_child(child)
		child.queue_free()
	_build_scores()
	var row: Dictionary = SaveService.store.statistics.snapshot(duration_ms)
	var profile: PlayerSkillProfile = _analyzer.profile(duration_ms)
	if row["runs"] == 0 and profile.sample_count == 0:
		_text(_details, "NO_STATISTICS_YET", DesignTokens.BODY, DesignTokens.TEXT_SECONDARY)
		return
	if row["runs"] > 0:
		_text(_details, "STATS_RUNS_TITLE", DesignTokens.HEADING, DesignTokens.TEXT_PRIMARY)
		_text(_details, tr("TOTAL_RUNS") % row["runs"])
		_text(_details, tr("TOTAL_SUCCESSFUL_ROUNDS") % row["successes"])
		_text(_details, tr("HIGHEST_LEVEL") % row["level"])
		_text(_details, tr("LONGEST_STREAK") % row["streak"])
	if row["best_reaction_usec"] >= 0:
		_text(_details, tr("BEST_REACTION_TIME") % roundi(row["best_reaction_usec"] / 1000.0))
	if row["reaction_count"] >= PerformanceAnalyzer.MIN_REACTION_SAMPLES:
		var mean: int = roundi(float(row["reaction_total_usec"]) / row["reaction_count"] / 1000.0)
		_text(_details, tr("AVERAGE_REACTION_TIME") % mean)
	_build_categories(profile)


func _build_scores() -> void:
	_text(_details, "STATS_CLASSIC_RECORDS", DesignTokens.HEADING, DesignTokens.TEXT_PRIMARY)
	for duration_ms: int in RoundDuration.VALUES:
		var score: int = SaveService.store.best_for_duration(duration_ms)
		var caption: String = tr("BEST_FOR_DURATION") % [tr(RoundDuration.label_key(duration_ms)), score]
		_text(_details, caption, DesignTokens.BODY,
			DesignTokens.PRIMARY if duration_ms == _filter.selected_ms else DesignTokens.TEXT_SECONDARY)


func _build_categories(profile: PlayerSkillProfile) -> void:
	if profile.sample_count == 0:
		return
	_text(_details, "STATS_RECENT_CATEGORIES", DesignTokens.HEADING, DesignTokens.TEXT_PRIMARY)
	var strongest: StringName
	var best_rate: float = -1.0
	for category: StringName in CATEGORIES:
		var count: int = profile.category_count(category)
		if count == 0:
			continue
		var rate: float = profile.category_rate(category)
		var title: String = tr("CATEGORY_" + String(category).to_upper())
		_text(_details, tr("STATS_CATEGORY_ROW") % [title, roundi(rate * 100.0), count])
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.max_value = 100.0
		bar.value = rate * 100.0
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.custom_minimum_size.y = 18
		_details.add_child(bar)
		if count >= 3 and rate > best_rate:
			strongest = category
			best_rate = rate
	if not strongest.is_empty():
		_text(_details, tr("STRONGEST_CATEGORY") % tr("CATEGORY_" + String(strongest).to_upper()),
			DesignTokens.BODY, DesignTokens.PRIMARY)


func _text(parent: Control, value: String, font_size: int = DesignTokens.BODY, color: Color = DesignTokens.TEXT_SECONDARY) -> void:
	var item := Label.new()
	item.text = value
	item.add_theme_color_override("font_color", color)
	item.add_theme_font_size_override("font_size", font_size)
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(item)
