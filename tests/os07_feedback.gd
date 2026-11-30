extends RefCounted

const CONFIG: FeedbackConfig = preload("res://data/feedback_config.tres")
const HAPTICS: FeedbackHapticConfig = preload("res://data/haptic_config.tres")

var _now: int
var _pulses: Array[int] = []


func run(runner: Node, check: Callable, directory: String) -> void:
	var state := FeedbackCoordinator.new(CONFIG)
	state.begin(10)
	var hit_point := Vector2(24, 38)
	var partial: FeedbackEvent = state.offer(FeedbackEvent.Kind.PARTIAL_SUCCESS, 10, hit_point)
	var success: FeedbackEvent = state.offer(FeedbackEvent.Kind.ROUND_SUCCESS, 10, hit_point, 3)
	check.call(partial != null and partial.point == hit_point and success != null
		and state.pending_count() == 1 and state.take_pending() == success
		and CONFIG.audio_for(success) == &"combo_large", "partial progress precedes one prioritized success cue")
	check.call(state.offer(FeedbackEvent.Kind.ROUND_SUCCESS, 10) == null
		and state.offer(FeedbackEvent.Kind.ROUND_FAILURE, 10) == null,
		"duplicate or conflicting result feedback is rejected")
	state.begin(11)
	var first_level: FeedbackEvent = state.offer(FeedbackEvent.Kind.LEVEL_UP, 11)
	check.call(first_level != null and state.offer(FeedbackEvent.Kind.LEVEL_UP, 11) == null,
		"level-up can be presented only once per round scope")
	check.call(state.offer(FeedbackEvent.Kind.ROUND_FAILURE, 10) == null
		and state.offer(FeedbackEvent.Kind.ROUND_FAILURE, 11) != null
		and state.offer(FeedbackEvent.Kind.ROUND_FAILURE, 11) == null
		and state.take_pending().kind == FeedbackEvent.Kind.ROUND_FAILURE,
		"stale errors are dropped and a failure supersedes lower priority feedback")
	state.begin(12)
	check.call(state.pressure(12, 1000, 500) == null and state.pressure(12, 1000, 199) != null
		and state.pressure(12, 1000, 150) == null, "one-second rounds produce at most one critical warning")
	state.begin(13)
	check.call(state.pressure(13, 5000, 2500) != null and state.pressure(13, 5000, 2499) == null
		and state.pressure(13, 5000, 999) != null and state.pressure(13, 5000, 5) == null,
		"longer rounds produce bounded warning and critical events")
	state.suspend(13)
	check.call(state.pending_count() == 0 and state.offer(FeedbackEvent.Kind.ROUND_SUCCESS, 13) == null,
		"pause cancels queued feedback")
	state.resume(13)
	state.cancel_round(13)
	check.call(state.offer(FeedbackEvent.Kind.ROUND_SUCCESS, 13) == null, "disposed round feedback is never replayed")
	var record_token: int = FeedbackService.reserve_token()
	check.call(FeedbackService.results(record_token, true) and not FeedbackService.results(record_token, true),
		"the same run cannot celebrate its record twice")
	_test_audio(check)
	_test_haptic(check)
	_test_gameplay(runner, check, directory)


