class_name RankedLeagueBadge
extends Control

## League badge art (OS-34): one dedicated 2.5D badge per server league id, shared by Ranked, Seasons,
## Season Rewards, leaderboards and results. Draws the cached texture keeping its aspect ratio.

var league_id: String = "bronze":
	set(value):
		league_id = value
		_texture = ArenaPremiumTheme.league_texture(value)
		queue_redraw()

var _texture: Texture2D = ArenaPremiumTheme.league_texture("bronze")


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if _texture == null:
		return
	var edge: float = minf(size.x, size.y)
	var rect := Rect2((size - Vector2(edge, edge)) * 0.5, Vector2(edge, edge))
	draw_texture_rect(_texture, rect, false)


## Entrance: a short scale-in, skipped with reduced motion. Never used to signal a promotion by itself.
func reveal() -> void:
	if ArenaPremiumTheme.reduced_motion() or not is_inside_tree():
		return
	pivot_offset = size * 0.5
	scale = Vector2(0.86, 0.86)
	modulate.a = 0.0
	var tween := create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "scale", Vector2.ONE, 0.22)
	tween.tween_property(self, "modulate:a", 1.0, 0.16)


static func _tone(id: String) -> Color:
	return ArenaPremiumTheme.league_color(id)
