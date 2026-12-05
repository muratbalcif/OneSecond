class_name ChallengePrompt
extends Label


static func mount(host: Control, key: String) -> ChallengePrompt:
	var prompt := ChallengePrompt.new()
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	prompt.theme_type_variation = &"GameInstruction"
	prompt.add_theme_font_size_override("font_size", ArenaPremiumTheme.game_font("question"))
	prompt.add_theme_color_override("font_color", DesignTokens.TEXT_PRIMARY)
	prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt.text = key
	host.add_child(prompt)
	prompt.anchor_right = 1.0
	prompt.anchor_bottom = 0.22
	return prompt
