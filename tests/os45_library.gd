extends RefCounted

## OS45 Phase E: game library (counts from the registry, search, filters, detail sheet, EN/TR names),
## single-game practice configuration and first-encounter tutorial tracking.

const LIBRARY: String = "res://scenes/game_library.tscn"


func run(runner: Node, check: Callable, _directory: String) -> void:
	var saved_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	var registry: MiniGameRegistry = (load("res://data/game_rules.tres") as GameRules).registry
	var missing: Array[String] = []
	for locale: String in ["en", "tr"]:
		TranslationServer.set_locale(locale)
		for definition: MiniGameDefinition in registry.definitions:
			var key: String = GameCatalog.title_key(definition.id)
			if TranslationServer.translate(key) == key:
				missing.append(locale + ":" + key)
		for key: StringName in GameCatalog.FILTERS:
			if TranslationServer.translate("LIBRARY_" + String(key).to_upper()) == "LIBRARY_" + String(key).to_upper():
				missing.append(locale + ":LIBRARY_" + String(key).to_upper())
	TranslationServer.set_locale("en")
	check.call(missing.is_empty(), "every game name and library filter is localized in EN and TR %s" % [missing.slice(0, 6)])
	var view := SubViewport.new()
	view.size = Vector2i(1080, 2337)
	runner.add_child(view)
	var screen := (load(LIBRARY) as PackedScene).instantiate() as Control
	view.add_child(screen)
	for index: int in 4:
		await runner.get_tree().process_frame
	var grid := screen.find_child("Games", true, false) as GridContainer
	var count := screen.find_child("Count", true, false) as Label
	var enabled: int = registry.definitions.filter(func(d: MiniGameDefinition) -> bool: return d.enabled).size()
	var more := screen.find_child("More", true, false) as Button
	check.call(grid.get_children().all(func(card: Node) -> bool: return (card.find_children("*", "Label", true, false)[0] as Label).size.y >= 20.0),
		"every card shows its game name")
	check.call(grid.get_child_count() == 24 and more.visible, "the library opens with one page instead of a long list")
	while more.visible:
		more.pressed.emit()
	await runner.get_tree().process_frame
	check.call(grid.get_child_count() == enabled and count.text == "%d games" % enabled,
		"library lists every registered game and the count comes from the registry (%d)" % enabled)
	(screen.find_child("memory", true, false) as Button).pressed.emit()
	await runner.get_tree().process_frame
	var memory: Array = screen.call("visible_games")
	check.call(not memory.is_empty() and memory.all(func(d: MiniGameDefinition) -> bool: return &"memory" in GameCatalog.groups(d))
		and memory.any(func(d: MiniGameDefinition) -> bool: return d.id == &"path_memory"), "the Memory filter shows memory games only")
	for family: StringName in GameCatalog.FAMILIES:
		(screen.find_child(String(family), true, false) as Button).pressed.emit()
		var shown: Array = screen.call("visible_games")
		check.call(shown.size() >= 5 and shown.all(func(d: MiniGameDefinition) -> bool: return d.family_id() == family),
			"%s lists its own %d games" % [family, shown.size()])
	(screen.find_child("all", true, false) as Button).pressed.emit()
	var search := screen.find_child("Search", true, false) as LineEdit
	search.text = "logic gr"
	search.text_changed.emit(search.text)
	await runner.get_tree().process_frame
	var found: Array = screen.call("visible_games")
	check.call(found.size() == 1 and found[0].id == &"logic_grid", "search matches localized names")
	search.text = "zzzz"
	search.text_changed.emit(search.text)
	await runner.get_tree().process_frame
	check.call((screen.call("visible_games") as Array).is_empty() and (screen.find_child("LIBRARY_EMPTY", true, false) != null
		or screen.get("_empty").visible), "an empty search shows the empty state")
	var game: MiniGameDefinition = registry.definitions.filter(func(d: MiniGameDefinition) -> bool: return d.id == &"precision_stop")[0]
	screen.call("open_detail", game)
	await runner.get_tree().process_frame
	var detail: Node = screen.find_child("Detail", true, false)
	var objective := detail.find_child("Objective", true, false) as Label if detail != null else null
	check.call(detail != null and detail.find_child("Practice", true, false) != null and detail.find_child("Tiers", true, false).get_child_count() == 4
		and objective != null and not objective.text.contains("_"), "the detail sheet shows a localized objective, four tiers and Practice")
	SaveService.store.set_favorite_game(game.id, false)
	screen.set("_favorites", SaveService.store.favorite_games())
	(detail.find_child("Favorite", true, false) as Button).pressed.emit()
	screen.call("close_detail")
	search.text = ""
	search.text_changed.emit("")
	(screen.find_child("favorites", true, false) as Button).pressed.emit()
	var favorites: Array = screen.call("visible_games")
	check.call(not favorites.is_empty() and favorites[0].id == game.id and SaveService.store.favorite_games().front() == game.id,
		"a favourite is saved and listed under its own filter %s %s" % [favorites.size(), SaveService.store.favorite_games()])
	SaveService.store.set_favorite_game(game.id, false)
	screen.queue_free()
	view.queue_free()
	SaveService.persist()
	_levels(check)
	var run: RunConfiguration = ModePresentation.configured_run(&"zen", GameCatalog.practice_duration(game), &"",
		GameCatalog.practice_level(game, 3))
	run.practice_game = game.id
	run.allow_color_only = true
	var validated: RunConfiguration = run.validated(registry) as RunConfiguration
	var pool: Array[MiniGameDefinition] = ModePolicy.eligible_for(registry, run.snapshot(), run.practice_difficulty)
	check.call(validated != null and pool.size() == 1 and pool[0].id == &"precision_stop" and not run.snapshot().record_eligible
		and run.practice_difficulty == 9, "single-game practice runs only that game in untimed Zen at the chosen tier, without records")
	var classic := ModePresentation.configured_run(&"classic", 3000, &"", 0)
	classic.practice_game = &"precision_stop"
	check.call(classic.validated(registry) == null, "single-game practice is rejected outside Zen")
	check.call(GameCatalog.practice_level(game, 0) == game.minimum_difficulty, "practice never goes below a game's unlock level")
	var store: SaveStore = SaveService.store
	var before: bool = store.tutorial_seen(&"math_chain")
	store.mark_tutorial_seen(&"math_chain")
	check.call(not before and store.tutorial_seen(&"math_chain") and not store.tutorial_seen(&"logic_grid"),
		"first-encounter tutorials are tracked per game id and version")
	TranslationServer.set_locale(saved_locale)


