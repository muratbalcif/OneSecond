class_name QuickHelpSheet
extends Control

signal continued

const T = preload("res://ui/design_system/arena_premium_theme.gd")

var _panel: PanelContainer
var _instruction: ChallengePrompt
var _example: Label
var _continue: Button
var _pre_match: bool


func _ready() -> void:
	name = "QuickHelpSheet"
	mouse_filter = MOUSE_FILTER_STOP
	z_index = 12
	var dim := ColorRect.new()
	dim.color = Color("#0C1022B8")
	dim.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(dim)
	dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var card := GradientCard.new({"radius": 22.0, "border_width": 1.4, "fill_a": Color("#151A33"),
		"fill_b": Color("#0F1329"), "gradient_angle": 0.0, "border_a": T.GM_CYAN, "border_b": T.GM_NEON_PURPLE,
		"glow_color": Color(T.GM_PURPLE, 0.45), "glow_size": 8.0}, Vector4(18, 14, 18, 18))
	card.mouse_filter = MOUSE_FILTER_STOP
	_panel = card
	add_child(_panel)
	_panel.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	_panel.grow_vertical = GROW_DIRECTION_BEGIN
	var body := VBoxContainer.new()
	body.mouse_filter = MOUSE_FILTER_IGNORE
	body.add_theme_constant_override("separation", T.px(10))
	card.content.add_child(body)
	var title := T.label(self, "GAME_HELP", 13, T.GM_TEXT_SECONDARY, 0.4)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(title)
	_instruction = ChallengePrompt.new()
	_instruction.configure()
	_instruction.fit_content = true
	_instruction.custom_minimum_size.y = T.px(32)
	body.add_child(_instruction)
	_example = Label.new()
	_example.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_example.add_theme_color_override("font_color", CircularTimer.CYAN)
	_example.add_theme_font_size_override("font_size", T.px(30))
	_example.accessibility_name = tr("GAMEPLAY_EXAMPLE")
	body.add_child(_example)
	_continue = GameModesKit.primary_button("GAMEPLAY_HELP_CONTINUE", 54.0)
	_continue.pressed.connect(continued.emit)
	body.add_child(_continue)
	hide()


func apply_safe_rect(safe: Rect2, bounds: Rect2) -> void:
	var inset: float = ArenaPremiumTheme.px(10)
	_panel.offset_left = max(inset, safe.position.x - bounds.position.x + inset, (bounds.size.x - ArenaPremiumTheme.px(420)) * 0.5)
	_panel.offset_right = -max(inset, bounds.end.x - safe.end.x + inset, (bounds.size.x - ArenaPremiumTheme.px(420)) * 0.5)
	_panel.offset_bottom = -maxf(inset, bounds.end.y - safe.end.y + inset)


func present(guide: String, category: StringName, game_id: StringName = &"") -> void:
	var example: Array = patterns(category, game_id)
	_instruction.show_instruction(guide if not guide.is_empty() else tr(example[0]), false)
	_example.text = example[1]
	show()
	_continue.grab_focus()
	if not T.reduced_motion():
		modulate.a = 0.0
		create_tween().tween_property(self, "modulate:a", 1.0, 0.14)


