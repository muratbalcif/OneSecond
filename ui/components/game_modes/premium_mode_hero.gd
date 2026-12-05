class_name PremiumModeHero
extends Control

## OS-39 Mode Detail illustration: the mode's own hero art, gently floating (still with reduced motion).

const T = preload("res://ui/design_system/arena_premium_theme.gd")

var art: TextureRect
var _tween: Tween


func _init(mode: StringName, logical_height: float = 200.0) -> void:
	name = "ModeHero"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size.y = T.px(logical_height)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	art = TextureRect.new()
	art.name = "HeroArt"
	art.texture = T.gm_texture("hero_" + String(mode))
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	if T.reduced_motion():
		return
	var lift: float = T.px(6)
	_tween = create_tween().set_loops()
	_tween.tween_property(art, "position:y", -lift, 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(art, "position:y", 0.0, 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func is_floating() -> bool:
	return _tween != null and _tween.is_running()
