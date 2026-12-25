class_name EncounterGenerator
extends RefCounted
## Builds visitors procedurally, then validates each one against the solver.

const QUESTIONS: Dictionary = {
	"number": "What is your employee number?",
	"desk": "Which desk is yours?",
	"manager": "Who is your manager?",
	"lunch": "What did you bring for lunch?",
	"department": "Which department are you in?",
	"breakfast": "What did you have for breakfast?",
}
## Winy and Riny are sometimes held: the desk will not stamp until the computer
## and the intercom have been used, and only the pass-phrase tells them apart.
const HOLDABLE: Array[String] = ["winy", "riny", "riny_pro"]
const HOLD_CHANCE: float = 0.33
const PHRASES: Array[String] = ["BLUE STAPLER", "QUIET BANANA", "SECOND TUESDAY", "DAMP CALENDAR", "PENNY SOUP",
	"LOUD CARPET", "NINE SPOONS", "POLITE BRICK", "WARM PRINTER", "SMALL THURSDAY", "PAPER OCTOPUS"]
const FAKE_EVENTS: Array[String] = ["llama day", "mandatory fog seminar", "stapler parade", "company submarine picnic", "bring-your-ceiling-to-work day"]
const JUNK: Array = [
	["sandwich", "A sandwich", "Wrapped with great care."], ["keys", "Keys", "Nine keys. Eight fit nothing."],
	["mug", "A blue mug", "World's Okayest Employee."], ["sock", "One sock", "Warm. Do not ask."],
	["memo", "A crumpled memo", "'Stop putting memos in pockets.'"], ["duck", "Rubber duck", "Used for debugging."],
	["gum", "Chewing gum", "Still in the packet, mercifully."], ["map", "Folded map", "A hand-drawn map of this lobby."],
]
const SHADY: Array = [
	["sword_charm", "Tiny sword keychain", "Very sharp for a keychain."],
	["how_to", "Book: 'Being Winy in 7 Days'", "Heavily highlighted."],
	["spare_tie", "Three spare ties", "Red, green, and 'undecided'."],
	["ink", "A fine-point pen", "For drawing small dots, presumably."],
]


## context: {"difficulty": int, "upgrades": Array, "learning": Dictionary, "history": Array}
static func generate(day: DayDefinition, character_id: String, rng: RandomNumberGenerator, context: Dictionary, options: Dictionary = {}) -> Encounter:
	var database: Dictionary = Catalog.database()
	if HOLDABLE.has(character_id) and not options.has("hold"):
		options = options.duplicate()
		options["hold"] = day.day >= 2 and rng.randf() < HOLD_CHANCE
	for attempt: int in 40:
		var visitor: Encounter = _build(day, character_id, rng, context, options)
		if _valid(visitor, day, context, database):
			return visitor
	# Fallback: the same person with no tricks and every tool available.
	var plain: Dictionary = options.duplicate()
	plain["plain"] = true
	return _build(day, character_id, rng, context, plain)


static func required_evidence(day: DayDefinition, difficulty: int) -> int:
	var wanted: int = 2
	if difficulty == 2 or (difficulty == 1 and day.day >= 8):
		wanted = 1
	var possible: int = 0
	if day.features.has("thumb"):
		possible += 1
	if day.features.has("signature"):
		possible += 1
	return clampi(wanted, 1, maxi(possible, 1))


static func _valid(visitor: Encounter, day: DayDefinition, context: Dictionary, database: Dictionary) -> bool:
	if not EncounterSolver.is_solvable(visitor, database):
		return false
	# A held case is settled by the one thing the hold is about.
	if not visitor.hold.is_empty():
		return true
	return EncounterSolver.decisive_count(visitor, database) >= required_evidence(day, int(context.get("difficulty", 1)))


