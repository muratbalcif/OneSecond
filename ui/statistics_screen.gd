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
	_build_lifetime()
	_build_mode_records()


## Lifetime totals and per-mode records, moved here from the Profile page (OS-31 §16).
func _build_lifetime() -> void:
	var data: Dictionary = ProgressionService.progression.data
	var profile: Dictionary = data["profile"]
	_text(_details, "PROG_PROFILE_STATS", DesignTokens.HEADING, DesignTokens.TEXT_PRIMARY)
	var grid := GridContainer.new()
	grid.name = "LifetimeStats"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	_details.add_child(grid)
	var bold := FontVariation.new()
	bold.base_font = grid.get_theme_default_font()
	bold.variation_embolden = 0.8
	var icons: Dictionary = {
		"total_completed_runs": &"play", "total_successful_rounds": &"check", "total_failed_rounds": &"target",
		"longest_correct_streak": &"bolt", "longest_daily_streak": &"calendar",
		"completed_daily_challenges": &"calendar", "completed_weekly_challenges": &"trophy",
	}
	for key: String in icons:
		ProgressionWidgets.stat_tile(grid, tr("PROG_PROFILE_" + key.to_upper()), profile[key], icons[key],
			DesignTokens.TEXT_PRIMARY, bold)
	var elapsed: int = floori(float(profile["total_active_playtime_ms"]) / 1000.0)
	ProgressionWidgets.stat_tile(grid, tr("PROG_PLAYTIME"), [floori(float(elapsed) / 60.0), elapsed % 60], &"clock",
		DesignTokens.TEXT_PRIMARY, bold)
	ProgressionWidgets.stat_tile(grid, tr("PROG_ACHIEVEMENT_TOTAL"), data["unlocked_achievements"].size(), &"trophy",
		DesignTokens.REWARD, bold)


func _build_mode_records() -> void:
	var registry: MiniGameRegistry = (load("res://data/game_rules.tres") as GameRules).registry
	_text(_details, "PROG_MODE_RECORDS", DesignTokens.HEADING, DesignTokens.TEXT_PRIMARY)
	var records := VBoxContainer.new()
	records.name = "ModeRecords"
	records.add_theme_constant_override("separation", 20)
	_details.add_child(records)
	for definition: GameModeDefinition in GameModeRegistry.CATALOG:
		if not definition.record_eligible:
			continue
		var mode: StringName = definition.id
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 20)
		records.add_child(row)
		var art := TextureRect.new()
		art.texture = load("res://assets/modes/icon_%s.svg" % mode) as Texture2D
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		art.custom_minimum_size = Vector2(80, 80)
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(art)
		var lines := VBoxContainer.new()
		lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lines.add_theme_constant_override("separation", 8)
		row.add_child(lines)
		_text(lines, String(definition.name_key), 36, DesignTokens.TEXT_PRIMARY)
		var chips := HFlowContainer.new()
		chips.add_theme_constant_override("h_separation", 10)
		chips.add_theme_constant_override("v_separation", 10)
		lines.add_child(chips)
		for duration: int in definition.supported_durations:
			var duration_label: String = tr(RoundDuration.label_key(duration))
			if definition.category_required:
				for category: StringName in GameModeRegistry.categories(registry):
					var best: int = SaveService.store.best_for_mode(mode, duration, category)
					if best > 0:
						ProgressionWidgets.pill(chips, tr("PROG_CATEGORY_RECORD") % [
							tr(ModePresentation.category_key(category)), duration_label, best,
						], DesignTokens.REWARD)
			else:
				var best: int = SaveService.store.best_for_mode(mode, duration)
				ProgressionWidgets.pill(chips, "%s · %d" % [duration_label, best],
					DesignTokens.REWARD if best > 0 else DesignTokens.TEXT_SECONDARY)
		if chips.get_child_count() == 0:
			ProgressionWidgets.pill(chips, "—", DesignTokens.TEXT_SECONDARY)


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
