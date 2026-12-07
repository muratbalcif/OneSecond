extends Node

## OS-27 provisional result persistence, continue resume, and idempotent finalization.

const STORE_PATH: String = "user://result-session-v1.json"

var active: ResultSession
var resume_pending: ResultSession
var _pending_action: StringName = &""


func _ready() -> void:
	restore()
	if not MonetizationService.reward_finished.is_connected(on_reward_finished):
		MonetizationService.reward_finished.connect(on_reward_finished)


func capture_from_gameplay(controller: GameController, previous_best: int, result_token: int,
		progression_baseline: Dictionary) -> ResultSession:
	NotificationService.note_game_completed()
	var session := ResultSession.new()
	session.session_id = controller.run_id()
	session.mode_id = controller.configuration.mode_id
	session.duration_ms = controller.configuration.duration_ms
	session.selected_category = controller.configuration.selected_category
	session.personalized = controller.configuration.personalized
	session.allow_multitouch = controller.configuration.allow_multitouch
	session.allow_color_only = controller.configuration.allow_color_only
	session.practice_difficulty = controller.configuration.practice_difficulty
	session.seed_value = controller.configuration.seed
	session.raw_score = controller.scoring.score
	session.rewarded_score = session.raw_score
	session.failure_reason = controller.reason
	session.difficulty = controller.current_difficulty
	session.lives = controller.lives
	session.initial_lives = controller.configuration.initial_lives
	session.settled_rounds = controller.settled_round_count()
	session.session_active_ms = controller.performance.summary().session_active_ms
	session.active_round_ms = controller.active_play_ms()
	session.ruleset_version = controller.configuration.ruleset_version
	session.previous_best = previous_best
	session.result_token = result_token
	session.performance_export = controller.performance.export_profiles()
	session.summary_snapshot = controller.summary_snapshot()
	session.progression_baseline = progression_baseline.duplicate(true)
	session.configuration = _configuration_from(controller)
	session.live_games = controller.live_games_snapshot()
	if active != null and active.session_id == session.session_id:
		session.continue_used = active.continue_used
		session.double_score_used = active.double_score_used
		session.reward_multiplier = active.reward_multiplier
		session.run_completed_emitted = active.run_completed_emitted
		session.progression_baseline = active.progression_baseline.duplicate(true)
		if active.double_score_used:
			session.rewarded_score = active.rewarded_score
	active = session
	_persist()
	return session


func offer_continue_eligible(session: ResultSession) -> bool:
	return session != null and session.can_continue(MonetizationService.feature_rewarded_continue())


func offer_double_eligible(session: ResultSession) -> bool:
	return session != null and session.can_double_score(MonetizationService.feature_rewarded_double_score())


func begin_rewarded_action(action: StringName, session: ResultSession) -> bool:
	if session == null or session.finalized or not _pending_action.is_empty():
		return false
	if action == &"continue" and not offer_continue_eligible(session):
		return false
	if action == &"double_score" and not offer_double_eligible(session):
		return false
	_pending_action = action
	active = session
	var ok: bool = false
	if action == &"continue":
		ok = MonetizationService.show_game_over_continue_ad(session.session_id, String(session.mode_id))
	else:
		ok = MonetizationService.show_game_over_double_score_ad(session.session_id, String(session.mode_id),
			session.raw_score)
	if not ok:
		_pending_action = &""
	return ok


func on_reward_finished(reward_type: String, granted: bool) -> void:
	if _pending_action.is_empty() or active == null:
		return
	var expected: String = RewardedAdService.GAME_OVER_CONTINUE if _pending_action == &"continue" \
		else RewardedAdService.GAME_OVER_DOUBLE_SCORE
	if reward_type != expected:
		return
	var action: StringName = _pending_action
	_pending_action = &""
	if not granted:
		return
	if action == &"continue":
		active.mark_continue_used()
		_persist()
		resume_pending = active
		SceneRouter.play(active.configuration)
	elif action == &"double_score":
		if active.apply_double_score():
			_persist()
			finalize_active(true)


func take_resume() -> ResultSession:
	var session: ResultSession = resume_pending
	resume_pending = null
	return session


func finalize_active(refresh_result_ui: bool = false) -> void:
	if active == null or active.finalized:
		return
	_emit_run_completed(active)
	ProgressionService.flush()
	_grant_cosmetic_rewards(active)
	_track_finalized(active)
	_record_run(active)
	active.finalized = true
	_persist()
	MonetizationService.note_result_finalized(String(active.mode_id))
	if refresh_result_ui:
		# Pass raw_score for record integrity; UI reads rewarded display from active session.
		SceneRouter.game_over(active.raw_score, active.failure_reason, active.configuration,
			performance_for_ui(active), active.previous_best, active.result_token)


func finalize_if_needed(session: ResultSession) -> void:
	if session == null:
		return
	active = session
	if not session.finalized:
		finalize_active(false)


func performance_for_ui(session: ResultSession) -> RunPerformance:
	var summary := RunPerformance.new()
	_apply_summary_snapshot(summary, session.summary_snapshot)
	summary.mode_id = session.mode_id
	summary.selected_category = session.selected_category
	summary.duration_ms = session.duration_ms
	summary.end_reason = session.failure_reason
	summary.session_active_ms = session.session_active_ms
	_collect_progression(summary, session.progression_baseline)
	return summary


func mark_finalized(session: ResultSession) -> void:
	active = session
	_persist()
	if session != null:
		_track_finalized(session)
		MonetizationService.note_result_finalized(String(session.mode_id))


