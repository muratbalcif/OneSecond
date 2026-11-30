class_name ArcadeBarChart
extends Control

var entries: Array[Dictionary] = []
var bar_color: Color = DesignTokens.PRIMARY


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	name = "ArcadeBarChart"
	custom_minimum_size.y = 360.0
	queue_redraw()


func set_entries(values: Array[Dictionary]) -> void:
	entries.clear()
	for value: Dictionary in values:
		var rate: float = float(value.get("rate", 0.0))
		if is_finite(rate) and value.get("label") is String:
			entries.append({
				"label": String(value["label"]),
				"rate": clampf(rate, 0.0, 1.0),
				"count": maxi(0, int(value.get("count", 0))),
			})
	queue_redraw()


func _draw() -> void:
	var font: Font = get_theme_default_font()
	if font == null or size.x <= 0.0:
		return
	var row_height: float = size.y / maxf(1.0, float(entries.size()))
	var label_width: float = minf(240.0, size.x * 0.36)
	var track_width: float = maxf(30.0, size.x - label_width - 92.0)
	for index: int in entries.size():
		var entry: Dictionary = entries[index]
		var top: float = index * row_height
		var baseline: float = top + row_height * 0.68
		draw_string(font, Vector2(0.0, baseline), String(entry["label"]),
			HORIZONTAL_ALIGNMENT_LEFT, label_width - 8.0, DesignTokens.CHART_LABEL,
			DesignTokens.TEXT_SECONDARY)
		var track := Rect2(Vector2(label_width, top + row_height * 0.29), Vector2(track_width, 18.0))
		draw_rect(track, DesignTokens.SURFACE_ELEVATED, true)
		var fill_width: float = track_width * float(entry["rate"])
		if fill_width > 0.0:
			draw_rect(Rect2(track.position, Vector2(fill_width, track.size.y)), bar_color, true)
		var rate_text: String = "%d%%" % roundi(float(entry["rate"]) * 100.0)
		draw_string(font, Vector2(label_width + track_width + 12.0, baseline), rate_text,
			HORIZONTAL_ALIGNMENT_LEFT, 72.0, DesignTokens.CHART_LABEL, DesignTokens.TEXT_PRIMARY)
