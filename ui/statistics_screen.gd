extends SafeScreen

const CATEGORIES: Array[StringName] = [
	&"reaction", &"reflex", &"timing", &"color", &"shape", &"direction", &"memory", &"attention", &"logic",
]

var _filter: DurationSelector
var _details: VBoxContainer
var _analyzer := PerformanceAnalyzer.new()


func _ready() -> void:
	super()
	header("STATISTICS", SceneRouter.menu)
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
	var row: Dictionary = SaveService.store.statistics.snapshot(duration_ms)
	var profile: PlayerSkillProfile = _analyzer.profile(duration_ms)
	var total: int = int(row["runs"])
	var successes: int = int(row["successes"])
	var summary := GridContainer.new()
	summary.columns = 2
	summary.add_theme_constant_override("h_separation", 12)
	summary.add_theme_constant_override("v_separation", 12)
	_details.add_child(summary)
	_add_metric(summary, "BEST_SCORE", str(SaveService.store.best_for_duration(duration_ms)), &"trophy")
	_add_metric(summary, "STATS_TOTAL_RUNS", str(total), &"play")
	_add_metric(summary, "SUCCESS_RATE", "%d%%" % (roundi(profile.success_rate * 100.0) if profile.sample_count > 0 else 0), &"check")
	_add_metric(summary, "STATS_LONGEST_STREAK", str(row["streak"]), &"timer")
	if total == 0 and profile.sample_count == 0:
		_text(_details, "NO_STATISTICS_YET", DesignTokens.BODY, DesignTokens.TEXT_SECONDARY)
	var section := ArcadeCard.new()
	section.name = "RecentPerformanceCard"
	section.set_accent(DesignTokens.ACCENT)
	_details.add_child(section)
	var section_body := VBoxContainer.new()
	section.add_child(section_body)
	_text(section_body, "STATS_RECENT_CATEGORIES", DesignTokens.BODY, DesignTokens.TEXT_PRIMARY)
	var chart := ArcadeBarChart.new()
	chart.name = "ArcadeBarChart"
	var entries: Array[Dictionary] = []
	for category: StringName in CATEGORIES:
		var count: int = profile.category_count(category)
		if count == 0:
			continue
		entries.append({"label": tr("CATEGORY_" + String(category).to_upper()),
			"rate": profile.category_rate(category), "count": count})
	chart.set_entries(entries)
	if entries.is_empty():
		_text(section_body, "NO_STATISTICS_YET", DesignTokens.CAPTION, DesignTokens.TEXT_SECONDARY)
		chart.visible = false
	else:
		chart.custom_minimum_size.y = 420
	section_body.add_child(chart)
	if total > 0:
		_text(_details, tr("TOTAL_SUCCESSFUL_ROUNDS") % successes)
		_text(_details, tr("HIGHEST_LEVEL") % row["level"])
		_text(_details, tr("LONGEST_STREAK") % row["streak"])
	if row["best_reaction_usec"] >= 0:
		_text(_details, tr("BEST_REACTION_TIME") % roundi(row["best_reaction_usec"] / 1000.0))
	if row["reaction_count"] >= PerformanceAnalyzer.MIN_REACTION_SAMPLES:
		var mean: int = roundi(float(row["reaction_total_usec"]) / row["reaction_count"] / 1000.0)
		_text(_details, tr("AVERAGE_REACTION_TIME") % mean)
	_build_scores()


func _add_metric(parent: Container, title_key: String, value: String, icon: StringName) -> void:
	var metric := ArcadeMetricCard.new()
	metric.title_key = title_key
	metric.value_text = value
	metric.icon_name = icon
	metric.set_accent(DesignTokens.PRIMARY)
	parent.add_child(metric)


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
