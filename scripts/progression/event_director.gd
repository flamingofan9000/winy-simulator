class_name EventDirector
extends RefCounted
## Chooses random events by rarity. Effects are applied by the office session.

const WEIGHTS: Dictionary = {"common": 60.0, "uncommon": 28.0, "rare": 10.0, "extreme": 2.0}


static func roll(day: DayDefinition, difficulty: int, rng: RandomNumberGenerator, used: Array) -> EventDefinition:
	var chance: float = day.event_chance + (0.1 if difficulty == 2 else 0.0)
	if rng.randf() >= chance:
		return null
	return pick(day.day, difficulty, rng, used)


static func pick(day_number: int, difficulty: int, rng: RandomNumberGenerator, used: Array) -> EventDefinition:
	var pools: Dictionary = {}
	for event: EventDefinition in Catalog.events():
		if event.min_day <= day_number and not used.has(event.id):
			if not pools.has(event.rarity):
				pools[event.rarity] = []
			(pools[event.rarity] as Array).append(event)
	var total: float = 0.0
	var weights: Dictionary = {}
	for rarity: String in pools:
		var weight: float = WEIGHTS[rarity]
		if difficulty == 2 and (rarity == "rare" or rarity == "extreme"):
			weight *= 2.0
		weights[rarity] = weight
		total += weight
	if total <= 0.0:
		return null
	var roll_value: float = rng.randf() * total
	for rarity: String in weights:
		roll_value -= float(weights[rarity])
		if roll_value <= 0.0:
			var pool: Array = pools[rarity]
			return pool[rng.randi_range(0, pool.size() - 1)]
	return null