## Four levels name the round time; text size, contrast and motion are never touched by them.
func _levels(check: Callable) -> void:
	var store: SaveStore = SaveService.store
	var before: Array = [store.round_duration_ms, store.reduced_motion, store.high_contrast, store.game_text_size(),
		store.preferred_practice_difficulty()]
	var aids: Array = [store.reduced_motion, store.high_contrast, store.game_text_size()]
	var seen: Array = []
	for id: StringName in PlayLevel.IDS:
		SettingsService.set_play_level(id)
		seen.append([store.round_duration_ms, store.preferred_practice_difficulty()])
		check.call(PlayLevel.for_duration(store.round_duration_ms) == id, "%s is read back from the round time" % id)
	check.call(seen == [[5000, 2], [3000, 5], [2000, 7], [1000, 9]], "levels set 5, 3, 2 and 1 second rounds %s" % [seen])
	check.call(aids == [store.reduced_motion, store.high_contrast, store.game_text_size()], "a level never changes an accessibility setting")
	SettingsService.set_round_duration(4000)
	check.call(PlayLevel.label_key(PlayLevel.for_duration(store.round_duration_ms)) == "PLAY_LEVEL_CUSTOM", "four seconds is a custom level")
	SettingsService.set_play_level(&"kids")
	check.call(store.round_duration_ms == 4000, "an unknown level changes nothing")
	store.round_duration_ms = before[0]
	store.set_preferred_practice_difficulty(before[4])
	SettingsService.set_game_text_size(before[3])
