class_name SoundPreviewRenderer
extends VBoxContainer

const PREVIEW_EVENTS: Array[String] = ["correct", "incorrect", "ui_click", "round_start", "level_up", "timeout"]

var pack_id: String = ""
var _status: Label


func configure(cosmetic_id: String) -> void:
	pack_id = cosmetic_id
	add_theme_constant_override("separation", 12)
	custom_minimum_size = Vector2(0, 280)
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_status = Label.new()
	_status.text = tr("SHOP_LISTEN")
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_color_override("font_color", ShopDesign.TEXT_SECONDARY)
	_status.add_theme_font_size_override("font_size", DesignTokens.CAPTION)
	add_child(_status)
	var wave := TextureRect.new()
	wave.texture = ShopProductIcons.texture_for_offer(cosmetic_id)
	wave.custom_minimum_size = Vector2(0, 96)
	wave.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wave.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(wave)
	for event_id: String in available_events(cosmetic_id):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		add_child(row)
		var label := Label.new()
		label.text = tr("SHOP_SOUND_" + event_id.to_upper())
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.add_theme_font_size_override("font_size", DesignTokens.BODY)
		row.add_child(label)
		var play := ArcadeButton.new()
		play.text = tr("SHOP_LISTEN")
		play.custom_minimum_size = Vector2(180, 88)
		play.pressed.connect(_play.bind(event_id))
		row.add_child(play)
	var stop := ArcadeButton.new()
	stop.text = tr("SHOP_STOP")
	stop.custom_minimum_size.y = 96
	stop.pressed.connect(func() -> void:
		var audio: Node = ShopServices.audio()
		if audio != null:
			audio.stop_pack_preview())
	add_child(stop)


static func available_events(cosmetic_id: String) -> Array[String]:
	var events: Array[String] = []
	var cosmetics: Node = ShopServices.cosmetics()
	for event_id: String in PREVIEW_EVENTS:
		if cosmetics != null and cosmetics.sound_event_stream(cosmetic_id, event_id) != null:
			events.append(event_id)
	return events


func cleanup() -> void:
	var audio: Node = ShopServices.audio()
	if audio != null:
		audio.stop_pack_preview()


func _play(event_id: String) -> void:
	var audio: Node = ShopServices.audio()
	if audio != null and audio.play_pack_event_preview(pack_id, event_id):
		_status.text = tr("SHOP_PLAYING") % tr("SHOP_SOUND_" + event_id.to_upper())
	else:
		_status.text = tr("SHOP_SOUND_MUTED")
