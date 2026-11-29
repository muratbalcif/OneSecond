class_name RunConfigurationSnapshot
extends RefCounted

var _mode_id: StringName
var _selected_category: StringName
var mode_id: StringName:
	get: return _mode_id
	set(_value): pass
var selected_category: StringName:
	get: return _selected_category
	set(_value): pass
var _duration_ms: int
var _allow_multitouch: bool
var _personalized: bool
var _allow_color_only: bool

var duration_ms: int:
	get: return _duration_ms
	set(_value): pass

var allow_multitouch: bool:
	get: return _allow_multitouch
	set(_value): pass

var personalized: bool:
	get: return _personalized
	set(_value): pass

var allow_color_only: bool:
	get: return _allow_color_only
	set(_value): pass


func _init(duration: int, multitouch: bool, practice: bool, color_only: bool, mode: StringName = &"classic", category: StringName = &"") -> void:
	_mode_id = mode
	_selected_category = category
	_duration_ms = 1000 if mode == &"extreme" else RoundDuration.normalize(duration)
	_allow_multitouch = multitouch
	_personalized = mode == &"zen" or (practice and mode == &"classic")
	_allow_color_only = color_only
