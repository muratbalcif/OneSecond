extends RefCounted


func run(runner: Node, check: Callable) -> void:
	var tree: SceneTree = runner.get_tree()
	var timer := CircularTimer.new()
	runner.add_child(timer)
	for row: Array in [[501, CircularTimer.Band.NORMAL], [500, CircularTimer.Band.WARNING],
			[200, CircularTimer.Band.WARNING], [199, CircularTimer.Band.CRITICAL]]:
		timer.display(1000, row[0], GameState.Phase.PLAYING, true)
		check.call(timer.band == row[1] and timer.pulsing == (row[0] < 200), "Timer band and pulse at %d ms" % row[0])
	timer.display(1000, 199, GameState.Phase.PAUSED, true)
	check.call(timer.value == 199 and not timer.pulsing, "Paused timer holds exact remaining time")
	timer.display(1000, 199, GameState.Phase.PLAYING, false)
	check.call(not timer.pulsing, "Reduced motion suppresses the pulse")

	var feedback := CountdownFeedback.new()
	check.call(not feedback.should_warn(1, 1000, 200, GameState.Phase.PLAYING, true), "No haptic at 20 percent")
	check.call(not feedback.should_warn(1, 1000, 199, GameState.Phase.PAUSED, true), "No haptic while paused")
	check.call(feedback.should_warn(1, 1000, 190, GameState.Phase.PLAYING, true), "Critical haptic once")
	check.call(not feedback.should_warn(1, 1000, 100, GameState.Phase.PLAYING, true), "Critical haptic is deduplicated")
	check.call(not feedback.should_warn(2, 1000, 100, GameState.Phase.PLAYING, false), "Preferences suppress haptics")
	check.call(feedback.should_warn(3, 1000, 100, GameState.Phase.PLAYING, true), "Next round can warn again")

	var scene: PackedScene = load("res://scenes/gameplay.tscn")
	var gameplay: Control = scene.instantiate()
	runner.add_child(gameplay)
	await tree.process_frame
	var status: ChallengePrompt = gameplay.get("status_label")
	TranslationServer.set_locale("tr")
	status.show_instruction("ROUND_READY")
	await tree.process_frame
	check.call(status.get_content_height() > 0 and status.get_content_height() <= status.size.y,
		"Turkish ready message fits inside its fixed HUD band")
	var controller: GameController = gameplay.get("controller")
	var sheet: Control = gameplay.get_node("QuickHelpSheet")
	gameplay.call("_show_help")
	check.call(sheet.visible and not gameplay.get("pause_overlay").visible and controller.session.phase == GameState.Phase.PAUSED,
		"Quick Help opens a compact sheet and pauses the local round")
	var original: int = controller.session.round_id
	gameplay.call("_close_help")
	check.call(not sheet.visible and controller.session.phase == GameState.Phase.COUNTDOWN
		and controller.session.round_id == original, "Continue resumes the same round")
	controller._phase_timer.start(0)
	controller._process(0.0)
	gameplay.call("_show_help")
	var frozen: int = controller.round.timer.remaining_ms()
	await tree.process_frame
	check.call(frozen > 0 and controller.round.timer.remaining_ms() == frozen
		and gameplay.get("meter").value == frozen, "Help freezes the active monotonic timer and its display")
	gameplay.call("_close_help")
	check.call(controller.session.phase == GameState.Phase.PLAYING, "Continue returns to the same active round")
	var hud: GameplayHUD = gameplay.get("_hud")
	check.call(hud.animation.award(original, 1, Vector2.ZERO, false)
		and not hud.animation.award(original, 1, Vector2.ZERO, false), "A round can animate points once")
	hud.display_score(12, 3)
	check.call(hud.score.text == "12" and hud.combo.get("_number").text == "×3", "HUD shows score and combo")
	hud.display_score(12, 0)
	check.call(hud.combo.get("_number").text == "×0", "HUD can reset combo independently of score")
	var combo_label: Label = hud.combo.get("_number")
	hud.display_score(13, 5)
	await tree.create_timer(0.06).timeout
	check.call(hud.score.scale.x > 1.0 and combo_label.scale.x > 1.0, "A gained point and combo bump their numbers")
	await tree.create_timer(0.4).timeout
	check.call(hud.score.scale.is_equal_approx(Vector2.ONE) and combo_label.scale.is_equal_approx(Vector2.ONE), "HUD numbers settle back")
	var motion: bool = SaveService.store.reduced_motion
	SaveService.store.reduced_motion = true
	hud.display_score(14, 6)
	await tree.create_timer(0.06).timeout
	check.call(hud.score.scale == Vector2.ONE, "Reduced motion keeps the numbers still")
	SaveService.store.reduced_motion = motion
	gameplay.queue_free()
	await tree.process_frame

	var portrait := SubViewport.new()
	portrait.size = Vector2i(1080, 1920)
	runner.add_child(portrait)
	var survival: Control = scene.instantiate()
	survival.set("run_configuration", RunConfiguration.new(2000, false, false, true, &"survival"))
	portrait.add_child(survival)
	await tree.process_frame
	await tree.process_frame
	var survival_hud: GameplayHUD = survival.get("_hud")
	var headers: Array[String] = []
	for control: Node in survival_hud.stats.get_children():
		if control is VBoxContainer:
			headers.append(String(control.name))
	check.call(headers == ["ScoreStat", "Combo"] and survival_hud.timer.get_index() == 1,
		"The timer ring sits between score and combo")
	var hearts: Control = survival.get("_hearts")
	check.call(hearts.get_parent() == survival.get("help_button").get_parent()
		and not hearts.get_global_rect().intersects(survival.get("help_button").get_global_rect())
		and not hearts.get_global_rect().intersects(survival.get("_level_badge").get_global_rect()),
		"Survival lives share the control row without overlap")
	var arena: Control = survival.get("_host")
	check.call(arena.size.y >= portrait.size.y * 0.5, "The arena keeps at least half of a compact screen")
	check.call(Rect2(Vector2.ZERO, Vector2(portrait.size)).encloses(survival_hud.get_global_rect()),
		"Header, stats and larger timer fit a compact portrait viewport")
	check.call(survival_hud.timer.size.y >= ArenaPremiumTheme.px(100)
		and survival_hud.timer.get("_label").get_theme_font_size("font_size") >= ArenaPremiumTheme.px(24),
		"Timer ring and seconds are enlarged")
	portrait.queue_free()
	await tree.process_frame

	var daily: Control = scene.instantiate()
	daily.set("run_configuration", DailyChallenge.new("2026-12-08", 3000).configuration())
	runner.add_child(daily)
	await tree.process_frame
	daily.call("_show_help")
	check.call(not daily.get_node("QuickHelpSheet").visible and not daily.get("help_button").visible,
		"Official-style daily run exposes no in-round help")
	daily.queue_free()
	await tree.process_frame

	var prep := Control.new()
	runner.add_child(prep)
	prep.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var help: Button = QuickHelpSheet.pre_match_button(prep)
	prep.add_child(help)
	help.pressed.emit()
	await tree.process_frame
	var pre_sheet: QuickHelpSheet = prep.get_node("QuickHelpSheet")
	var panel: Control = pre_sheet.get("_panel")
	await tree.process_frame
	check.call(pre_sheet.visible and panel.size.y > 0 and panel.size.y < prep.size.y * 0.5
		and prep.get_global_rect().encloses(panel.get_global_rect().grow(-1)),
		"Pre-match help fits as a bottom sheet")
	pre_sheet.continued.emit()
	await tree.process_frame
	check.call(prep.is_inside_tree() and not prep.has_node("QuickHelpSheet"), "Closing help leaves match setup open")
	prep.queue_free()

	var tap_rules: GameRules = load("res://data/game_rules.tres")
	for definition: MiniGameDefinition in tap_rules.registry.definitions:
		if definition.id != &"tap_target":
			continue
		var tap: BaseMiniGame = definition.scene.instantiate()
		tap.configure(MiniGameContext.new(definition, 1, 1, 77))
		runner.add_child(tap)
		tap.size = Vector2(720, 1400)
		check.call(tap.prepare(), "Tap Target prepares at a tall phone aspect ratio")
		await tree.process_frame
		await tree.process_frame
		var cue: Control = tap.find_children("*", "ChallengePrompt", true, false)[0]
		var target: Control = tap.get_node("Center/Target")
		var gap: float = target.get_global_rect().position.y - cue.get_global_rect().end.y
		check.call(gap >= 0.0 and gap < 32.0, "Tap cue and target remain adjacent without overlap")
		tap.queue_free()
		break

	var prompt := ChallengePrompt.new()
	runner.add_child(prompt)
	prompt.configure()
	var rules: GameRules = load("res://data/game_rules.tres")
	for locale: String in ["en", "tr"]:
		TranslationServer.set_locale(locale)
		prompt.show_instruction("TAP_TWICE")
		check.call(prompt.instruction_text == TranslationServer.translate("TAP_TWICE"),
			"Rich instruction resolves locale " + locale)
		var explanations_valid: bool = true
		var plain: Array[String] = []
		for definition: MiniGameDefinition in rules.registry.definitions:
			var example: Array = QuickHelpSheet.patterns(definition.category, definition.id)
			var key: String = example[0]
			var guide: String = TranslationServer.translate(key)
			if not Array(guide.split(" ")).any(ChallengePrompt.is_keyword):
				plain.append(key)
			explanations_valid = explanations_valid and guide != key and not guide.contains("%") and not String(example[1]).is_empty()
		check.call(explanations_valid, "Every registered game has localized, static help in " + locale)
		check.call(plain.is_empty(), "Every instruction highlights a key word in %s %s" % [locale, plain])
	prompt.queue_free()
