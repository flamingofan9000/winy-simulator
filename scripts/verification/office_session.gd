class_name OfficeSession
extends RefCounted
## One working day: visitors, evidence gathering, decisions and the report.
## Holds no UI, so it can be driven by the office screen or by tests.

signal database_changed

var day_def: DayDefinition
var difficulty: int = 1
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var roster: Array[String] = []
var booths: Array[Encounter] = [null, null]
var booth_index: Array[int] = [-1, -1]
var active: int = 0
var database: Dictionary = {}
var corrupted: Array[String] = []
var report: Dictionary = {}
var used_events: Array = []
var queued: Array[Dictionary] = []
var resolved: Array = []
var next_screenshot: bool = false
var ui_broken: bool = false
var spawned: int = 0
var scan_retries: Dictionary = {}


func setup(day_number: int) -> void:
	day_def = Catalog.day(day_number)
	difficulty = GameManager.difficulty()
	rng.seed = hash("%d/%d" % [int(GameManager.campaign["seed"]), day_def.day])
	roster = EncounterGenerator.roster(day_def, rng)
	var met: int = int(GameManager.story_flag("hollow_day"))
	if EncounterGenerator.add_hollow(roster, day_def, int(GameManager.campaign["seed"]), met) and met == 0:
		GameManager.set_story_flag("hollow_day", day_def.day)
	database = Catalog.database()
	report = {"correct": 0, "wrong": 0, "unprocessed": 0, "earnings": 0, "mistakes": [], "incidents": []}
	var state: Dictionary = GameManager.campaign.get("day_state", {})
	if int(state.get("day", 0)) == day_def.day:
		resolved = (state.get("resolved", []) as Array).duplicate()
		report = (state.get("report", report) as Dictionary).duplicate(true)
		used_events = (state.get("events", []) as Array).duplicate()
		spawned = resolved.size()
	else:
		_morning()


## Consequences carried over from earlier days.
func _morning() -> void:
	if GameManager.story_flag("winycoin_audit") == 1:
		if GameManager.story_flag("audit_day") == 0:
			GameManager.set_story_flag("audit_day", day_def.day + 1)
		elif day_def.day >= int(GameManager.story_flag("audit_day")):
			GameManager.set_story_flag("winycoin_audit", 2)
			GameManager.add_money(-60)
			log_incident("Audit: WinyCoins rejected. $60 deducted.")
	if GameManager.has_upgrade("decorations"):
		GameManager.add_reputation(2)


func booth_count() -> int:
	return 2 if day_def.two_booths else 1


func current() -> Encounter:
	return booths[active]


func context() -> Dictionary:
	var learning: Dictionary = GameManager.campaign.get("learning", {})
	return {"difficulty": difficulty, "upgrades": GameManager.campaign.get("upgrades", []),
		"learning": learning, "history": GameManager.campaign.get("history", [])}


func fill_booths() -> void:
	for i: int in booth_count():
		if booths[i] == null:
			_spawn(i)
	if booths[active] == null and booths[1 - active] != null:
		active = 1 - active


func _spawn(slot: int) -> void:
	var character: String = ""
	var options: Dictionary = {}
	var index: int = -1
	# Asked for from MENU (solo 3D).
	if not GameManager.coop and int(GameManager.story_flag("hollow_next")) == 1:
		GameManager.set_story_flag("hollow_next", 0)
		character = "hollow"
	elif not queued.is_empty():
		var entry: Dictionary = queued.pop_front()
		character = str(entry["id"])
		options = entry
	else:
		var taken: Array = [booth_index[0], booth_index[1]]
		for i: int in roster.size():
			if not resolved.has(i) and not taken.has(i):
				index = i
				character = roster[i]
				break
	if character.is_empty():
		booth_index[slot] = -1
		return
	spawned += 1
	if next_screenshot:
		next_screenshot = false
		options["screenshot"] = true
	var local: RandomNumberGenerator = RandomNumberGenerator.new()
	local.seed = hash("%d/%d/%d" % [int(GameManager.campaign["seed"]), day_def.day, index if index >= 0 else 1000 + spawned])
	booths[slot] = EncounterGenerator.generate(day_def, character, local, context(), options)
	booth_index[slot] = index


func visitors_left() -> int:
	var count: int = queued.size()
	for i: int in roster.size():
		if not resolved.has(i):
			count += 1
	return count


func is_day_complete() -> bool:
	return visitors_left() == 0 and booths[0] == null and booths[1] == null


