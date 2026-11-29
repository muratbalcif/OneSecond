class_name MenuScreen
extends SafeScreen

enum Page { MENU, GAME_OVER, SETTINGS }

@export var page: Page
var run_score: int
var failure_reason: StringName
var _score_label: Label
var _best_label: Label


func _ready() -> void:
	super()
	spacer()
	match page:
		Page.MENU:
			label("APP_TITLE", 146)
			label("MENU_TAGLINE", 44, Color("#79A9FF"))
			_best_label = label("", 46, Color("#79E8B0"))
			spacer()
			button("ACTION_PLAY", SceneRouter.play, true)
			button("ACTION_SETTINGS", SceneRouter.settings)
		Page.GAME_OVER:
			label("GAME_OVER_TITLE", 105)
			label(failure_reason, 46, Color("#FF647C"))
			_score_label = label("", 100)
			_best_label = label("", 46, Color("#79E8B0"))
			spacer()
			button("ACTION_RESTART", SceneRouter.play, true)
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
			spacer()
			button("ACTION_MENU", SceneRouter.menu)
	_refresh_scores()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_scores()


func _refresh_scores() -> void:
	if _score_label != null:
		_score_label.text = tr("SCORE_FORMAT") % run_score
	if _best_label != null:
		_best_label.text = tr("BEST_FORMAT") % SaveService.store.high_score


func _set_language(index: int) -> void:
	SettingsService.set_language("tr" if index == 1 else "en")


func _toggle_sound() -> void:
	SettingsService.set_sound(not SaveService.store.sound)


func _toggle_haptics() -> void:
	SettingsService.set_haptics(not SaveService.store.haptics)


func _toggle_one_handed() -> void:
	SettingsService.one_handed = not SettingsService.one_handed
