class_name MenuScreen
extends SafeScreen

enum Page { MENU, GAME_OVER, SETTINGS }

@export var page: Page
var run_score: int
var failure_reason: StringName
var run_configuration: RunConfiguration
var run_performance: RunPerformance
var _score_label: Label
var _best_label: Label
var _results_label: Label


func _ready() -> void:
	super()
	spacer()
	match page:
		Page.MENU:
			label("APP_TITLE", 146)
			label("MENU_TAGLINE", 44, Color("#79A9FF"))
			_best_label = label("", 46, Color("#79E8B0"))
			spacer()
			var selector := DurationSelector.new()
			selector.selected_ms = SaveService.store.round_duration_ms
			selector.duration_selected.connect(_on_duration_selected)
			content.add_child(selector)
			var play_key: String = "ACTION_PLAY_PRACTICE" if SettingsService.adaptive_practice else "ACTION_PLAY"
			button(play_key, SceneRouter.play, true)
			button("ACTION_SETTINGS", SceneRouter.settings)
		Page.GAME_OVER:
			label("GAME_OVER_TITLE", 105)
			label(failure_reason, 46, Color("#FF647C"))
			_score_label = label("", 100)
			_best_label = label("", 46, Color("#79E8B0"))
			_results_label = label("", 38)
			spacer()
			button("ACTION_RESTART", _restart, true)
			button("ACTION_MENU", SceneRouter.menu)
		Page.SETTINGS:
			label("ACTION_SETTINGS", 104)
			spacer()
			label("SETTINGS_LANGUAGE")
			var languages := OptionButton.new()
			languages.custom_minimum_size.y = 132
			languages.fit_to_longest_item = false
			languages.add_item("LANGUAGE_EN")
			languages.add_item("LANGUAGE_TR")
			languages.select(1 if SaveService.store.language == "tr" else 0)
			languages.item_selected.connect(_set_language)
			content.add_child(languages)
			var sound := button("SETTINGS_SOUND", _toggle_sound)
			sound.toggle_mode = true
			sound.set_pressed_no_signal(SaveService.store.sound)
			var haptics := button("SETTINGS_HAPTICS", _toggle_haptics)
			haptics.toggle_mode = true
			haptics.set_pressed_no_signal(SaveService.store.haptics)
			var one_handed := button("SETTINGS_ONE_HANDED", _toggle_one_handed)
			one_handed.toggle_mode = true
			one_handed.set_pressed_no_signal(SettingsService.one_handed)
			var practice := button("SETTINGS_ADAPTIVE_PRACTICE", _toggle_practice)
			practice.toggle_mode = true
			practice.set_pressed_no_signal(SettingsService.adaptive_practice)
			spacer()
			button("ACTION_MENU", SceneRouter.menu)
	_refresh_scores()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_scores()


func _refresh_scores() -> void:
	if _score_label != null:
		_score_label.text = tr("SCORE_FORMAT") % run_score
	var duration_ms: int = run_configuration.duration_ms if run_configuration != null else SaveService.store.round_duration_ms
	var duration_label: String = tr(RoundDuration.label_key(duration_ms))
	if _best_label != null:
		var practice: bool = run_configuration.personalized if run_configuration != null else SettingsService.adaptive_practice
		if practice:
			_best_label.text = tr("PRACTICE_NO_RECORD")
		else:
			_best_label.text = tr("BEST_FOR_DURATION") % [duration_label, SaveService.store.best_for_duration(duration_ms)]
	if _results_label != null:
		var lines: PackedStringArray = [tr("ROUND_DURATION") % duration_label]
		if run_performance != null:
			lines.append(tr("HIGHEST_LEVEL") % run_performance.highest_difficulty)
			lines.append(tr("LONGEST_STREAK") % run_performance.longest_streak)
			if run_performance.average_reaction_ms >= 0:
				lines.append(tr("REACTION_TIME") % run_performance.average_reaction_ms)
		_results_label.text = "\n".join(lines)


func _on_duration_selected(duration_ms: int) -> void:
	SettingsService.set_round_duration(duration_ms)
	_refresh_scores()


func _restart() -> void:
	SceneRouter.play(run_configuration)


func _set_language(index: int) -> void:
	SettingsService.set_language("tr" if index == 1 else "en")


func _toggle_sound() -> void:
	SettingsService.set_sound(not SaveService.store.sound)


func _toggle_haptics() -> void:
	SettingsService.set_haptics(not SaveService.store.haptics)


func _toggle_one_handed() -> void:
	SettingsService.one_handed = not SettingsService.one_handed


func _toggle_practice() -> void:
	SettingsService.adaptive_practice = not SettingsService.adaptive_practice