# ---------------------------------------------------------------- evidence

func note_check(method: String) -> void:
	if current() != null:
		current().checked[method] = true


func ask(question: String) -> Dictionary:
	var visitor: Encounter = current()
	var times: int = int(visitor.asked.get(question, 0))
	visitor.asked[question] = times + 1
	visitor.checked["questions"] = true
	visitor.annoyance += 1 + times
	var lines: DialogueSet = visitor.definition().dialogue
	if times > 0 or visitor.annoyance > 5:
		var complaint: String = lines.pick("annoyed", rng)
		return {"text": complaint + " " + str(visitor.answers[question]), "annoyed": true}
	return {"text": str(visitor.answers[question]), "annoyed": false}


func ask_trick() -> String:
	var visitor: Encounter = current()
	visitor.checked["trick"] = true
	visitor.asked["trick"] = 1
	visitor.annoyance += 1
	visitor.trick["lie"] = bool(visitor.trick.get("would_lie", false))
	return str(visitor.trick["line"])


func trick_question() -> String:
	var visitor: Encounter = current()
	return "Did you enjoy %s last week?" % visitor.trick["event"]


func accuse() -> String:
	var visitor: Encounter = current()
	visitor.annoyance += 3
	return visitor.definition().dialogue.pick("accused", rng)


## Why a scan cannot happen right now, or "" when it can.
func scan_problem(kind: String) -> String:
	var visitor: Encounter = current()
	if kind == "thumb":
		if not visitor.thumb["available"]:
			return "Visitor declines: \"%s\"" % (visitor.thumb["excuse"] if visitor.thumb["excuse"] != "" else "No thumbs today.")
	elif visitor.card.is_empty():
		return "No ID card was presented."
	elif bool(visitor.card.get("screenshot", false)):
		return "That is a screenshot of a card on a phone. The scanner refuses."
	var unreliable: float = 0.0
	if day_def.day >= 9:
		unreliable = 0.12
	if difficulty == 2:
		unreliable += 0.12
	if GameManager.has_upgrade("fast_scanner"):
		unreliable *= 0.4
	var key: String = visitor.uid + kind
	if not scan_retries.has(key) and rng.randf() < unreliable:
		scan_retries[key] = true
		return "SCANNER ERROR 0x57494E59. Please scan again."
	scan_retries[key] = true
	return ""


func perform_scan(kind: String) -> void:
	var visitor: Encounter = current()
	if visitor == null:
		return
	visitor.checked[kind] = true


func card_report(visitor: Encounter) -> PackedStringArray:
	var lines: PackedStringArray = []
	var card: Dictionary = visitor.card
	if card.is_empty():
		return lines
	lines.append("Name: %s" % card["name"])
	lines.append("Number: %s" % card["number"])
	var points: int = int(card.get("seal_points", 6))
	lines.append("%sSeal: %d-point star%s" % ["!" if points != 6 else "", points, "" if points == 6 else " (real seals have 6)"])
	var found: String = ""
	for id: String in database:
		if str(database[id]["employee_no"]) == str(card["number"]):
			found = str(database[id]["name"])
	if found.is_empty():
		lines.append("!Number is not on file.")
	elif found != str(card["name"]):
		lines.append("!Number belongs to %s." % found)
	else:
		lines.append("Number matches the record for %s." % found)
	if card.has("binary"):
		lines.append("Binary badge: %s" % card["binary"])
	if card.has("license"):
		lines.append("License key: %s" % card["license"])
	return lines


func request_signature() -> bool:
	var visitor: Encounter = current()
	if not visitor.signature["available"]:
		return false
	visitor.checked["signature"] = true
	return true


# ---------------------------------------------------------------- decisions

