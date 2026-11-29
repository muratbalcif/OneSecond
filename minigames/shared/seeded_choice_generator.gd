class_name SeededChoiceGenerator
extends RefCounted


static func seeded(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


static func order(count: int, rng: RandomNumberGenerator) -> Array[int]:
	var result: Array[int] = []
	result.assign(range(count))
	for index: int in range(count - 1, 0, -1):
		var other: int = rng.randi_range(0, index)
		var value: int = result[index]
		result[index] = result[other]
		result[other] = value
	return result


static func around(answer: int, minimum: int, rng: RandomNumberGenerator) -> Array[int]:
	var first: int = maxi(minimum, answer - rng.randi_range(0, 3))
	var result: Array[int] = []
	for index: int in order(4, rng):
		result.append(first + index)
	return result
