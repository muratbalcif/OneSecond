extends SceneTree

const AT: int = 1795910400 # Sunday, November 29, 2026 UTC
var _failures: int
var _checks: int


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var progress := PlayerProgression.new()
	_check(progress.refresh(AT), "initialize progression")
	_check(progress.achievements().size() == 50, "50 achievements defined")
	_check(progress.daily_missions().size() == 3, "three daily missions")
	_check(progress.weekly_missions().size() == 5, "five weekly missions")
	_check(progress.weekly_objectives().size() == 3, "three weekly objectives")
	_check(ProgressionCatalog.threshold(1) == 0, "entry level threshold")
	_check(ProgressionCatalog.threshold(3) == 230, "cumulative level threshold")
	var event := _event(ProgressionEvent.Kind.ROUND_SUCCEEDED, "round:run-a:1:success")
	event.round_id = 1
	event.streak = 1
	_check(progress.apply(event), "authoritative round applied")
	var start_xp: int = int(progress.data.profile.total_xp)
	_check(start_xp == 55, "round XP and first achievement XP")
	_check(not progress.apply(event), "duplicate round ignored")
	progress = PlayerProgression.new(progress.data)
	_check(not progress.apply(event), "round duplicate still ignored after reload")
	_check(progress.data.profile.total_xp == start_xp, "duplicate did not change XP")
	var run := _event(ProgressionEvent.Kind.RUN_COMPLETED, "run:run-a:completion")
	run.rounds = 1
	run.active_playtime_ms = 500
	_check(progress.apply(run), "meaningful run completed")
	_check(progress.data.profile.current_daily_streak == 1, "first qualified day")
	_check(not progress.apply(run), "duplicate completion ignored")
	_check(progress.level() >= 2, "achievement XP can cross a level threshold")
	var missed_day: int = AT + 2 * 86400
	_check(progress.refresh(missed_day), "calendar rollover")
	_check(progress.data.profile.current_daily_streak == 0, "missed day resets current streak")
	_check(progress.data.profile.longest_daily_streak == 1, "missed day preserves longest streak")
	_check(not progress.refresh(AT), "clock rollback cannot reopen periods")
	_check(progress.data.profile.total_xp >= start_xp, "earned XP never decreases")
	_test_identity_and_level()
	_test_zen_and_round_rewards()
	_test_daily_replay_and_rollover()
	_test_period_rewards()
	print("OS-09 domain: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_identity_and_level() -> void:
	var progress := PlayerProgression.new({"profile": {"total_xp": ProgressionCatalog.MAX_XP}})
	_check(progress.level() == 100, "maximum level is capped")
	_check(progress.level_progress()["total_xp"] == ProgressionCatalog.MAX_XP, "excess XP retained")
	_check(progress.level_progress()["remaining"] == 0, "maximum level has no remaining XP")
	var id: String = progress.data["profile"]["profile_id"]
	_check(id.length() == 36 and id[14] == "4", "profile ID is a UUIDv4")
	_check(progress.set_identity("  Ç\t  " + "x".repeat(30), "avatar_default"), "locally editable identity")
	_check(progress.data["profile"]["display_name"].length() == 24, "display name capped")
	_check(not progress.data["profile"]["display_name"].contains("\t"), "display name strips control codes")
	_check(not progress.set_identity("Player", "avatar_neon"), "locked avatar rejected")
	progress = _reload(progress)
	_check(progress.data["profile"]["profile_id"] == id, "profile ID survives JSON reload")
	var event := _event(ProgressionEvent.Kind.ROUND_SUCCEEDED, "max-level")
	event.round_id = 1
	_check(progress.apply(event), "awards accepted at XP cap")
	_check(progress.data["profile"]["total_xp"] == ProgressionCatalog.MAX_XP, "XP addition saturates")
	var reward: String = "level:15:reward"
	_check(progress.claim(reward, AT), "milestone avatar claimed")
	progress = _reload(progress)
	_check(not progress.claim(reward, AT), "milestone reward cannot duplicate after JSON reload")
	_check(progress.set_identity("Ç", "avatar_neon"), "claimed avatar can be equipped")


func _test_zen_and_round_rewards() -> void:
	var progress := PlayerProgression.new()
	var round_event := _event(ProgressionEvent.Kind.ROUND_SUCCEEDED, "zen-round")
	round_event.run_id = "zen-run"
	round_event.mode_id = &"zen"
	round_event.personalized = true
	for index: int in range(1, 26):
		round_event.round_id = index
		progress.apply(round_event)
	var xp: int = progress.data["profile"]["total_xp"]
	progress = _reload(progress)
	round_event.round_id = 26
	_check(progress.apply(round_event), "practice rounds still count after reaching cap")
	_check(progress.data["profile"]["total_xp"] == xp, "Zen cap survives JSON reload")
	round_event.timestamp += 86400
	round_event.round_id += 1
	_check(progress.apply(round_event), "next day accepts practice")
	_check(progress.data["profile"]["total_xp"] == xp + 2, "next day replenishes practice reward cap")
	var event := _event(ProgressionEvent.Kind.ROUND_SUCCEEDED, "survival-round")
	event.mode_id = &"survival"
	event.timestamp = round_event.timestamp
	event.round_id = 1
	event.streak = 5
	_check(progress.apply(event), "competitive streak rewarded")
	var first_streak_xp: int = progress.data["profile"]["total_xp"]
	event.round_id = 2
	_check(progress.apply(event), "second round recorded after same streak milestone")
	_check(progress.data["profile"]["total_xp"] == first_streak_xp + 5, "streak reward is once per run")
	event.kind = ProgressionEvent.Kind.ROUND_FAILED
	event.round_id = 3
	_check(progress.apply(event), "failed round recorded")
	_check(progress.data["profile"]["total_xp"] == first_streak_xp + 5, "failed round has no XP")
	var abandoned := _event(ProgressionEvent.Kind.RUN_COMPLETED, "short-run")
	abandoned.rounds = 0
	abandoned.timestamp = round_event.timestamp
	abandoned.run_id = "abandoned"
	_check(progress.apply(abandoned), "invalid completion can close dedup window")
	_check(progress.data["profile"]["total_completed_runs"] == 0, "invalid run gets no completion credit")


func _test_daily_replay_and_rollover() -> void:
	var progress := PlayerProgression.new()
	progress.refresh(AT)
	var daily := _event(ProgressionEvent.Kind.DAILY_CHALLENGE_COMPLETED, "daily-first")
	daily.run_id = "daily-first"
	daily.rounds = 10
	daily.score = 4
	daily.challenge_id = DailyChallenge.new(ProgressionClock.day(AT), 1000).id
	daily.timestamp = AT + 86400
	_check(progress.apply(daily), "pinned challenge resolves after midnight")
	_check(progress.data["daily_challenges"][daily.challenge_id] == 4, "low first score stored")
	_check(progress.data["profile"]["completed_daily_challenges"] == 1, "first imperfect completion counts")
	var xp: int = progress.data["profile"]["total_xp"]
	_check(xp >= 150, "daily reward granted")
	progress = _reload(progress)
	daily.run_id = "daily-replay"
	daily.event_id = "daily-replay"
	daily.score = 9
	_check(progress.apply(daily), "daily replay recorded")
	_check(progress.data["daily_challenges"][daily.challenge_id] == 9, "daily replay updates partition record")
	_check(progress.data["profile"]["total_xp"] == xp, "daily replay cannot duplicate completion reward")
	daily.run_id = "daily-second-partition"
	daily.event_id = "daily-second-partition"
	daily.challenge_id = DailyChallenge.new(ProgressionClock.day(AT), 2000, true).id
	daily.duration_ms = 2000
	_check(progress.apply(daily), "duration and capability partition can be played")
	_check(progress.data["daily_challenges"].size() == 2, "partition record is separate")
	_check(progress.data["profile"]["total_xp"] == xp, "another partition cannot repeat daily XP")
	progress.refresh(AT + 100 * 86400)
	daily.run_id = "daily-rollback"
	daily.event_id = "daily-rollback"
	daily.timestamp = AT - 86400
	daily.challenge_id = DailyChallenge.new(ProgressionClock.day(daily.timestamp), 2000).id
	_check(progress.apply(daily), "unverified local replay may store a result after rollback")
	_check(progress.data["profile"]["total_xp"] == xp, "clock rollback cannot grant a new old-date reward")
	_check(progress.data["profile"]["longest_daily_streak"] == 1, "clock jumps preserve earned streak history")


func _test_period_rewards() -> void:
	var first: int = ProgressionClock.next_week(AT)
	var progress := PlayerProgression.new()
	progress.refresh(first)
	var period_id: String = progress.data["weekly_challenge"]["id"]
	var selected: Array[Dictionary] = progress.weekly_objectives()
	var weekly_missions: Array[Dictionary] = progress.weekly_missions()
	var other := PlayerProgression.new()
	other.refresh(first)
	_check(other.weekly_objectives() == selected, "weekly objectives are deterministic")
	_check(other.weekly_missions() == weekly_missions, "weekly missions are deterministic")
	var round_event := _event(ProgressionEvent.Kind.ROUND_SUCCEEDED, "weekly-round")
	round_event.run_id = "weekly-rounds"
	round_event.timestamp = first
	round_event.category_id = &"reaction"
	for index: int in range(1, 151):
		round_event.round_id = index
		round_event.streak = index
		progress.apply(round_event)
	var modes: Array[StringName] = [&"classic", &"survival", &"marathon", &"extreme", &"category_master"]
	for index: int in 10:
		var run := _event(ProgressionEvent.Kind.RUN_COMPLETED, "week-run-%d" % index)
		run.run_id = run.event_id
		run.rounds = 1
		run.active_playtime_ms = 500
		run.mode_id = modes[index % modes.size()]
		run.timestamp = first
		progress.apply(run)
	_check(progress.data["profile"]["current_daily_streak"] == 1, "repeated qualifying runs count one day")
	for index: int in 5:
		var daily := _event(ProgressionEvent.Kind.DAILY_CHALLENGE_COMPLETED, "week-daily-%d" % index)
		daily.run_id = daily.event_id
		daily.timestamp = first + index * 86400
		daily.rounds = 10
		daily.challenge_id = DailyChallenge.new(ProgressionClock.day(daily.timestamp), 1000).id
		progress.apply(daily)
	_check(progress.data["profile"]["current_daily_streak"] == 5, "consecutive qualifying days form streak")
	_check(progress.data["profile"]["completed_weekly_challenges"] == 1, "weekly objectives complete")
	_check(progress.data["reward_ledger"].has(period_id), "weekly reward earned but unclaimed")
	var missions: Array[String] = []
	for id: String in progress.data["reward_ledger"]:
		if id.begins_with("mission:"):
			missions.append(id)
	_check(not missions.is_empty(), "mission rewards issued as objectives complete")
	progress = _reload(progress)
	progress.refresh(first + 7 * 86400)
	_check(progress.data["weekly_challenge"]["id"] != period_id, "weekly objectives roll over")
	var before: int = progress.data["profile"]["total_xp"]
	_check(progress.claim(period_id, first + 7 * 86400), "old weekly reward claimable after rollover")
	_check(progress.data["profile"]["total_xp"] >= before + 500, "weekly claim increases XP")
	if not missions.is_empty():
		_check(progress.claim(missions[0], first + 7 * 86400), "old mission is claimable after rollover")
		progress = _reload(progress)
		_check(not progress.claim(missions[0], first + 7 * 86400), "mission claim persists exactly once")
	_check(not progress.claim(period_id, first + 7 * 86400), "weekly claim persists exactly once")


func _reload(progress: PlayerProgression) -> PlayerProgression:
	return PlayerProgression.new(JSON.parse_string(JSON.stringify(progress.data)) as Dictionary)


func _event(kind: ProgressionEvent.Kind, id: String) -> ProgressionEvent:
	var event := ProgressionEvent.new()
	event.kind = kind
	event.event_id = id
	event.run_id = "run-a"
	event.mode_id = &"classic"
	event.duration_ms = 1000
	event.timestamp = AT
	event.score = 1
	event.active_playtime_ms = 100
	return event


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(description)
