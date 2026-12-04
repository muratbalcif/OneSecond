class_name RankedLeagueBadge
extends Control

var league_id: String = "bronze":
	set(value):
		league_id = value
		queue_redraw()


func _draw() -> void:
	var tone: Color = _tone(league_id)
	var center := size * 0.5
	var radius: float = mini(size.x, size.y) * 0.42
	draw_circle(center, radius, Color(tone, 0.22))
	draw_arc(center, radius, 0.0, TAU, 64, tone, 8.0, true)
	draw_circle(center, radius * 0.55, tone)
	var icon := ArcadeIcons.texture(&"trophy")
	if icon != null:
		var icon_size := Vector2(radius, radius)
		draw_texture_rect(icon, Rect2(center - icon_size * 0.5, icon_size), false, Color("#111426"))


static func _tone(id: String) -> Color:
	match id:
		"silver": return Color("#C0C7D6")
		"gold": return DesignTokens.REWARD
		"platinum": return Color("#9BE7FF")
		"diamond": return Color("#7AA8FF")
		"master": return Color("#C084FC")
		"legend": return DesignTokens.PRIMARY
		_: return Color("#D08A4A")
