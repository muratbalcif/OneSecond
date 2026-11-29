extends Node


func _ready() -> void:
	SettingsService.changed.connect(_apply)
	_apply()


func _apply() -> void:
	var locale: String = SaveService.store.language
	if TranslationServer.get_locale() != locale:
		TranslationServer.set_locale(locale)