func _track_finalized(session: ResultSession) -> void:
	if session.settled_rounds == 0:
		return
	var daily: bool = session.configuration != null and session.configuration.daily_challenge != null
	var completed: bool = session.failure_reason in [&"SESSION_COMPLETE", &"DAILY_CHALLENGE_COMPLETE", &"PRACTICE_COMPLETE"]
	var mode: String = "daily" if daily else String(session.mode_id)
	OnlineService.track_analytics("game_end", {"mode":mode,"outcome":"completed" if completed else "failed"})
	if daily and completed:
		OnlineService.track_analytics("challenge", {"mode":"daily","stage":"completed"})
	if SaveService.store.suppress_ads_for_first_run and mode == "classic":
		OnlineService.track_analytics("onboarding", {"stage":"first_game_completed"})
		OnlineService.track_analytics("onboarding", {"stage":"completed"})


func clear() -> void:
	active = null
	resume_pending = null
	_pending_action = &""
	if FileAccess.file_exists(STORE_PATH):
		DirAccess.remove_absolute(STORE_PATH)


func restore() -> void:
	if not FileAccess.file_exists(STORE_PATH):
		return
	var file := FileAccess.open(STORE_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed is Dictionary:
		active = ResultSession.from_dict(parsed)
		if active.finalized:
			clear()


func _emit_run_completed(session: ResultSession) -> void:
	if session.run_completed_emitted or session.settled_rounds <= 0:
		return
	if session.failure_reason == &"ROUND_UNAVAILABLE":
		return
	var event := ProgressionEvent.new()
	event.kind = ProgressionEvent.Kind.RUN_COMPLETED
	event.event_id = "run:%s:completion" % session.session_id
	event.run_id = session.session_id
	event.round_id = session.settled_rounds
	event.mode_id = session.mode_id
	event.duration_ms = session.duration_ms
	event.category_id = session.selected_category
	event.difficulty = session.difficulty
	event.score = session.raw_score
	event.ruleset_version = session.ruleset_version
	event.personalized = session.personalized
	event.timestamp = ProgressionClock.new().now()
	event.rounds = session.settled_rounds
	event.active_playtime_ms = session.active_round_ms
	event.personal_best = session.previous_best >= 0 and session.raw_score > session.previous_best
	if session.configuration != null and session.configuration.snapshot().record_eligible and session.settled_rounds > 0:
		CosmeticService.earn(event.event_id, 5, "competitive_run", true)
	ProgressionService.enqueue(event)
	session.run_completed_emitted = true


func _grant_cosmetic_rewards(session: ResultSession) -> void:
	var summary: RunPerformance = performance_for_ui(session)
	if summary.progression_first_daily and session.configuration != null \
			and session.configuration.daily_challenge != null:
		CosmeticService.earn("daily:" + session.configuration.daily_challenge.id + ":first_complete", 75, "daily_challenge")
	for achievement_id: String in summary.progression_achievements:
		CosmeticService.earn("achievement:" + achievement_id, 10 + posmod(achievement_id.hash(), 91), "achievement")


func _record_run(session: ResultSession) -> void:
	MonetizationService.record_run("daily" if session.configuration != null and session.configuration.daily_challenge != null \
		else String(session.mode_id), true)
	if session.configuration != null and session.configuration.daily_challenge != null:
		return
	var summary: RunPerformance = performance_for_ui(session)
	SaveService.record_completed_run(summary, session.duration_ms, session.personalized)
	if session.configuration != null:
		SaveService.store.set_performance_for(session.configuration.snapshot(), session.performance_export)
		SaveService.persist()


func _collect_progression(summary: RunPerformance, baseline: Dictionary) -> void:
	if baseline.is_empty() or ProgressionService.progression == null:
		return
	var current: Dictionary = ProgressionService.progression.data
	var profile: Dictionary = current["profile"]
	var previous: Variant = baseline.get("profile", {})
	if previous is Dictionary:
		summary.progression_xp = int(profile["total_xp"]) - int(previous.get("total_xp", 0))
		summary.progression_first_daily = int(profile["completed_daily_challenges"]) \
			> int(previous.get("completed_daily_challenges", 0))
	var unlocked: Variant = baseline.get("unlocked_achievements", {})
	for id: String in current["unlocked_achievements"]:
		if unlocked is Dictionary and not unlocked.has(id):
			summary.progression_achievements.append(id)
	var ledger: Variant = baseline.get("reward_ledger", {})
	for id: String in current["reward_ledger"]:
		if id.begins_with("mission:") and (not ledger is Dictionary or not ledger.has(id)):
			summary.progression_missions += 1


func _apply_summary_snapshot(summary: RunPerformance, data: Dictionary) -> void:
	if data.is_empty():
		return
	summary.highest_difficulty = int(data.get("highest_difficulty", 0))
	summary.longest_streak = int(data.get("longest_streak", 0))
	summary.average_reaction_ms = int(data.get("average_reaction_ms", -1))
	summary.timeout_count = int(data.get("timeout_count", 0))
	summary.incorrect_input_count = int(data.get("incorrect_input_count", 0))
	summary.round_count = int(data.get("round_count", 0))
	summary.successful_rounds = int(data.get("successful_rounds", 0))
	summary.failed_rounds = int(data.get("failed_rounds", 0))
	summary.lives_consumed = int(data.get("lives_consumed", 0))


func _configuration_from(controller: GameController) -> RunConfiguration:
	var snapshot: RunConfigurationSnapshot = controller.configuration
	return RunConfiguration.new(snapshot.duration_ms, snapshot.allow_multitouch, snapshot.personalized,
		snapshot.allow_color_only, snapshot.mode_id, snapshot.selected_category, snapshot.practice_difficulty,
		snapshot.seed)


func _persist() -> void:
	if active == null:
		return
	var file := FileAccess.open(STORE_PATH, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(active.to_dict()))
	file.close()
