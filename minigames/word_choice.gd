class_name WordChoice
extends AdvancedChoice

## OS46 language games: missing_letter, real_word, odd_word and word_opposites. The words follow the app language
## and are fixed when the round is built. Local modes only, so players never compare different languages.

var data: Dictionary = {}


func prepare() -> bool:
	var rng: RandomNumberGenerator = SeededChoiceGenerator.seeded(context.seed_value)
	_kind = context.definition.id
	tier = MiniGameDefinition.tier_for_difficulty(context.difficulty)
	var locale: String = WordBank.language()
	var count: int = [4, 4, 6, 6][tier]
	var options: Array[String] = []
	data = {"locale": locale}
	match _kind:
		&"missing_letter":
			var word: String = _pick(WordBank.list("spell", locale), rng)
			# Easy hides a letter near the start of the word; later tiers hide any letter but the first.
			var at: int = rng.randi_range(1, 2) if tier == Tier.EASY else rng.randi_range(1, word.length() - 1)
			data.merge({"word": word, "at": at})
			options.append(word[at])
			var letters: String = WordBank.WORDS[locale]["letters"]
			for index: int in SeededChoiceGenerator.order(letters.length(), rng):
				if options.size() < count and letters[index] not in options:
					options.append(letters[index])
		&"real_word":
			var words: Array = WordBank.list("spell", locale)
			var order: Array[int] = SeededChoiceGenerator.order(words.size(), rng)
			options.append(words[order[0]])
			for index: int in range(1, [3, 4, 5, 6][tier]):
				options.append(WordBank.misspell(words[order[index]], rng))
		&"odd_word":
			var groups: Array = WordBank.list("groups", locale)
			var order: Array[int] = SeededChoiceGenerator.order(groups.size(), rng)
			var same: Array = groups[order[0]]
			data["group"] = order[0]
			options.append(_pick(groups[order[1]], rng))
			for index: int in SeededChoiceGenerator.order(same.size(), rng).slice(0, count - 1):
				options.append(same[index])
		&"word_opposites":
			var pairs: Array = WordBank.list("opposites", locale)
			var order: Array[int] = SeededChoiceGenerator.order(pairs.size(), rng)
			var side: int = rng.randi_range(0, 1)
			data["word"] = pairs[order[0]][side]
			options.append(pairs[order[0]][1 - side])
			for index: int in range(1, count):
				options.append(pairs[order[index]][rng.randi_range(0, 1)])
		_:
			return false
	var places: Array[int] = SeededChoiceGenerator.order(options.size(), rng)
	labels.resize(options.size())
	for index: int in options.size():
		labels[places[index]] = options[index]
	correct_index = places[0]
	build_grid(String(_kind).to_upper())
	return true


static func _pick(words: Array, rng: RandomNumberGenerator) -> String:
	return words[rng.randi_range(0, words.size() - 1)]


func is_challenge_valid() -> bool:
	if correct_index < 0 or correct_index >= cells.size() or cells.size() != labels.size():
		return false
	var answers: Array[int] = []
	for index: int in labels.size():
		if labels.count(labels[index]) != 1:
			return false
		if _fits(labels[index]):
			answers.append(index)
	return answers == [correct_index]


func _fits(option: String) -> bool:
	var locale: String = data["locale"]
	match _kind:
		&"missing_letter":
			var word: String = data["word"]
			return word.substr(0, data["at"]) + option + word.substr(int(data["at"]) + 1) in WordBank.list("spell", locale)
		&"real_word":
			return option in WordBank.list("spell", locale)
		&"odd_word":
			return option not in WordBank.list("groups", locale)[data["group"]]
	return [data["word"], option] in WordBank.list("opposites", locale) or [option, data["word"]] in WordBank.list("opposites", locale)


func _draw() -> void:
	super()
	var text: String = ""
	if _kind == &"missing_letter":
		text = data["word"].substr(0, data["at"]) + "_" + data["word"].substr(int(data["at"]) + 1)
	elif _kind == &"word_opposites":
		text = data["word"]
	if not text.is_empty():
		_draw_fitted(text, _reference_rect, roundi(_reference_rect.size.y * 0.42))


func draw_choice(index: int, cell: Rect2) -> void:
	draw_card(cell)
	_draw_fitted(labels[index], cell, answer_font())


func _draw_fitted(text: String, box: Rect2, font_size: int) -> void:
	var width: float = get_theme_default_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	draw_label(text, box.get_center(), floori(font_size * minf(1.0, box.size.x * 0.88 / maxf(1.0, width))))