func decide(stamp: String) -> Dictionary:
	var visitor: Encounter = current()
	if visitor == null:
		return {}
	var correct: bool = stamp == visitor.truth
	var campaign: Dictionary = GameManager.campaign
	var reward: int = 0
	var consequence: String = ""
	var expression: String = "neutral"
	var topic: String = "approved" if stamp != "reject" else "rejected"
	if stamp == "shoot":
		topic = "shot"
		expression = "sweat" if visitor.truth == "shoot" else "angry"
	elif stamp == "riny":
		topic = "mistaken_riny"
		expression = "angry" if visitor.truth != "riny" else "sweat"
	elif stamp == "reject":
		expression = "angry" if visitor.truth != "reject" else "sweat"
	else:
		expression = "happy"
		if stamp == "staff" and visitor.character_id == "winy":
			topic = "mistaken_staff"
	if correct:
		reward = 50
		if visitor.time_left > visitor.patience * 0.5:
			reward += 15
		report["correct"] = int(report["correct"]) + 1
		campaign["correct"] = int(campaign["correct"]) + 1
		GameManager.add_reputation(2)
		if visitor.truth == "riny":
			var learning: Dictionary = campaign["learning"]
			for method: String in visitor.checked:
				if learning.has(method):
					learning[method] = int(learning[method]) + 1
	else:
		reward = -[15, 30, 40][difficulty]
		report["wrong"] = int(report["wrong"]) + 1
		campaign["wrong"] = int(campaign["wrong"]) + 1
		GameManager.add_reputation(-[3, 5, 6][difficulty])
		if stamp == "shoot":
			reward -= 50
			GameManager.add_reputation(-5)
		if visitor.truth in ["riny", "shoot"] and stamp != "reject":
			campaign["riny_admitted"] = int(campaign["riny_admitted"]) + 1
		if visitor.character_id == "winy" and stamp in ["riny", "reject", "shoot"]:
			campaign["winy_rejected"] = int(campaign["winy_rejected"]) + 1
		consequence = _consequence(visitor, stamp)
		(report["mistakes"] as Array).append("%s: %s, should have been %s. %s" % [
			visitor.definition().display_name, "SHOT" if stamp == "shoot" else "stamped " + stamp.to_upper(), visitor.truth.to_upper(),
			" ".join(EncounterSolver.solve(visitor, database)["reasons"])])
	report["earnings"] = int(report["earnings"]) + reward
	GameManager.add_money(reward)
	var line: String = visitor.definition().dialogue.pick(topic, rng, "OW! What was that for?!" if topic == "shot" else "...")
	_remember(visitor, stamp, correct)
	return {"correct": correct, "reward": reward, "consequence": consequence, "line": line, "expression": expression}


func _consequence(visitor: Encounter, stamp: String) -> String:
	var options: Array[String] = []
	if stamp == "shoot":
		options = [
			"That was a person. The rounds are rubber. The grievance is not.",
			"HR has taken your good chair. You shot a colleague.",
		]
	elif visitor.truth in ["riny", "shoot"]:
		options = [
			"Riny walks in, takes the good stapler, and renames the printer after himself.",
			"Riny is now hosting a meeting. Attendance is mandatory. It is about him.",
			"Riny has ordered 4,000 pickle smoothies on the company card.",
			"Riny replaced every photo in the lobby with a slightly smugger one.",
		]
	elif stamp == "riny":
		options = [
			"Security tackles an innocent employee with a foam noodle.",
			"The real one is escorted out and applies for his own job from the car park.",
			"HR opens a feelings inquiry. There is a form. It is nine feelings long.",
		]
	elif stamp == "reject":
		options = [
			"A rejected colleague now lives in the lobby and accepts visitors of his own.",
			"Payroll marks a real person as 'a rumour'.",
		]
	else:
		options = [
			"Someone unregistered wanders in and is immediately promoted.",
			"The wrong person now has the key to the snack cupboard. Morale collapses.",
			"A stranger joins the 3 p.m. meeting and improves it. This is somehow worse.",
		]
	return options[rng.randi_range(0, options.size() - 1)]


func _remember(visitor: Encounter, stamp: String, correct: bool) -> void:
	var history: Array = GameManager.campaign["history"]
	history.append({"day": day_def.day, "who": visitor.character_id, "claim": visitor.claim_name, "verdict": stamp, "correct": correct})
	while history.size() > 200:
		history.pop_front()


## Removes the visitor at the active booth once they have walked away.
func dismiss() -> void:
	if booth_index[active] >= 0:
		resolved.append(booth_index[active])
	booths[active] = null
	booth_index[active] = -1


## Returns "", "complain" or "leave" for the active booth.
func tick(delta: float) -> String:
	for i: int in 2:
		var visitor: Encounter = booths[i]
		if visitor == null:
			continue
		var rate: float = 1.0 if i == active else 0.35
		visitor.time_left = maxf(0.0, visitor.time_left - delta * rate)
	var here: Encounter = current()
	if here == null or here.time_left > 0.0:
		return ""
	# Easy visitors grumble but never walk out.
	if not here.complained or difficulty == 0:
		here.complained = true
		here.time_left = here.patience * 0.5
		return "complain"
	return "leave"