## Examples are fixed illustrations. The sheet receives no seeded challenge or player answer.
static func patterns(category: StringName, game_id: StringName) -> Array:
	match game_id:
		&"tap_target": return ["TARGET_TAP", "◎"]
		&"color_choice": return ["GAMEPLAY_HELP_COLOR", "○   △   ◇"]
		&"largest_shape": return ["CHOOSE_LARGEST", "○   ◯   ◌"]
		&"smallest_shape": return ["CHOOSE_SMALLEST", "○   ◯   ◌"]
		&"odd_shape": return ["CHOOSE_ODD", "◇   ○   △"]
		&"swipe_direction": return ["SWIPE_DIRECTION", "●   →   ○"]
		&"reverse_swipe": return ["SWIPE_OPPOSITE", "←   │   →"]
		&"moving_target": return ["CATCH_TARGET", "◇   →   ○"]
		&"perfect_timing": return ["PERFECT_TIMING", "○   │●│   ○"]
		&"missing_number": return ["FIND_MISSING_NUMBER", "□   ?   □"]
		&"color_memory": return ["REMEMBER_COLOR", "●   →   ○"]
		&"number_memory": return ["REMEMBER_NUMBER", "□   →   ?"]
		&"dont_tap": return ["DONT_TAP", "⊘"]
		&"double_tap": return ["TAP_TWICE", "◎   ×2"]
		&"color_conflict": return ["CHOOSE_TEXT_COLOR", "●   A   ○"]
		&"quick_math": return ["QUICK_MATH", "□ + □"]
		&"count_objects": return ["COUNT_OBJECTS", "○   △   ◇"]
		&"find_pair": return ["FIND_PAIR", "◇   ○   ◇"]
		&"arrow_hunt": return ["FIND_DIFFERENT_ARROW", "←   ↑   →"]
		&"escape_gap": return ["FIND_SAFE_GAP", "▮   ○   ▮"]
		&"hold_release": return ["HOLD_RELEASE", "●   →   ○"]
		&"drag_to_target": return ["DRAG_TO_TARGET", "●   →   ◇"]
		&"dodge_obstacle": return ["DODGE_OBSTACLE", "▮   ↗   ○"]
		&"multi_touch": return ["TOUCH_BOTH_TARGETS", "◎   ◎"]
		&"sequence_tap": return ["TAP_IN_ORDER", "□   →   ◇"]
		&"mirror_match": return ["FIND_MIRROR_IMAGE", "◀   │   ▶"]
		&"missing_piece": return ["FIND_MISSING_PIECE", "◫   +   ▪"]
		&"gravity_switch": return ["GUIDE_BALL", "○   ↕   ▮"]
		&"flash_target": return ["WAIT_THEN_TAP", "○   →   ◎"]
		&"rule_switch": return ["FOLLOW_NEW_RULE", "◇   →   ○"]
		&"biggest_number": return ["CHOOSE_BIGGEST_NUMBER", "□   <   □"]
		&"even_odd": return ["EVEN_OR_ODD", "□   ?   □"]
		&"true_false": return ["TRUE_OR_FALSE", "✓   /   ×"]
		&"shadow_match": return ["MATCH_SHADOW", "◆   /   ◇"]
		&"which_changed": return ["FIND_CHANGED", "◇   →   ○"]
		&"count_flashes": return ["COUNT_FLASHES", "○   →   ◎"]
		&"follow_the_eyes": return ["FOLLOW_EYES", "●   ●   →"]
		&"sort_left_right": return ["SORT_FOOD", "←   │   →"]
		&"opposite_color_side": return ["SORT_COLOR", "○   ←●→   ○"]
		&"stop_the_bar": return ["STOP_THE_BAR", "○   │●│   ○"]
		&"catch_falling": return ["CATCH_FALLING", "◇   ↓   ━"]
		&"word_color_match": return ["TAP_IF_MATCH", "●   A   ○"]
		&"math_chain": return ["MATH_CHAIN", "□   +□   ×□"]
		&"symbol_decoder": return ["SYMBOL_DECODER", "◇=□   ◇ + ◇"]
		&"missing_pattern": return ["MISSING_PATTERN", "○   △   ○   ?"]
		&"double_rule": return ["DOUBLE_RULE", "○   △   ●"]
		&"logic_grid": return ["LOGIC_GRID_HELP", "○   △   ◇"]
		&"visual_trap": return ["VISUAL_TRAP", "○   ○   ◯"]
		&"memory_grid": return ["MEMORY_GRID", "▪   □   ▪"]
		&"path_memory": return ["PATH_MEMORY", "▪   →   ▪"]
		&"reverse_memory": return ["REVERSE_MEMORY", "□   ←   ▪"]
		&"number_hunt": return ["NUMBER_HUNT_UP", "□   <   □"]
		&"color_conflict_pro": return ["COLOR_PRO_INK", "●   A   ○"]
		&"rotating_shapes": return ["ROTATING_SHAPES", "◩   ↻   ◪"]
		&"fake_target": return ["FAKE_TARGET", "◎   ○   ●"]
		&"target_sequence": return ["TARGET_SEQUENCE", "□   →   □"]
		&"dual_focus": return ["DUAL_FOCUS", "●   ●"]
		&"precision_stop": return ["PRECISION_STOP", "○   │●│   ○"]
		&"more_dots": return ["MORE_DOTS", "∴   /   ∷"]
		&"spot_difference": return ["SPOT_DIFFERENCE", "◇ ○   /   ◇ △"]
		&"hidden_objects": return ["HIDDEN_OBJECTS", "◎   ×3"]
		&"tangled_lines": return ["TANGLED_LINES", "●   ~   ○"]
		&"multi_tracker": return ["MULTI_TRACKER", "◉   ↷   ○"]
		&"pop_all": return ["POP_ALL", "●   ●   ●"]
		&"alternating_targets": return ["ALTERNATING_TARGETS", "◎   ⇄   ◎"]
		&"rhythm_tap": return ["RHYTHM_TAP", "●   ↓   ○"]
		&"swipe_combo": return ["SWIPE_COMBO", "→   ↑   ←"]
		&"trace_path": return ["TRACE_PATH", "●   ━   ○"]
		&"dice_total": return ["DICE_TOTAL", "⚂   +   ⚃"]
		&"closest_number": return ["CLOSEST_NUMBER_HELP", "□   ≈   □"]
		&"make_sum": return ["MAKE_SUM_HELP", "□   +   □"]
		&"balance_scale": return ["BALANCE_HEAVIEST", "◇   ⚖   ○"]
		&"gear_train": return ["GEAR_TRAIN", "↻   ↺   ?"]
		&"turn_compass": return ["TURN_COMPASS", "↑   ↱   ?"]
		&"map_route": return ["MAP_ROUTE", "●   →   ↓"]
		&"block_count": return ["BLOCK_COUNT", "▣   ▣   ?"]
		&"missing_object": return ["MISSING_OBJECT", "◇   ○   ?"]
		&"linked_memory": return ["LINKED_MEMORY", "◇ = □"]
		&"missing_letter": return ["MISSING_LETTER", "A _ C"]
		&"real_word": return ["REAL_WORD", "ABC   /   ACB"]
		&"odd_word": return ["ODD_WORD", "A   A   B"]
		&"word_opposites": return ["WORD_OPPOSITES", "A   ↔   Z"]
		&"word_scramble": return ["WORD_SCRAMBLE", "C   A   B"]
	match category:
		&"direction", &"motion": return ["GAMEPLAY_HELP_DIRECTION", "●   →   ○"]
		&"timing": return ["GAMEPLAY_HELP_TIMING", "○   │●│   ○"]
		&"memory": return ["GAMEPLAY_HELP_MEMORY", "◇   ○   ◇"]
		&"color", &"shape", &"logic", &"attention": return ["GAMEPLAY_HELP_CHOICE", "○   △   ◇"]
		_: return ["GAMEPLAY_HELP_REACT", "◎"]


