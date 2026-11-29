class_name RunConfiguration
extends RefCounted

var duration_ms: int
var allow_multitouch: bool
var personalized: bool
var allow_color_only: bool


func _init(duration: int = 1000, multitouch: bool = false, practice: bool = false, color_only: bool = false) -> void:
	duration_ms = RoundDuration.normalize(duration)
	allow_multitouch = multitouch
	personalized = practice
	allow_color_only = color_only


func snapshot() -> RunConfigurationSnapshot:
	return RunConfigurationSnapshot.new(duration_ms, allow_multitouch, personalized, allow_color_only)