func timeout_leave() -> void:
	report["unprocessed"] = int(report["unprocessed"]) + 1
	GameManager.campaign["unprocessed"] = int(GameManager.campaign["unprocessed"]) + 1
	report["earnings"] = int(report["earnings"]) - 10
	GameManager.add_money(-10)
	GameManager.add_reputation(-2)
	(report["mistakes"] as Array).append("%s gave up waiting and left." % current().definition().display_name)


# ---------------------------------------------------------------- database

func is_corrupted(id: String) -> bool:
	return corrupted.has(id)


## Two records trade identifying details until someone restores them.
func swap_records() -> void:
	var ids: Array[String] = ["winy", "tiny"]
	if rng.randf() >= 0.5:
		ids[1] = "biny"
	var first: Dictionary = database[ids[0]]
	var second: Dictionary = database[ids[1]]
	for field: String in ["thumb", "signature", "desk", "lunch"]:
		var held: Variant = first[field]
		first[field] = second[field]
		second[field] = held
	for id: String in ids:
		if not corrupted.has(id):
			corrupted.append(id)
	database_changed.emit()


func restore_record(id: String) -> void:
	var clean: Dictionary = Catalog.database()
	var targets: Array[String] = []
	if GameManager.has_upgrade("db_recovery"):
		targets.assign(corrupted)
	else:
		targets.append(id)
	for target: String in targets:
		database[target] = clean[target]
		corrupted.erase(target)
	database_changed.emit()


## Multiplayer: ask the colleague who holds a file. Nothing to ask when alone.
func request_file(_id: String) -> void:
	pass


# ---------------------------------------------------------------- events

func roll_event() -> EventDefinition:
	var event: EventDefinition = EventDirector.roll(day_def, difficulty, rng, used_events)
	if event != null and event.id == "account_nag" and GameManager.has_upgrade("premium_license"):
		return null
	if event != null:
		used_events.append(event.id)
		if event.rarity == "rare" or event.rarity == "extreme":
			GameManager.record_rare_event(event.id)
	return event


func apply_effects(effects: PackedStringArray) -> void:
	for effect: String in effects:
		var parts: PackedStringArray = effect.split(":")
		var amount: int = parts[1].to_int() if parts.size() > 1 else 0
		match parts[0]:
			"money":
				GameManager.add_money(amount)
				report["earnings"] = int(report["earnings"]) + amount
			"rep":
				GameManager.add_reputation(amount)
			"flag":
				GameManager.set_story_flag(parts[1])
			"learn":
				for method: String in ["thumb", "signature"]:
					var learning: Dictionary = GameManager.campaign["learning"]
					learning[method] = int(learning[method]) + amount
			"db_swap":
				swap_records()
			"ui_break":
				ui_broken = true
			"next":
				if parts[1] == "screenshot":
					next_screenshot = true
				elif parts[1] == "two_winys":
					queued.append({"id": "winy"})
					queued.append({"id": "riny"})


func repair_interface() -> void:
	ui_broken = false


func log_incident(text: String) -> void:
	(report["incidents"] as Array).append(text)


# ---------------------------------------------------------------- saving

func save_state() -> void:
	GameManager.campaign["day_state"] = {"day": day_def.day, "resolved": resolved.duplicate(),
		"report": report.duplicate(true), "events": used_events.duplicate()}
	GameManager.persist()


func feedback() -> String:
	var total: int = int(report["correct"]) + int(report["wrong"]) + int(report["unprocessed"])
	var ratio: float = 1.0 if total == 0 else float(report["correct"]) / total
	if ratio >= 1.0:
		return "Flawless. Management is suspicious of you now."
	if ratio >= 0.8:
		return "Strong work. You have been upgraded from 'person' to 'resource'."
	if ratio >= 0.5:
		return "Acceptable. Please look at faces more, and at your lunch less."
	return "Management has reviewed your performance and is lying down."


func rating() -> String:
	var total: int = int(report["correct"]) + int(report["wrong"]) + int(report["unprocessed"])
	var ratio: float = 1.0 if total == 0 else float(report["correct"]) / total
	for row: Array in [[1.0, "S"], [0.85, "A"], [0.7, "B"], [0.5, "C"]]:
		if ratio >= float(row[0]):
			return str(row[1])
	return "D"
