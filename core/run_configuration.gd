class_name RunConfiguration
extends RefCounted

var mode_id: StringName
var selected_category: StringName
var duration_ms: int
var allow_multitouch: bool
var personalized: bool
var allow_color_only: bool


func _init(duration: int = 1000, multitouch: bool = false, practice: bool = false, color_only: bool = false, mode: StringName = &"classic", category: StringName = &"") -> void:
	mode_id = mode
	selected_category = category
	duration_ms = 1000 if mode == &"extreme" else RoundDuration.normalize(duration)
	allow_multitouch = multitouch
	personalized = mode == &"zen" or (practice and mode == &"classic")
	allow_color_only = color_only


func snapshot() -> RunConfigurationSnapshot:
	return RunConfigurationSnapshot.new(duration_ms, allow_multitouch, personalized, allow_color_only, mode_id, selected_category)
