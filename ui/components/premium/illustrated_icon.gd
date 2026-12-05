class_name IllustratedIcon
extends Control

## Transparent 2.5D illustration, optionally on an illuminated tile, with an optional soft glow pulse.

var art: TextureRect
var tile: PremiumSurface
var _pulse: Tween


func _init(id: String = "", logical_edge: float = 32.0, tile_params: Dictionary = {},
		art_scale: float = 1.0) -> void:
	name = "Illustration_" + id
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2.ONE * ArenaPremiumTheme.px(logical_edge)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if not tile_params.is_empty():
		tile = PremiumSurface.new(tile_params)
		add_child(tile)
		tile.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art = TextureRect.new()
	art.texture = ArenaPremiumTheme.texture(id)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(art)
	var inset: float = (1.0 - art_scale) * 0.5
	art.anchor_left = inset
	art.anchor_top = inset
	art.anchor_right = 1.0 - inset
	art.anchor_bottom = 1.0 - inset


## Slow glow breathing for hero art; skipped with reduced motion. Freed with the node.
func pulse() -> void:
	if ArenaPremiumTheme.reduced_motion() or _pulse != null:
		return
	_pulse = create_tween().set_loops()
	_pulse.tween_property(art, "modulate", Color(1.12, 1.08, 1.0), 1.4).set_trans(Tween.TRANS_SINE)
	_pulse.tween_property(art, "modulate", Color.WHITE, 1.4).set_trans(Tween.TRANS_SINE)


func is_pulsing() -> bool:
	return _pulse != null and _pulse.is_valid()
