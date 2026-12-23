class_name RevivePopup
extends Control

## "One More Chance": the run is held behind this popup while the player may watch a rewarded ad for one more life.
## It answers exactly once: true only after the ad service saved the grant and the player tapped Continue.

signal finished(granted: bool)

enum State { HIDDEN, OFFER, WAITING, GRANTED, FAILED }

const T = preload("res://ui/design_system/arena_premium_theme.gd")
const FAILED_SECONDS: float = 1.6

var watch_button: NeonButton
var end_button: NeonButton
var continue_button: NeonButton
var state: State = State.HIDDEN
var _card: GradientCard
var _body: Label
var _left: Label
var _source: String
var _mode: StringName
var _ad_opened: bool


func _ready() -> void:
	name = "RevivePopup"
	mouse_filter = MOUSE_FILTER_STOP
	z_index = 12
	hide()
	var center := CenterContainer.new()
	center.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_card = GradientCard.new({"radius": T.GM_MODAL_RADIUS, "border_width": 1.6, "fill_a": PauseOverlay.MODAL_FILL,
		"fill_b": PauseOverlay.MODAL_FILL.darkened(0.1), "gradient_angle": 0.0, "border_a": T.GM_CYAN,
		"border_b": T.GM_NEON_PURPLE, "glow_color": Color(T.GM_PURPLE, 0.5), "glow_size": 10.0, "inner_glow": 0.25,
		"spot_a": Color(T.GM_PURPLE, 0.2), "spot_a_geo": Vector3(0.5, 0.0, 0.7)}, Vector4(20, 24, 20, 20))
	_card.name = "ReviveModal"
	center.add_child(_card)
	var body := VBoxContainer.new()
	body.mouse_filter = MOUSE_FILTER_IGNORE
	body.add_theme_constant_override("separation", T.px(12))
	_card.content.add_child(body)
	body.add_child(_text("REVIVE_TITLE", "modal_title", T.GM_TEXT, 1.0))
	var life := _text("REVIVE_LIFE", "modal_title", T.GM_MINT_LIGHT, 1.2)
	life.name = "Life"
	life.add_theme_font_size_override("font_size", T.px(40))
	body.add_child(life)
	_body = _text("REVIVE_BODY", "secondary", T.GM_TEXT_SECONDARY, 0.4)
	_body.name = "Body"
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size.y = T.px(40)
	body.add_child(_body)
	_left = _text("", "secondary", T.GM_CYAN, 0.6)
	_left.name = "Left"
	_left.auto_translate_mode = AUTO_TRANSLATE_MODE_DISABLED
	body.add_child(_left)
	watch_button = GameModesKit.primary_button("REVIVE_WATCH", 60.0)
	watch_button.name = "WatchAd"
	watch_button.pressed.connect(_watch)
	body.add_child(watch_button)
	continue_button = GameModesKit.primary_button("REVIVE_CONTINUE", 60.0)
	continue_button.name = "Continue"
	continue_button.pressed.connect(func() -> void:
		if state == State.GRANTED and AppState.foreground:
			_finish(true))
	body.add_child(continue_button)
	end_button = GameModesKit.secondary_button("REVIVE_END", &"close")
	end_button.name = "EndGame"
	end_button.pressed.connect(_decline)
	body.add_child(end_button)
	resized.connect(_fit_width)
	_fit_width()
	MonetizationService.reward_finished.connect(_on_reward_finished)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), PauseOverlay.DIM)


func present(source_id: String, mode_id: StringName, lives_left: int) -> void:
	_source = source_id
	_mode = mode_id
	_ad_opened = false
	_left.text = tr("REVIVE_LEFT") % lives_left
	_set_state(State.OFFER)
	show()
	watch_button.grab_focus()
	if not T.reduced_motion():
		modulate.a = 0.0
		create_tween().tween_property(self, "modulate:a", 1.0, 0.18)


## Back closes the offer like End Game. While the ad is opening there is nothing to cancel yet.
func go_back() -> void:
	if state == State.GRANTED:
		_finish(true)
	else:
		_decline()


func _watch() -> void:
	if state != State.OFFER:
		return
	_set_state(State.WAITING)
	var provider: AdProvider = MonetizationService.ad_provider
	if provider != null and not provider.ad_event.is_connected(_on_ad_event):
		provider.ad_event.connect(_on_ad_event)
	if not MonetizationService.show_game_over_continue_ad(_source, String(_mode)):
		_fail()
		return
	var source: String = _source
	get_tree().create_timer(MonetizationService.revive_wait_seconds()).timeout.connect(func() -> void:
		if state == State.WAITING and source == _source and not _ad_opened:
			MonetizationService.cancel_rewarded()
			_fail())


func _on_ad_event(result: AdResult) -> void:
	if state == State.WAITING and result.format == AdFormat.Value.REWARDED and result.event_type == &"AD_SHOW_STARTED":
		_ad_opened = true


## The ad service reports once per request, after it stored whether the reward was earned.
func _on_reward_finished(reward_type: String, granted: bool) -> void:
	if state != State.WAITING or reward_type != RewardedAdService.GAME_OVER_CONTINUE:
		return
	if granted:
		_set_state(State.GRANTED)
		continue_button.grab_focus()
	else:
		_fail()


func _fail() -> void:
	if state != State.WAITING:
		return
	_set_state(State.FAILED)
	get_tree().create_timer(FAILED_SECONDS).timeout.connect(func() -> void:
		if state == State.FAILED:
			_finish(false))


func _decline() -> void:
	if state in [State.OFFER, State.FAILED]:
		_finish(false)


func _finish(granted: bool) -> void:
	_set_state(State.HIDDEN)
	hide()
	finished.emit(granted)


func _set_state(next: State) -> void:
	state = next
	_body.text = {State.WAITING: "REVIVE_LOADING", State.GRANTED: "REVIVE_READY", State.FAILED: "REVIVE_FAILED"}.get(next, "REVIVE_BODY")
	_left.visible = next == State.OFFER
	watch_button.visible = next in [State.OFFER, State.WAITING]
	watch_button.disabled = next != State.OFFER
	continue_button.visible = next == State.GRANTED
	end_button.visible = next != State.GRANTED
	end_button.disabled = next == State.WAITING


func _text(key: String, role: String, color: Color, weight: float) -> Label:
	var item: Label = GameModesKit.text(self, key, role, color, weight)
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.mouse_filter = MOUSE_FILTER_IGNORE
	return item


func _fit_width() -> void:
	_card.custom_minimum_size.x = minf(size.x * 0.88, T.px(360))
