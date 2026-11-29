class_name RunConfigurationSnapshot
extends RefCounted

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


func _init(duration: int, multitouch: bool, practice: bool, color_only: bool) -> void:
	_duration_ms = RoundDuration.normalize(duration)
	_allow_multitouch = multitouch
	_personalized = practice
	_allow_color_only = color_only