## The characters for a whole day, guests included, in arrival order.
static func roster(day: DayDefinition, rng: RandomNumberGenerator) -> Array[String]:
	var list: Array[String] = []
	var total: int = maxi(day.visitors, day.guests.size() + 2)
	var fillers: int = total - day.guests.size()
	var riny_count: int = clampi(roundi(fillers * day.riny_ratio), 1, maxi(1, fillers - 1))
	for i: int in fillers:
		list.append("riny" if i < riny_count else "winy")
	for i: int in range(list.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var swap: String = list[i]
		list[i] = list[j]
		list[j] = swap
	# The very first visitor of the game is always the real Winy.
	if day.day == 1:
		var at: int = list.find("winy")
		list[at] = list[0]
		list[0] = "winy"
	for guest: String in day.guests:
		list.insert(rng.randi_range(1, list.size()), guest)
	return list


## Swaps one of the day's Rinys for the Hollow One. It is certain the first time a
## campaign reaches day four or later (`first_day` 0), then turns up some days.
## Chosen from its own seed, so reloading a day keeps the same queue.
static func add_hollow(list: Array, day: DayDefinition, seed_value: int, first_day: int) -> bool:
	if day.day < 4:
		return false
	if first_day != 0 and first_day != day.day:
		var chance: RandomNumberGenerator = RandomNumberGenerator.new()
		chance.seed = hash("hollow/%d/%d" % [seed_value, day.day])
		if chance.randf() >= 0.4:
			return false
	var at: int = list.rfind("riny")
	if at < 0:
		return false
	list[at] = "hollow"
	return true


static func _build(day: DayDefinition, character_id: String, rng: RandomNumberGenerator, context: Dictionary, options: Dictionary) -> Encounter:
	var difficulty: int = int(context.get("difficulty", 1))
	var definition: CharacterDefinition = Catalog.character(character_id)
	var plain: bool = bool(options.get("plain", false))
	var visitor: Encounter = Encounter.new()
	visitor.character_id = character_id
	visitor.uid = "%d-%d" % [day.day, rng.randi()]
	visitor.look = definition.look.duplicate(true)
	visitor.truth = definition.verdict
	visitor.claim_id = character_id
	visitor.claim_name = definition.display_name
	visitor.patience = [180.0, 120.0, 90.0][difficulty]
	if (context.get("upgrades", []) as Array).has("furniture"):
		visitor.patience *= 1.3
	visitor.time_left = visitor.patience
	var has_thumb: bool = day.features.has("thumb")
	var has_signature: bool = day.features.has("signature")

	match character_id:
		"winy":
			_build_winy(visitor, day, rng, difficulty, plain)
		"riny", "riny_pro":
			_build_riny(visitor, day, rng, context, plain)
		"hollow":
			visitor.truth = "shoot"
			visitor.claim_id = "winy"
			visitor.claim_name = "Winy"
			visitor.card = {"name": "Winy", "number": "0043", "seal_points": 6}
			_set_biometrics(visitor, has_thumb, "SMOOTH", has_signature, "loop")
		"gary":
			visitor.claim_id = ""
			if rng.randf() < 0.5:
				visitor.card = {"name": "Gary", "number": "LOYALTY-9", "seal_points": 6}
			_set_biometrics(visitor, has_thumb, "UNKNOWN", has_signature, "scribble")
		"unregistered_winy":
			visitor.claim_id = ""
			visitor.claim_name = "Winy"
			visitor.card = {"name": "Winy", "number": "0000", "seal_points": 6}
			_set_biometrics(visitor, has_thumb, "UNKNOWN", has_signature, "scribble")
		_:
			_build_staff(visitor, definition, day, rng, plain)

	# A screenshot is only fair when a thumb or signature pad can settle the case.
	if options.get("screenshot", false) and not visitor.card.is_empty() and (has_thumb or has_signature):
		visitor.card["screenshot"] = true
	_add_answers(visitor, definition, day, rng, context)
	if bool(options.get("hold", false)):
		_put_on_hold(visitor, day, rng, has_thumb, has_signature)
	_add_belongings(visitor, day, rng)
	_add_history(visitor, rng, context)
	var topic: String = "greet"
	var previous: String = _last_verdict(character_id, context)
	if previous == "rejected" and definition.dialogue.lines.has("recurring_rejected"):
		topic = "recurring_rejected"
	elif previous == "approved" and rng.randf() < 0.6:
		topic = "recurring_approved"
	visitor.greeting = definition.dialogue.pick(topic, rng)
	if day.day >= 2 and visitor.truth == "riny" and character_id != "hollow" and rng.randf() < 0.75:
		visitor.greeting = Catalog.character("winy").dialogue.pick("greet", rng)
	return visitor


## A held Riny has done his homework: face, card and pads all pass. A held Winy
## can look as odd as ever. Either way the pass-phrase is what decides.
static func _put_on_hold(visitor: Encounter, day: DayDefinition, rng: RandomNumberGenerator, has_thumb: bool, has_signature: bool) -> void:
	var on_file: int = posmod(day.day * 5, PHRASES.size())
	var said: int = on_file
	visitor.patience *= 1.3
	visitor.time_left = visitor.patience
	if visitor.truth == "riny":
		said = posmod(on_file + rng.randi_range(1, PHRASES.size() - 1), PHRASES.size())
		visitor.look = Catalog.character("winy").look.duplicate(true)
		visitor.card = {"name": "Winy", "number": "0043", "seal_points": 6}
		_set_biometrics(visitor, has_thumb, "WHORL", has_signature, "loop")
		visitor.nervous = false
	visitor.hold = {"phrase": PHRASES[on_file]}
	var wording: Array[String] = ["It's %s.", "Today's? %s.", "%s. I wrote it on my hand."]
	visitor.answers["phrase"] = wording[rng.randi_range(0, wording.size() - 1)] % PHRASES[said]


static func _set_biometrics(visitor: Encounter, has_thumb: bool, pattern: String, has_signature: bool, style: String) -> void:
	visitor.thumb = {"available": has_thumb, "pattern": pattern, "residue": false, "excuse": ""}
	visitor.signature = {"available": has_signature, "style": style, "traced": false, "excuse": ""}


## Takes one biometric tool away, with an excuse.
static func _withhold(visitor: Encounter, rng: RandomNumberGenerator) -> void:
	if not (visitor.thumb["available"] and visitor.signature["available"]):
		return
	if rng.randf() < 0.5:
		visitor.thumb["available"] = false
		visitor.thumb["excuse"] = ["My thumb has jam on it.", "I left my thumb at home. Figure of speech.", "Thumb's off duty."][rng.randi_range(0, 2)]
	else:
		visitor.signature["available"] = false
		visitor.signature["excuse"] = ["Wrist cramp. Too much synergy.", "I don't sign before lunch.", "My pen is shy."][rng.randi_range(0, 2)]


static func _build_winy(visitor: Encounter, day: DayDefinition, rng: RandomNumberGenerator, difficulty: int, plain: bool) -> void:
	visitor.card = {"name": "Winy", "number": "0043", "seal_points": 6}
	_set_biometrics(visitor, day.features.has("thumb"), "WHORL", day.features.has("signature"), "loop")
	if plain:
		return
	var messy: float = [0.5, 1.0, 1.35][difficulty]
	if day.day >= 2 and rng.randf() < 0.16 * messy:
		visitor.card = {}
	if day.day >= 3 and rng.randf() < 0.3 * messy:
		visitor.look["hat"] = true
	if day.day >= 4 and rng.randf() < 0.2 * messy:
		visitor.look["accessory"] = "bandage_l"
		visitor.look["mole"] = ""
	if day.day >= 3 and rng.randf() < 0.22 * messy:
		visitor.look["tie"] = "#b0302c"
	visitor.nervous = rng.randf() < 0.25 * messy
	if day.day >= 6 and rng.randf() < 0.2 * messy:
		_withhold(visitor, rng)


static func _build_riny(visitor: Encounter, day: DayDefinition, rng: RandomNumberGenerator, context: Dictionary, plain: bool) -> void:
	var difficulty: int = int(context.get("difficulty", 1))
	var pro: bool = visitor.character_id == "riny_pro"
	visitor.truth = "riny"
	visitor.claim_id = "winy"
	visitor.claim_name = "Winy"
	visitor.card = {"name": "Winy", "number": "0043", "seal_points": 6}
	_set_biometrics(visitor, day.features.has("thumb"), "ARCH", day.features.has("signature"), "hook")
	var biometrics: bool = day.features.has("thumb") or day.features.has("signature")
	if not biometrics:
		# Orientation: the mistakes are easy to see.
		if rng.randf() < 0.5 and day.day == 1:
			visitor.card = {"name": "Riny", "number": "0431", "seal_points": 6}
		else:
			visitor.card["seal_points"] = 5
		return
	_pass_for_winy(visitor, day, rng, difficulty)
	if plain:
		return
	var sly: float = [0.4, 1.0, 1.4][difficulty] * clampf(day.day / 8.0, 0.3, 1.4)
	if day.day >= 3 and rng.randf() < 0.45 * sly:
		visitor.look["tie"] = "#2f8f4e"
	if day.day >= 3 and rng.randf() < 0.25 * sly:
		visitor.look["hat"] = true
	if day.day < 7 and rng.randf() < 0.3:
		visitor.card["seal_points"] = 5
	if day.day >= 4 and rng.randf() < 0.15 * sly:
		visitor.look["mole"] = "l"
		visitor.look["smudged"] = true
	var fakes: Array[String] = []
	var learned: String = favourite_method(context.get("learning", {}))
	if day.day >= 4 and not learned.is_empty() and rng.randf() < [0.1, 0.4, 0.6][difficulty]:
		fakes.append(learned)
	if pro:
		fakes.append(["thumb", "signature"][rng.randi_range(0, 1)])
	elif day.day >= 7 and rng.randf() < 0.15 * sly:
		fakes.append(["thumb", "signature", "card"][rng.randi_range(0, 2)])
	for fake: String in fakes:
		match fake:
			"thumb":
				visitor.thumb["pattern"] = "WHORL"
				visitor.thumb["residue"] = true
			"signature":
				visitor.signature["style"] = "loop"
				visitor.signature["traced"] = true
			"card":
				visitor.card["seal_points"] = 5
			"face":
				visitor.look["mole"] = "l"
				visitor.look["smudged"] = true
	if day.day >= 8 and rng.randf() < 0.25 * sly:
		_withhold(visitor, rng)
	if day.day >= 6 and rng.randf() < 0.1:
		visitor.card = {}
	visitor.nervous = rng.randf() < 0.15


## From the second day he dresses the part: Winy's face, with each of his own
## habits only now and then showing through, less on harder shifts.
static func _pass_for_winy(visitor: Encounter, day: DayDefinition, rng: RandomNumberGenerator, difficulty: int) -> void:
	var own: Dictionary = visitor.look
	visitor.look = Catalog.character("winy").look.duplicate(true)
	var slip: float = [1.3, 1.0, 0.65][difficulty] * (1.0 if day.day < 7 else 0.7)
	for habit: Array in [["hair_style", 0.35], ["mole", 0.3], ["eyes", 0.2], ["tie", 0.2], ["accessory", 0.25]]:
		if rng.randf() < float(habit[1]) * slip:
			visitor.look[habit[0]] = own[habit[0]]


## Which check the player leans on, once it is obvious enough for Riny to notice.
static func favourite_method(learning: Dictionary) -> String:
	var best: String = ""
	var most: int = 2
	for method: String in ["thumb", "signature", "card", "face"]:
		if int(learning.get(method, 0)) > most:
			most = int(learning[method])
			best = method
	return best


static func _build_staff(visitor: Encounter, definition: CharacterDefinition, day: DayDefinition, rng: RandomNumberGenerator, plain: bool) -> void:
	var record: Dictionary = definition.record
	visitor.truth = "staff"
	visitor.card = {"name": definition.display_name, "number": str(record["employee_no"]), "seal_points": 6}
	_set_biometrics(visitor, day.features.has("thumb"), str(record["thumb"]), day.features.has("signature"), str(record["signature"]))
	# Some colleagues turn up without what their rule demands.
	var lapsed: bool = not plain and definition.requirement != "" and rng.randf() < 0.3
	if lapsed:
		visitor.truth = "reject"
	match definition.requirement:
		"binary":
			visitor.card["binary"] = "11001" if lapsed else str(record["binary"])
		"license":
			visitor.card["license"] = "WE-EXPIRED-0000" if lapsed else str(record["license"])
		"cert":
			var serial: String = "RF-9022" if lapsed else str(record["cert"])
			visitor.belongings.append({"id": "cert", "name": "Refurbishment certificate", "note": "Serial %s. 'Tested: probably works.'" % serial, "proof": "cert", "serial": serial})
		"sticker":
			if not lapsed:
				visitor.belongings.append({"id": "sticker", "name": "Extended Support sticker", "note": "Valid. Cost extra.", "proof": "sticker"})
		"tpm":
			if not lapsed:
				visitor.belongings.append({"id": "tpm", "name": "TPM 2.0 chip", "note": "A small, very important square.", "proof": "tpm"})
		"permit":
			if not lapsed:
				visitor.belongings.append({"id": "permit", "name": "IT Install Permit", "note": "Signed by IT. Stamped 'fine, whatever'.", "proof": "permit"})


static func _add_answers(visitor: Encounter, definition: CharacterDefinition, day: DayDefinition, rng: RandomNumberGenerator, context: Dictionary) -> void:
	var record: Dictionary = definition.record.duplicate()
	var fields: Dictionary = {"number": "employee_no", "desk": "desk", "manager": "manager", "lunch": "lunch", "department": "department"}
	var impostor: bool = visitor.truth == "riny" or visitor.truth == "shoot"
	var winy_record: Dictionary = Catalog.character("winy").record
	var study: float = clampf(0.35 + day.day * 0.04 + int(context.get("difficulty", 1)) * 0.1, 0.0, 0.9)
	for question: String in QUESTIONS:
		var value: String = ""
		if fields.has(question):
			var field: String = fields[question]
			if impostor:
				var riny_record: Dictionary = Catalog.character("riny").record
				var knows: bool = rng.randf() < study
				value = str(winy_record[field]) if knows else str(riny_record[field])
			elif visitor.character_id == "winy" and winy_record.has("old_" + field) and day.day >= 3 and rng.randf() < 0.25:
				value = str(winy_record["old_" + field])
			else:
				value = str(record.get(field, "?"))
		var voice: DialogueSet = Catalog.character("winy").dialogue if impostor and day.day >= 2 else definition.dialogue
		var line: String = voice.pick(question, rng)
		line = line.replace("{employee_no}", value).replace("{desk}", value).replace("{manager}", value)
		line = line.replace("{lunch}", value).replace("{department}", value)
		visitor.answers[question] = line
	var event: String = FAKE_EVENTS[rng.randi_range(0, FAKE_EVENTS.size() - 1)]
	var lie: bool = impostor and rng.randf() < 0.8
	visitor.trick = {"event": event, "lie": false, "would_lie": lie,
		"line": definition.dialogue.pick("trick_lie" if lie else "trick_truth", rng).replace("{event}", event)}


static func _add_belongings(visitor: Encounter, day: DayDefinition, rng: RandomNumberGenerator) -> void:
	if not day.features.has("belongings"):
		return
	var first: int = rng.randi_range(0, JUNK.size() - 1)
	var picks: Array = [JUNK[first], JUNK[(first + rng.randi_range(1, JUNK.size() - 1)) % JUNK.size()]]
	# Suspicious items hint, but never prove: Winy borrows things too.
	var odds: float = 0.35 if visitor.truth in ["riny", "shoot"] else 0.15
	if rng.randf() < odds:
		picks.append(SHADY[rng.randi_range(0, SHADY.size() - 1)])
	for row: Array in picks:
		visitor.belongings.append({"id": row[0], "name": row[1], "note": row[2], "proof": ""})


static func _last_verdict(character_id: String, context: Dictionary) -> String:
	var history: Array = context.get("history", [])
	for i: int in range(history.size() - 1, -1, -1):
		var entry: Dictionary = history[i]
		if entry.get("who", "") == character_id:
			return "rejected" if entry.get("verdict", "") == "reject" else "approved"
	return ""


static func _add_history(visitor: Encounter, rng: RandomNumberGenerator, context: Dictionary) -> void:
	var lines: PackedStringArray = []
	var seen: Array = context.get("history", [])
	for i: int in range(seen.size() - 1, -1, -1):
		var entry: Dictionary = seen[i]
		if entry.get("claim", "") == visitor.claim_name and lines.size() < 4:
			lines.append("Day %d: stamped %s." % [int(entry.get("day", 0)), str(entry.get("verdict", "?")).to_upper()])
	if visitor.claim_id == "winy":
		lines.append("Note: moved from desk 2A to 4B. Manager was Mr. Oldham, now Mrs. Penn.")
		lines.append("Note: switched from egg salad to cheese sandwich.")
	if lines.is_empty():
		lines.append("No previous visits." if rng.randf() < 0.7 else "One visit, date smudged.")
	visitor.history = lines