func _test_audio(check: Callable) -> void:
	var original_clock: Callable = AudioService.clock
	var original_sound: bool = SaveService.store.sound
	var original_music: bool = SaveService.store.music_enabled
	var original_warnings: bool = SaveService.store.time_warnings
	# Keep the injected clock monotonic relative to voices created before this test.
	_now = Time.get_ticks_usec() + 10000000
	AudioService.clock = _clock
	AudioService._last_cue_usec.clear()
	AudioService.clear_round()
	SaveService.store.sound = true
	SaveService.store.time_warnings = true
	AudioService._apply()
	var cues_ok: bool = true
	for cue: StringName in FeedbackAudioConfig.CUES:
		_now += 1000000
		cues_ok = AudioService.play_cue(cue, 30, 187) and cues_ok
	check.call(cues_ok and AudioServer.get_bus_index(&"Music") >= 0 and AudioServer.get_bus_index(&"SFX") >= 0
		and AudioServer.get_bus_index(&"UI") >= 0, "all fourteen cue assets are routed through the bounded buses")
	_now += 1000000
	check.call(AudioService.play_cue(&"time_warning", 20, 187)
		and not AudioService.play_cue(&"time_warning", 20, 187), "audio warning cooldown rejects overlap")
	AudioService.cancel_round(187)
	check.call(AudioService.active_voice_count() == 0, "round cancellation stops its audio voices")
	SaveService.store.sound = false
	SaveService.store.music_enabled = true
	AudioService._apply()
	AudioService.set_music_state(&"menu")
	check.call(not AudioService.play_cue(&"round_go") and AudioService._live_music_state == &"menu",
		"turning sound effects off leaves independent optional music")
	SaveService.store.music_enabled = false
	AudioService._apply()
	check.call(AudioService._live_music_state.is_empty(), "disabling music stops current tracks")
	AudioService.set_music_state(&"")
	SaveService.store.sound = original_sound
	SaveService.store.music_enabled = original_music
	SaveService.store.time_warnings = original_warnings
	AudioService.clock = original_clock
	AudioService._last_cue_usec.clear()
	AudioService._apply()


func _test_haptic(check: Callable) -> void:
	var old_clock: Callable = HapticService.clock
	var old_platform: Callable = HapticService.platform_supported
	var old_output: Callable = HapticService.vibration_output
	var previous: bool = SaveService.store.haptics
	HapticService.clock = _clock
	HapticService.vibration_output = _record_pulse
	HapticService.platform_supported = func() -> bool: return false
	SaveService.store.haptics = true
	check.call(not HapticService.play_semantic(&"light") and _pulses.is_empty(), "unsupported haptic platform uses a safe no-op")
	HapticService.platform_supported = func() -> bool: return true
	SaveService.store.haptics = false
	check.call(not HapticService.play_semantic(&"success") and _pulses.is_empty(), "disabled haptics never reach the output adapter")
	SaveService.store.haptics = true
	_now += 1000000
	for cue: StringName in HAPTICS.durations_ms:
		_now += 1000000
		HapticService.play_semantic(cue, 30)
	var expected: Array[int] = []
	for cue: StringName in HAPTICS.durations_ms:
		expected.append(HAPTICS.durations_ms[cue])
	check.call(_pulses == expected and not HapticService.play_semantic(&"failure", 100),
		"semantic haptics map to bounded pulses and respect absolute rate limiting")
	HapticService.cancel()
	check.call(_pulses.back() == 0, "cancelling a live haptic pulse clears the fake output")
	HapticService.clock = old_clock
	HapticService.platform_supported = old_platform
	HapticService.vibration_output = old_output
	HapticService._last_usec = -1000000
	SaveService.store.haptics = previous


