class_name ChallengeSolvabilityValidator
extends RefCounted


static func validate(game: BaseMiniGame) -> bool:
	if game == null or game.context == null:
		return false
	var context: MiniGameContext = game.context
	var definition: MiniGameDefinition = context.definition
	if definition == null or not definition.is_valid():
		return false
	if not context.challenge.is_empty():
		return not RankedCatalog.seeded(str(definition.id)) and RankedCatalog.supports(str(definition.id), context.duration_ms) \
			and game.is_challenge_valid()
	if context.duration_ms not in RoundDuration.VALUES:
		return false
	if context.duration_ms < definition.minimum_duration_at(context.difficulty) or context.duration_ms > definition.maximum_duration_ms:
		return false
	if context.difficulty < definition.minimum_difficulty or context.difficulty > definition.maximum_difficulty:
		return false
	if definition.input_type not in MiniGameDefinition.InputType.values():
		return false
	if context.modifier != null and not ChallengeModifierRegistry.is_compatible(
			context.modifier, definition, context.difficulty, context.duration_ms):
		return false
	return game.is_challenge_valid()
