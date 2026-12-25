class_name DialogueSet
extends Resource
## Lines grouped by situation, for one character.

@export var lines: Dictionary = {}


func pick(topic: String, rng: RandomNumberGenerator, fallback: String = "...") -> String:
	var options: Array = lines.get(topic, [])
	if options.is_empty():
		return fallback
	return str(options[rng.randi_range(0, options.size() - 1)])