func _test_gameplay(runner: Node, check: Callable, directory: String) -> void:
	var previous: SaveStore = SaveService.store
	SaveService.store = SaveStore.new(directory.path_join("feedback-run.json"))
	var captured: Array[FeedbackEvent.Kind] = []
	var observer := func(event: FeedbackEvent) -> void: captured.append(event.kind)
	FeedbackService.presented.connect(observer)
	var screen := (load("res://scenes/gameplay.tscn") as PackedScene).instantiate() as Control
	screen.set("run_configuration", RunConfiguration.new(4000))
	var rules := (load("res://data/game_rules.tres") as GameRules).duplicate() as GameRules
	var registry := MiniGameRegistry.new()
	registry.definitions.append(rules.registry.definitions[0])
	rules.registry = registry
	screen.set("rules", rules)
	runner.add_child(screen)
	var game := screen.get("controller") as GameController
	game.set_process(false)
	game.round.timer._clock = _clock
	game._phase_timer._clock = _clock
	game._phase_timer.start(0)
	game._process(0.0)
	var initial: int = game.round.timer.remaining_ms()
	game.scoring.score = 4
	game.combo.streak = 4
	_now += 3999999
	var input := InputEventKey.new()
	input.physical_keycode = KEY_SPACE
	input.pressed = true
	game.submit_input(input)
	game.round.mini_game.completed.emit({})
	check.call(initial == 4000 and game.scoring.score == 5 and game.round.settled_elapsed_usec == 3999999
		and captured.count(FeedbackEvent.Kind.ROUND_START) == 1
		and captured.count(FeedbackEvent.Kind.ROUND_SUCCESS) == 1
		and captured.count(FeedbackEvent.Kind.COMBO_MILESTONE) == 1,
		"a 4-second input at the last microsecond scores once with one combo and one outcome")
	game._phase_timer.start(0)
	game._process(0.0)
	check.call(game.current_difficulty == 2 and captured.count(FeedbackEvent.Kind.LEVEL_UP) == 1,
		"real difficulty progression raises one level-up presentation")
	game._phase_timer.start(0)
	game._process(0.0)
	_now += 4000000
	game.round.poll()
	game.round.poll()
	check.call(captured.count(FeedbackEvent.Kind.ROUND_TIMEOUT) == 1 and game.scoring.score == 5,
		"deadline feedback fires once without altering scoring")
	FeedbackService.presented.disconnect(observer)
	screen.free()
	SaveService.store = previous


func stress(runner: Node, check: Callable) -> void:
	var effects := FeedbackPlayer.new()
	effects.size = Vector2(936, 1200)
	runner.add_child(effects)
	var reference: WeakRef = weakref(effects)
	var coordinator := FeedbackCoordinator.new(CONFIG)
	var prior_children: int = AudioService.get_child_count()
	var original_clock: Callable = AudioService.clock
	AudioService.clock = _clock
	var bounded: bool = true
	for index: int in range(1500):
		var token: int = index + 1
		_now += 20000
		coordinator.begin(token)
		coordinator.offer(FeedbackEvent.Kind.ROUND_READY, token)
		if index % 3 == 0:
			coordinator.offer(FeedbackEvent.Kind.LEVEL_UP, token)
		if index % 7 == 0:
			coordinator.suspend(token)
			effects.cancel()
			AudioService.cancel_round(token)
			coordinator.resume(token)
		var kind: FeedbackEvent.Kind = FeedbackEvent.Kind.ROUND_SUCCESS if index % 2 == 0 else FeedbackEvent.Kind.ROUND_FAILURE
		var strength: int = 4 if index % 3 == 0 else 0
		var result: FeedbackEvent = coordinator.offer(kind, token, Vector2(80, 150), strength)
		effects.display(FeedbackEvent.NAMES[result.kind], result.point, index % 11 == 0, result.strength, index % 3)
		var playback: FeedbackEvent = coordinator.take_pending()
		AudioService.play_cue(CONFIG.audio_for(playback), CONFIG.priority(playback.kind), token)
		bounded = bounded and effects.effect_count() <= 3 and effects.particle_count() <= 64 \
			and AudioService.get_child_count() == prior_children and AudioService.active_voice_count() <= AudioService.voice_capacity() \
			and coordinator.offer(kind, token) == null and coordinator.offer(kind, token - 1) == null
		effects.advance_visual(0.02)
		if index % 64 == 63:
			AudioService.clear_round()
			effects.cancel()
			coordinator.cancel_round(token)
			await runner.get_tree().process_frame
	AudioService.clear_round()
	AudioService.clock = original_clock
	AudioService._last_cue_usec.clear()
	effects.queue_free()
	await runner.get_tree().process_frame
	check.call(bounded and reference.get_ref() == null and AudioService.active_voice_count() == 0,
		"feedback stress: 1500 round events stayed within queue, particle and voice budgets and released their nodes")


func _record_pulse(duration: int) -> void:
	_pulses.append(duration)


func _clock() -> int:
	return _now