static func pre_match_button(screen: Control, compact: bool = false) -> Button:
	var button := Button.new()
	button.name = "PreMatchHelp"
	button.text = "?" if compact else "GAME_HELP"
	button.tooltip_text = "GAME_HELP"
	button.accessibility_name = "GAME_HELP"
	button.custom_minimum_size.y = DesignTokens.TOUCH
	if compact:
		button.custom_minimum_size.x = DesignTokens.TOUCH
	button.pressed.connect(func() -> void:
		if screen.has_node("QuickHelpSheet"):
			return
		var sheet := QuickHelpSheet.new()
		sheet._pre_match = true
		screen.add_child(sheet)
		sheet.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		sheet._update_safe_area()
		screen.get_viewport().size_changed.connect(sheet._update_safe_area)
		sheet.continued.connect(func() -> void:
			sheet.hide()
			sheet.queue_free()
			button.grab_focus())
		sheet.present(screen.tr("GAMEPLAY_HELP_MATCH"), &""))
	return button


func _update_safe_area() -> void:
	var bounds: Rect2 = get_viewport_rect()
	var safe: Rect2 = bounds
	if OS.has_feature("mobile") and DisplayServer.get_display_safe_area().has_area():
		safe = get_viewport().get_screen_transform().affine_inverse() * Rect2(DisplayServer.get_display_safe_area())
	apply_safe_rect(safe, bounds)


func _input(event: InputEvent) -> void:
	if _pre_match and visible and (event.is_action_pressed("ui_cancel") \
			or (event is InputEventKey and event.pressed and event.keycode == KEY_BACK)):
		get_viewport().set_input_as_handled()
		continued.emit()
