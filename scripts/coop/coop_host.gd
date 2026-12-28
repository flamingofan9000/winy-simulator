class_name CoopHost
extends Node
## The authoritative session. Lives on the host only, survives scene changes,
## and owns the campaign, every visitor, every verdict and every dollar.

const STAMPS: Array[String] = ["winy", "riny", "staff", "reject"]
const BOARD_KINDS: Array[String] = ["record", "discrepancy", "camera", "document", "clue"]
const QUESTION_KEYS: Array[String] = ["number", "desk", "manager", "lunch", "department", "breakfast", "trick", "accuse", "phrase"]
const CHECKS: Array[String] = ["database", "face", "history", "cameras", "belongings", "card", "thumb", "signature", "questions", "lookup"]

## "lobby", "office", "report", "incident", "day16", "showdown", "ended"
var phase: String = "lobby"
var mode: String = "campaign"
var data: Dictionary = {}
var slot_path: String = ""
var day_def: DayDefinition
var database: Dictionary = {}
var corrupted: Array[String] = []
var desks: Dictionary = {}
var queues: Dictionary = {}
var tickets: Dictionary = {}
var states: Dictionary = {}
var board: Array = []
var incident_log: Array = []
var helping: Dictionary = {}
var purchases: Array = []
var incident: Dictionary = {}
var showdown: Dictionary = {}
var report_ready: Dictionary = {}
var last_report: Dictionary = {}
## Set by the 3D scene while it is the one simulating.
var boss_requests: Callable
var boss_poses: Callable
var boss_replay: bool = false
## Time and per-player numbers for one attempt at Riny; survives checkpoint reloads.
var boss_run: Dictionary = {}
var modifiers: Dictionary = {}
## Seconds multiplier for scripted pauses; tests shorten it.
var pace: float = 1.0

## peer -> {"sim": HuntSim, "ready": bool, "send": float, "at": int}: chases in progress.
var hunts: Dictionary = {}
var _used_events: Array = []
var _resolved: Array = []
var _roster: Array = []
var _spare: Array = []
var _departed: Dictionary = {}
var _pending_events: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _dirty: bool = false
var _save_timer: float = 0.0
var _clock: float = 0.0
var _notice_timer: float = 50.0
var _announce_cooldown: float = 0.0
var _wrong_streak: int = 0
var _right_streak: int = 0
var _extra_index: int = 1000
var _request_serial: int = 0
var _repairs: Dictionary = {}
## The shared building for players in Immersive mode: where each of them is,
## who has closed their booth, and the one elevator, which only the host moves.
var hq_poses: Dictionary = {}
var on_break: Dictionary = {}
var lift: Dictionary = {"floor": "G", "target": "", "state": "closed", "door": 0.0, "t": 0.0}
var _hq_timer: float = 0.0
var _booth_uids: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


# ---------------------------------------------------------------- starting

## Returns "" when the session started, otherwise why not.
func start() -> String:
	var lobby: Dictionary = Net.lobby
	mode = str(lobby["mode"])
	modifiers = (lobby["modifiers"] as Dictionary).duplicate()
	var difficulty: int = clampi(int(lobby["difficulty"]), 0, 2)
	for id: int in Net.players:
		if id != 1 and not bool(Net.players[id]["ready"]):
			return "%s is not ready." % Net.players[id]["name"]
	desks.clear()
	boss_replay = false
	match mode:
		"campaign":
			slot_path = CoopData.slot_path(Net.data_folder, int(lobby["slot"]))
			data = {} if bool(lobby["new_campaign"]) else CoopData.read(slot_path)
			if data.is_empty():
				if FileAccess.file_exists(slot_path):
					DirAccess.copy_absolute(slot_path, "%s.archive-%d" % [slot_path, int(Time.get_unix_time_from_system())])
				data = CoopData.new_save(difficulty)
			data["campaign"]["difficulty"] = difficulty
			data["config"]["difficulty"] = difficulty
			board = data.get("board", [])
			incident_log = data.get("log", [])
			_begin_campaign()
			for id: int in Net.players:
				_seat_record(id)
			Net.lobby["new_campaign"] = false
			_mark_dirty()
			if GameManager.day() >= GameManager.BOSS_DAY:
				start_boss(false)
			else:
				start_day()
		"boss":
			if not boss_unlocked(int(lobby["slot"])):
				return "Boss Replay opens once you have finished the last shift."
			slot_path = ""
			data = CoopData.new_save(difficulty)
			var source: Dictionary = CoopData.read(CoopData.slot_path(Net.data_folder, int(lobby["slot"])))
			if not source.is_empty():
				data["campaign"] = (source["campaign"] as Dictionary).duplicate(true)
			data["campaign"]["difficulty"] = difficulty
			data["campaign"]["day"] = GameManager.BOSS_DAY
			data["campaign"]["boss"] = {}
			data["campaign"]["day_state"] = {}
			GameManager.begin_coop(data["campaign"], data["profile"])
			for id: int in Net.players:
				_seat_record(id)
			start_boss(true)
		"showdown":
			slot_path = ""
			data = CoopData.new_save(difficulty)
			GameManager.begin_coop(data["campaign"], data["profile"])
			for id: int in Net.players:
				_seat_record(id)
			start_showdown(clampi(int(lobby["match_minutes"]), 1, 15))
		_:
			return "Unknown game mode."
	return ""


func _begin_campaign() -> void:
	GameManager.begin_coop(data["campaign"], data["profile"], _mark_dirty)


## The replay gate: beaten alone, or with colleagues in that slot.
func boss_unlocked(slot: int) -> bool:
	if bool(SaveManager.data["profile"].get("day16_complete", false)):
		return true
	var saved: Dictionary = CoopData.read(CoopData.slot_path(Net.data_folder, slot))
	return not saved.is_empty() and bool(saved["profile"].get("day16_complete", false))


func shutdown() -> void:
	save_now()
	phase = "lobby"


func _mark_dirty() -> void:
	_dirty = true


func save_now() -> void:
	if slot_path.is_empty() or data.is_empty():
		return
	_dirty = false
	_store_day_state()
	data["board"] = board
	data["log"] = incident_log
	CoopData.write(slot_path, data)


func return_to_lobby() -> void:
	save_now()
	phase = "lobby"
	desks.clear()
	for id: int in Net.players:
		Net.players[id]["ready"] = false
		Net.players[id]["status"] = ""
	Net.chat_muted = false
	GameManager.end_coop()
	Net.go("lobby")
	Net.refresh_roster()


# ---------------------------------------------------------------- seats

func _seat_record(id: int) -> Dictionary:
	var seat: String = Net.seat_of(id)
	var seats: Dictionary = data["seats"]
	if not seats.has(seat):
		seats[seat] = {"name": "", "choice": {}, "commission": 0, "owned": [],
			"stats": {"correct": 0, "wrong": 0, "assists": 0, "transfers": 0, "revives": 0}}
	if Net.players.has(id):
		seats[seat]["name"] = Net.players[id]["name"]
		seats[seat]["choice"] = Net.players[id]["choice"]
	return seats[seat]


func _saved_seat(id: int) -> Dictionary:
	if phase != "lobby":
		return data["seats"].get(Net.seat_of(id), {})
	var saved: Dictionary = CoopData.read(CoopData.slot_path(Net.data_folder, int(Net.lobby["slot"])))
	return (saved.get("seats", {}) as Dictionary).get(Net.seat_of(id), {})


func owned_cosmetics(id: int) -> Array:
	return _saved_seat(id).get("owned", [])


## The lobby shows what this employee already bought in the chosen slot.
func send_lobby_wallet(id: int) -> void:
	var record: Dictionary = _saved_seat(id)
	Net.to(id, "wallet", {"commission": record.get("commission", 0), "owned": record.get("owned", []), "stats": record.get("stats", {})})


func name_of(id: int) -> String:
	return str(Net.players[id]["name"]) if Net.players.has(id) else "A colleague"


## Everything a client may know about the shared campaign. The seed and the day's
## roster stay here: with them a client could work out every answer.
func shared() -> Dictionary:
	var campaign: Dictionary = (data["campaign"] as Dictionary).duplicate()
	campaign["seed"] = 0
	campaign["day_state"] = {}
	campaign["history"] = (campaign.get("history", []) as Array).slice(-40)
	if not Compat.has("quotas"):
		campaign["quota"] = {}
		campaign["interest"] = 0
	return {"campaign": campaign, "profile": data["profile"]}


func publish() -> void:
	if not data.is_empty():
		Net.broadcast("shared", shared())


func _send_wallet(id: int) -> void:
	var record: Dictionary = _seat_record(id)
	Net.to(id, "wallet", {"commission": record["commission"], "owned": record["owned"], "stats": record["stats"]})


func _extras(id: int) -> void:
	Net.to(id, "board", {"entries": board})
	Net.to(id, "log", {"entries": incident_log})
	_send_wallet(id)


func note(text: String) -> void:
	incident_log.append(text)
	while incident_log.size() > 80:
		incident_log.pop_front()
	Net.broadcast("log", {"entries": incident_log})


func announce(text: String, force: bool = false) -> void:
	if _announce_cooldown > 0.0 and not force:
		return
	_announce_cooldown = 8.0
	Net.broadcast("announce", {"text": text})
	note(text)


# ---------------------------------------------------------------- the office day

func start_day() -> void:
	on_break.clear()
	hq_poses.clear()
	_booth_uids.clear()
	lift = {"floor": "G", "target": "", "state": "closed", "door": 0.0, "t": 0.0}
	var campaign: Dictionary = data["campaign"]
	var number: int = clampi(GameManager.day(), 1, GameManager.LAST_DAY)
	day_def = Catalog.day(number).duplicate()
	# One booth each; the queue behind it is what scales.
	day_def.two_booths = false
	database = Catalog.database()
	corrupted.clear()
	desks.clear()
	queues.clear()
	tickets.clear()
	states.clear()
	helping.clear()
	purchases.clear()
	hunts.clear()
	report_ready.clear()
	_pending_events.clear()
	_repairs.clear()
	_spare.clear()
	_departed.clear()
	incident = {}
	_rng.seed = hash("coop/%d/%d" % [int(campaign["seed"]), number])
	var state: Dictionary = campaign.get("day_state", {})
	var resumed: bool = int(state.get("day", 0)) == number and state.has("roster")
	if resumed:
		_roster = (state["roster"] as Array).duplicate()
		_resolved = (state.get("resolved", []) as Array).duplicate()
		_departed = (state.get("reports", {}) as Dictionary).duplicate(true)
		_used_events = (state.get("events", []) as Array).duplicate()
	else:
		_roster = _build_roster(number)
		_resolved = []
		_used_events = []
	Quota.open(number, _roster.size())
	_extra_index = 1000 + _resolved.size()
	for id: int in Net.players:
		_make_desk(id)
		queues[id] = []
	var order: Array = Net.players.keys()
	order.sort()
	var turn: int = 0
	for i: int in _roster.size():
		if not _resolved.has(i):
			queues[order[turn % order.size()]].append(_ticket(i, str(_roster[i])))
			turn += 1
	if not resumed:
		_morning()
	phase = "office"
	_store_day_state()
	_mark_dirty()
	publish()
	for id: int in desks:
		_extras(id)
	Net.go("office")


## More colleagues, more visitors; guests still turn up only once.
func _build_roster(number: int) -> Array:
	var sized: DayDefinition = Catalog.day(number).duplicate()
	var count: int = maxi(1, Net.players.size())
	sized.visitors = sized.visitors if count == 1 else count * clampi(sized.visitors - 1, 4, 7)
	var list: Array = Array(EncounterGenerator.roster(sized, _rng))
	var met: int = int(GameManager.story_flag("hollow_day"))
	if EncounterGenerator.add_hollow(list, sized, int(data["campaign"]["seed"]), met) and met == 0:
		GameManager.set_story_flag("hollow_day", number)
	return list


func _morning() -> void:
	var first: OfficeSession = desks[desks.keys()[0]]
	first._morning()
	var bonus: int = (3 if GameManager.has_upgrade("premium_plants") else 0) + (2 if GameManager.has_upgrade("backup_terminals") else 0)
	if bonus > 0:
		GameManager.add_reputation(bonus)


func _make_desk(id: int) -> OfficeSession:
	var desk: OfficeSession = OfficeSession.new()
	desk.day_def = day_def
	desk.difficulty = GameManager.difficulty()
	desk.rng.seed = hash("desk/%d/%d/%s" % [int(data["campaign"]["seed"]), day_def.day, Net.seat_of(id)])
	# Every desk reads and repairs the same records.
	desk.database = database
	desk.corrupted = corrupted
	desk.used_events = _used_events
	var seat: String = Net.seat_of(id)
	if _departed.has(seat):
		desk.report = _departed[seat]
		_departed.erase(seat)
	else:
		desk.report = {"correct": 0, "wrong": 0, "unprocessed": 0, "earnings": 0, "mistakes": [], "incidents": []}
	desks[id] = desk
	states[id] = "idle"
	return desk


func _ticket(index: int, character: String, options: Dictionary = {}) -> Dictionary:
	return {"index": index, "character": character, "visitor": null, "held_by": 0, "file_sent": false,
		"transfers": 0, "suggestions": {}, "options": options, "seated_at": 0}


func _store_day_state() -> void:
	if data.is_empty() or day_def == null or not (phase == "office" or phase == "report"):
		return
	var reports: Dictionary = _departed.duplicate(true)
	for id: int in desks:
		reports[Net.seat_of(id)] = (desks[id] as OfficeSession).report.duplicate(true)
	data["campaign"]["day_state"] = {"day": day_def.day, "roster": _roster.duplicate(),
		"resolved": _resolved.duplicate(), "reports": reports, "events": _used_events.duplicate()}


func waiting(id: int) -> int:
	return (queues.get(id, []) as Array).size()


func _seat_next(id: int) -> bool:
	if tickets.has(id):
		return true
	if (queues.get(id, []) as Array).is_empty():
		if _spare.is_empty():
			return false
		queues[id].append(_spare.pop_front())
	var ticket: Dictionary = queues[id].pop_front()
	var desk: OfficeSession = desks[id]
	if ticket["visitor"] == null:
		ticket["visitor"] = _generate(desk, ticket)
		_maybe_split_evidence(id, ticket)
	tickets[id] = ticket
	ticket["seated_at"] = Time.get_ticks_msec()
	desk.booths[0] = ticket["visitor"]
	states[id] = "working"
	return true


func _generate(desk: OfficeSession, ticket: Dictionary) -> Encounter:
	var local: RandomNumberGenerator = RandomNumberGenerator.new()
	var context: Dictionary = desk.context()
	if mode == "showdown":
		# Identical visitors for every contestant, whatever anyone has done before.
		local.seed = hash("show/%d/%d" % [int(showdown["seed"]), int(ticket["index"])])
		context = {"difficulty": desk.difficulty, "upgrades": [], "learning": {}, "history": []}
	else:
		local.seed = hash("%d/%d/%d" % [int(data["campaign"]["seed"]), day_def.day, int(ticket["index"])])
	var visitor: Encounter = EncounterGenerator.generate(day_def, str(ticket["character"]), local, context, ticket["options"])
	if GameManager.has_upgrade("extra_equipment"):
		visitor.patience *= 1.2
		visitor.time_left = visitor.patience
	return visitor


## Cross-department verification: sometimes a colleague holds this person's file.
func _maybe_split_evidence(owner: int, ticket: Dictionary) -> void:
	if mode != "campaign" or desks.size() < 2 or day_def.day < 2:
		return
	var visitor: Encounter = ticket["visitor"]
	if not database.has(visitor.claim_id) or _rng.randf() > 0.22:
		return
	var others: Array = desks.keys().filter(func(id: int) -> bool: return id != owner)
	ticket["held_by"] = others[_rng.randi_range(0, others.size() - 1)]


## The records as this desk sees them.
func database_for(id: int) -> Dictionary:
	var view: Dictionary = database.duplicate(true)
	var ticket: Dictionary = tickets.get(id, {})
	if not ticket.is_empty() and int(ticket["held_by"]) > 0 and not bool(ticket["file_sent"]):
		var claim: String = (ticket["visitor"] as Encounter).claim_id
		if view.has(claim):
			for field: String in ["thumb", "signature", "desk", "lunch", "manager"]:
				view[claim][field] = "(held elsewhere)"
			view[claim]["held_by"] = name_of(int(ticket["held_by"]))
	return view


func send_database(id: int) -> void:
	if desks.has(id):
		Net.to(id, "desk.database", {"database": database_for(id), "corrupted": Array(corrupted)})


func _broadcast_database() -> void:
	for id: int in desks:
		send_database(id)


## The whole desk, sent when a player (re)arrives or the visitor changes.
func send_desk(id: int) -> void:
	if not desks.has(id):
		return
	var desk: OfficeSession = desks[id]
	var ticket: Dictionary = tickets.get(id, {})
	var visitor: Variant = null
	var from_name: String = ""
	if not ticket.is_empty():
		visitor = NetProtocol.pack_visitor(ticket["visitor"])
		from_name = str(ticket.get("from", ""))
	Net.to(id, "desk.state", {"day": day_def.day, "mode": mode, "visitor": visitor, "waiting": waiting(id),
		"state": states.get(id, "idle"), "report": desk.report, "database": database_for(id),
		"corrupted": Array(corrupted), "from": from_name, "walk_in": not ticket.is_empty() and int(ticket["transfers"]) == 0,
		"company_total": _company_waiting(), "ui_broken": desk.ui_broken})
	_update_status(id)


func _company_waiting() -> int:
	var total: int = _spare.size() + tickets.size()
	for id: int in queues:
		total += (queues[id] as Array).size()
	return total


func _update_status(id: int) -> void:
	if not Net.players.has(id) or not desks.has(id):
		return
	var report: Dictionary = (desks[id] as OfficeSession).report
	var doing: String = "at desk" if tickets.has(id) else ("finished" if states.get(id, "") == "done" else "between visitors")
	Net.players[id]["status"] = "%s, %d waiting, %d right / %d wrong" % [doing, waiting(id), int(report.get("correct", 0)), int(report.get("wrong", 0))]
	Net.refresh_roster()


# ---------------------------------------------------------------- requests

func handle(id: int, kind: String, body: Dictionary) -> void:
	if kind.begins_with("boss."):
		if phase == "day16" and boss_requests.is_valid():
			boss_requests.call(id, kind, body)
		return
	if kind == "lift.go":
		_lift_go(str(body["floor"]))
		return
	if kind == "hq.buy":
		_hq_buy(id, str(body["id"]))
		return
	if kind == "desk.break":
		if phase == "office" and bool(body["on"]):
			on_break[id] = true
		else:
			on_break.erase(id)
		return
	if kind == "scene.ready":
		_on_scene_ready(id, str(body["screen"]))
		return
	if data.is_empty():
		return
	match kind:
		"msg.send":
			_message(id, int(body["to"]), str(body["text"]))
		"board.add":
			_board_add(id, str(body["kind"]), str(body["text"]))
		"board.remove":
			_board_remove(id, int(body["id"]))
		"store.buy":
			_store_buy(id, str(body["id"]))
		"store.approve":
			_store_approve(id, int(body["request"]), bool(body["allow"]))
		"cosmetic.buy":
			_cosmetic_buy(id, str(body["id"]))
		"discovery":
			_discovery(str(body["id"]))
		"flag":
			_flag(str(body["name"]))
		"report.ready":
			_report_ready(id)
		"incident.ready":
			_incident_ready(id)
		"incident.deny":
			_incident_deny()
		"incident.record":
			_incident_record(id, int(body["index"]), str(body["name"]))
		"incident.vote":
			_incident_vote(id, int(body["index"]))
		_:
			if (phase == "office" or phase == "showdown") and desks.has(id):
				_desk_request(id, kind, body)


func handle_pose(id: int, pose: PackedFloat32Array) -> void:
	if phase == "day16":
		if boss_poses.is_valid():
			boss_poses.call(id, pose)
	elif phase != "lobby" and phase != "ended":
		hq_poses[id] = pose


func hq_state() -> Dictionary:
	return {"hq": hq_poses, "lift": lift}


func _lift_go(floor_id: String) -> void:
	if not FloorData.ORDER.has(floor_id) or lift["state"] == "moving":
		return
	if floor_id == lift["floor"]:
		if lift["state"] != "open":
			lift["state"] = "opening"
		lift["t"] = 0.0
		return
	lift["target"] = floor_id
	lift["t"] = 0.0
	lift["state"] = "moving" if lift["state"] == "closed" and float(lift["door"]) <= 0.0 else "closing"


## Is anybody standing between these two distances from the elevator doors?
func _somebody_at(near: float, far: float) -> bool:
	var floor_index: int = FloorData.ORDER.find(str(lift["floor"]))
	for id: int in hq_poses:
		var pose: PackedFloat32Array = hq_poses[id]
		var depth: float = pose[0] - Elevator.DOOR_X
		if int(pose[3]) == floor_index and depth > near and depth <= far and pose[1] > Elevator.Z0 - 0.2 and pose[1] < Elevator.Z0 + 3.2:
			return true
	return false


## Every step runs on the host's clock, so a player who drops can never hold the car.
func _tick_building(delta: float) -> void:
	if phase == "lobby" or phase == "day16" or phase == "ended":
		return
	var step: float = delta / maxf(0.001, pace)
	lift["t"] = float(lift["t"]) + step
	match str(lift["state"]):
		"opening":
			lift["door"] = minf(1.0, float(lift["door"]) + step / Elevator.DOOR_TIME)
			if float(lift["door"]) >= 1.0:
				lift["state"] = "open"
				lift["t"] = 0.0
		"open":
			if (lift["target"] != "" or float(lift["t"]) > 7.0) and not _somebody_at(-0.55, 0.55):
				lift["state"] = "closing"
		"closing":
			if _somebody_at(-0.55, 0.55):
				lift["state"] = "opening"
			else:
				lift["door"] = maxf(0.0, float(lift["door"]) - step / Elevator.DOOR_TIME)
				if float(lift["door"]) <= 0.0:
					lift["state"] = "closed" if lift["target"] == "" else "moving"
					lift["t"] = 0.0
		"moving":
			var distance: int = absi(FloorData.ORDER.find(str(lift["target"])) - FloorData.ORDER.find(str(lift["floor"])))
			if float(lift["t"]) >= 1.0 + 0.55 * distance:
				lift["floor"] = lift["target"]
				lift["target"] = ""
				lift["state"] = "opening"
		"closed":
			if float(lift["t"]) > 1.5 and _somebody_at(0.35, 3.0):
				lift["state"] = "opening"
	_hq_timer -= delta
	if _hq_timer > 0.0 or hq_poses.is_empty():
		return
	_hq_timer = 0.1
	Net.send_snapshot(hq_state())
	for id: int in Net.players:
		var visitor: Encounter = (desks[id] as OfficeSession).current() if desks.has(id) and tickets.has(id) else null
		var uid: String = visitor.uid if visitor != null else ""
		if _booth_uids.get(id, "") != uid:
			_booth_uids[id] = uid
			Net.broadcast("hq.booth", {"peer": id, "look": visitor.look if visitor != null else {}})


func _hq_buy(id: int, item: String) -> void:
	if item != "sandwich" or phase == "lobby" or data.is_empty():
		return
	if GameManager.money() < 3:
		Net.to(id, "hq.toast", {"text": "The shared account cannot afford the cheese."})
		return
	GameManager.add_money(-3)
	_dirty = true
	publish()
	Net.broadcast("hq.toast", {"text": "%s bought a cheese sandwich from the shared account." % name_of(id)})


func _on_scene_ready(id: int, screen: String) -> void:
	if data.is_empty():
		return
	Net.to(id, "shared", shared())
	_extras(id)
	match screen:
		"office":
			if phase == "showdown":
				_seat_next(id)
				send_desk(id)
				_send_scores()
			elif phase == "office":
				if states.get(id, "") == "idle":
					_seat_next(id)
					if not tickets.has(id):
						states[id] = "done"
				send_desk(id)
				if hunts.has(id):
					Net.to(id, "hunt.start", {})
				if _pending_events.has(id):
					Net.to(id, "desk.event", {"id": (_pending_events[id] as EventDefinition).id})
				_check_day_over()
			elif phase == "report":
				send_desk(id)
				Net.to(id, "day.report", last_report)
			elif phase == "incident":
				send_desk(id)
				_send_incident(id)
			elif phase == "ended":
				Net.to(id, "showdown.end", last_report)
		"day16":
			if boss_requests.is_valid():
				boss_requests.call(id, "boss.ready", {})


func _desk_request(id: int, kind: String, body: Dictionary) -> void:
	var desk: OfficeSession = desks[id]
	var ticket: Dictionary = tickets.get(id, {})
	var matches: bool = not ticket.is_empty() and str(body.get("uid", "")) == (ticket["visitor"] as Encounter).uid
	match kind:
		"desk.check":
			if matches and CHECKS.has(str(body["method"])):
				desk.note_check(str(body["method"]))
		"desk.asked":
			var question: String = str(body["question"])
			if matches and QUESTION_KEYS.has(question):
				if question == "trick":
					desk.ask_trick()
				elif question == "accuse":
					desk.accuse()
				elif desk.current().answers.has(question):
					desk.ask(question)
		"desk.stamp":
			if matches:
				_stamp(id, str(body["stamp"]))
		"desk.next":
			_next(id)
		"hunt.ready":
			_hunt_ready(id)
		"hunt.input":
			_hunt_input(id, body)
		"desk.choice":
			_choose(id, int(body["index"]))
		"desk.restore":
			var record: String = str(body["id"])
			if corrupted.has(record):
				desk.restore_record(record)
				_broadcast_database()
				note("%s restored a record." % name_of(id))
		"desk.transfer":
			if matches:
				_transfer(id, int(body["to"]))
		"help.request":
			if matches and mode == "campaign":
				_help_request(id)
		"help.suggest":
			_help_suggest(id, int(body["owner"]), str(body["stamp"]))
		"help.close":
			_help_close(id)
		"file.request":
			if matches:
				_file_request(id)
		"file.send":
			_file_send(id, int(body["owner"]))


# ---------------------------------------------------------------- the host's MENU
# Called by the MENU on the host's own machine. There is deliberately no request
# type for any of these, so nothing that arrives over the network can reach them.

func admin_company(money: int, reputation: int) -> String:
	if data.is_empty() or phase == "lobby":
		return "Start a session first."
	GameManager.add_money(money)
	GameManager.add_reputation(reputation)
	publish()
	_mark_dirty()
	return "Money $%d, reputation %d." % [GameManager.money(), int(data["campaign"]["reputation"])]


func _on_shift(id: int) -> bool:
	return phase == "office" and mode != "showdown" and desks.has(id)


## Puts the Hollow One in front of a player. Whoever was at the window waits.
func admin_hollow(id: int) -> String:
	if not _on_shift(id):
		return "Only during an office shift."
	if hunts.has(id):
		return "%s is busy being chased." % name_of(id)
	_extra_index += 1
	var ticket: Dictionary = _ticket(_extra_index, "hollow")
	var state: String = str(states.get(id, ""))
	if state == "working" and tickets.has(id):
		_help_close(id)
		queues[id].push_front(tickets[id])
		tickets.erase(id)
	queues[id].push_front(ticket)
	if state == "working" or state == "done":
		_seat_next(id)
		send_desk(id)
		return "It is at %s's window." % name_of(id)
	_update_status(id)
	return "It is next in %s's queue." % name_of(id)


## Skips the desk: the chase starts where they stand.
func admin_chase(id: int) -> String:
	if not _on_shift(id):
		return "Only during an office shift."
	if hunts.has(id) or not str(states.get(id, "")) in ["working", "idle", "done"]:
		return "%s cannot be chased right this second." % name_of(id)
	start_hunt(id)
	Net.to(id, "hunt.start", {})
	return "It is coming for %s." % name_of(id)


func admin_stop_chase(id: int) -> String:
	if not hunts.has(id):
		return "Nothing is chasing %s." % name_of(id)
	end_hunt(id, false)
	return "Called off."


func admin_finish_day() -> String:
	if phase != "office" or mode == "showdown":
		return "Only during an office shift."
	for id: int in hunts.keys():
		end_hunt(id, false)
	_spare.clear()
	_pending_events.clear()
	for id: int in desks:
		_help_close(id)
		queues[id] = []
		tickets.erase(id)
		(desks[id] as OfficeSession).booths[0] = null
		states[id] = "done"
		send_desk(id)
	_check_day_over()
	return "Shift over."


func admin_set_day(number: int) -> String:
	if mode != "campaign" or not (phase == "office" or phase == "report"):
		return "Only during a campaign shift."
	var day: int = clampi(number, 1, GameManager.BOSS_DAY)
	for id: int in hunts.keys():
		end_hunt(id, false)
	data["campaign"]["day"] = day
	data["campaign"]["day_state"] = {}
	_mark_dirty()
	if day >= GameManager.BOSS_DAY:
		start_boss(false)
	else:
		start_day()
	publish()
	return "It is now day %d." % day


func admin_announce(text: String) -> String:
	var line: String = text.strip_edges().left(120)
	if line.is_empty() or phase == "lobby":
		return "Nothing to announce yet."
	announce(line, true)
	return "Announced."


# ---------------------------------------------------------------- the chase

func start_hunt(id: int) -> void:
	hunts[id] = {"sim": HuntSim.new(), "ready": false, "send": 0.0, "at": Time.get_ticks_msec()}
	states[id] = "hunted"
	note("Something got out of %s's booth." % name_of(id))
	announce("Please remain at your desks. Do not look at the hallway.", true)


func _hunt_ready(id: int) -> void:
	if not hunts.has(id):
		return
	var hunt: Dictionary = hunts[id]
	var sim: HuntSim = hunt["sim"]
	# A fresh start only for the first attempt or after being caught.
	if sim.over == "caught" or not hunt["ready"]:
		sim.reset()
		hunt["ready"] = true
		hunt["at"] = Time.get_ticks_msec()


## The player says where they walked; they cannot walk faster than a sprint.
func _hunt_input(id: int, body: Dictionary) -> void:
	if not hunts.has(id):
		return
	var hunt: Dictionary = hunts[id]
	var sim: HuntSim = hunt["sim"]
	var now: int = Time.get_ticks_msec()
	var allowed: float = HuntSim.RUN * clampf((now - int(hunt["at"])) / 1000.0, 0.0, 1.0) * 1.3 + 0.25
	hunt["at"] = now
	var wanted: Vector2 = Vector2(int(body["x"]), int(body["z"])) / 1000.0
	sim.player = HuntSim.walkable(sim.player + (wanted - sim.player).limit_length(allowed))
	sim.yaw = wrapf(int(body["yaw"]) / 1000.0, -PI, PI)
	sim.wants_torch = bool(body["torch"])


func _tick_hunts(delta: float) -> void:
	for id: int in hunts.keys():
		var hunt: Dictionary = hunts[id]
		if not hunt["ready"] or not desks.has(id):
			continue
		var sim: HuntSim = hunt["sim"]
		var events: PackedStringArray = sim.step(delta)
		hunt["send"] = float(hunt["send"]) - delta
		if hunt["send"] <= 0.0 or not events.is_empty():
			hunt["send"] = 0.08
			Net.to(id, "hunt.state", sim.snapshot())
		if "caught" in events:
			hunt["ready"] = false
			GameManager.add_money(-25)
			var report: Dictionary = (desks[id] as OfficeSession).report
			report["earnings"] = int(report["earnings"]) - 25
			note("It caught %s. Cleaning: $25." % name_of(id))
			publish()
			_mark_dirty()
		elif "survived" in events:
			end_hunt(id, true)


func end_hunt(id: int, survived: bool) -> void:
	if not hunts.has(id):
		return
	hunts.erase(id)
	states[id] = "leaving"
	if survived:
		var report: Dictionary = (desks[id] as OfficeSession).report
		report["earnings"] = int(report["earnings"]) + 75
		GameManager.add_money(75)
		note("%s survived it. Hazard pay: $75." % name_of(id))
	publish()
	_mark_dirty()
	Net.to(id, "hunt.over", {})


# ---------------------------------------------------------------- verdicts

func _stamp(id: int, stamp: String) -> void:
	# The ticket is removed before anything is paid, so a repeat finds nothing.
	if states.get(id, "") != "working" or not (STAMPS.has(stamp) or stamp == "shoot") or (stamp == "staff" and day_def.day < 3):
		return
	# The gun is out from the Hollow One's first day, and a held visitor needs their checks first.
	var at_window: Encounter = tickets[id]["visitor"]
	if stamp == "shoot" and day_def.day < 4 and not bool(at_window.look.get("hollow", false)):
		return
	if stamp != "shoot" and not at_window.missing_checks().is_empty():
		return
	var desk: OfficeSession = desks[id]
	var ticket: Dictionary = tickets[id]
	var visitor: Encounter = ticket["visitor"]
	var truth: String = visitor.truth
	var result: Dictionary = desk.decide(stamp)
	var correct: bool = result["correct"]
	_close_case(id)
	var record: Dictionary = _seat_record(id)
	record["stats"]["correct" if correct else "wrong"] += 1
	var bonus_text: String = ""
	if mode == "showdown":
		_score(id, correct, ticket)
	else:
		if correct:
			record["commission"] += 5
			if int(ticket["held_by"]) > 0 and bool(ticket["file_sent"]):
				_bonus(desk, result, 25)
				bonus_text = "Cross-department bonus +$25"
				announce("The department has achieved teamwork. An investigation is underway.")
			var helpers: Array = (ticket["suggestions"] as Dictionary).keys().filter(
				func(helper: int) -> bool: return str(ticket["suggestions"][helper]) == truth and desks.has(helper))
			if not helpers.is_empty():
				_bonus(desk, result, 15)
				bonus_text += ("  " if bonus_text != "" else "") + "Assist bonus +$15"
				for helper: int in helpers:
					var other: Dictionary = _seat_record(helper)
					other["stats"]["assists"] += 1
					other["commission"] += 3
					_send_wallet(helper)
		_react_to_performance(id, correct, truth, stamp)
	_send_wallet(id)
	if mode != "showdown":
		Quota.count(_team_correct())
	_mark_dirty()
	publish()
	result["stamp"] = stamp
	result["report"] = desk.report
	result["bonus"] = bonus_text
	result["uid"] = visitor.uid
	if mode != "showdown" and visitor.character_id == "hollow" and stamp != "shoot":
		start_hunt(id)
		result["hunt"] = true
	Net.to(id, "desk.result", result)
	_update_status(id)


## Everyone's right answers today, including people who have since left.
func _team_correct() -> int:
	var total: int = 0
	for report: Dictionary in _departed.values():
		total += int(report["correct"])
	for desk: OfficeSession in desks.values():
		total += int(desk.report["correct"])
	return total


func _bonus(desk: OfficeSession, result: Dictionary, amount: int) -> void:
	GameManager.add_money(amount)
	desk.report["earnings"] = int(desk.report["earnings"]) + amount
	result["reward"] = int(result["reward"]) + amount


## Takes the current visitor off a desk for good.
func _close_case(id: int) -> void:
	var ticket: Dictionary = tickets[id]
	if mode != "showdown":
		_resolved.append(int(ticket["index"]))
	tickets.erase(id)
	(desks[id] as OfficeSession).booths[0] = null
	states[id] = "leaving"
	_help_close(id)


func _react_to_performance(id: int, correct: bool, truth: String, stamp: String) -> void:
	if correct:
		_right_streak += 1
		_wrong_streak = 0
		if _right_streak == 6 and desks.size() > 1:
			announce("Productivity detected. Please stop, it raises expectations.")
		return
	_right_streak = 0
	_wrong_streak += 1
	if truth == "riny" and stamp != "reject" and desks.size() > 1:
		announce("Your colleague has approved Riny. Please remain professional.", true)
		note("%s let Riny in." % name_of(id))
	elif _wrong_streak >= 2 and desks.size() > 1:
		announce("Two employees. One functional brain cell.")


func _next(id: int) -> void:
	var state: String = str(states.get(id, ""))
	if state != "leaving" and state != "chosen":
		return
	if state == "leaving" and mode != "showdown" and waiting(id) > 0 and _pending_events.is_empty():
		var desk: OfficeSession = desks[id]
		var event: EventDefinition = desk.roll_event()
		if event != null:
			_pending_events[id] = event
			states[id] = "event"
			Net.to(id, "desk.event", {"id": event.id})
			return
	states[id] = "idle"
	if not _seat_next(id):
		states[id] = "done"
	send_desk(id)
	_check_day_over()


## Company-wide consequences of a choice one employee makes.
func _choose(id: int, index: int) -> void:
	if states.get(id, "") != "event" or not _pending_events.has(id):
		return
	var event: EventDefinition = _pending_events[id]
	if index < 0 or index >= event.choices.size():
		return
	_pending_events.erase(id)
	var desk: OfficeSession = desks[id]
	var choice: Dictionary = event.choices[index]
	var effects: PackedStringArray = choice["effects"]
	desk.apply_effects(effects)
	if effects.has("ui_break"):
		desk.ui_broken = true
	desk.log_incident("%s: %s" % [event.title, choice["result"]])
	note("%s - %s: %s" % [name_of(id), event.title, choice["result"]])
	for entry: Dictionary in desk.queued:
		_extra_index += 1
		queues[id].push_front(_ticket(_extra_index, str(entry["id"])))
	desk.queued.clear()
	if desk.next_screenshot and not (queues[id] as Array).is_empty():
		desk.next_screenshot = false
		queues[id][0]["options"] = {"screenshot": true}
	if effects.has("db_swap") and GameManager.has_upgrade("shared_recovery"):
		_repairs["db"] = 20.0
	# "chosen" skips a second event roll when this desk asks for its next visitor.
	states[id] = "chosen"
	publish()
	_broadcast_database()
	_mark_dirty()
	Net.to(id, "desk.event_result", {"id": event.id, "index": index})


func _check_day_over() -> void:
	if phase != "office" or desks.is_empty() or not _spare.is_empty():
		return
	for id: int in desks:
		if states.get(id, "") != "done" or waiting(id) > 0 or tickets.has(id):
			return
	if day_def.day == GameManager.LAST_DAY:
		start_incident()
	else:
		_make_report()


func _make_report() -> void:
	phase = "report"
	report_ready.clear()
	var total: Dictionary = {"correct": 0, "wrong": 0, "unprocessed": 0, "earnings": 0, "mistakes": [], "incidents": []}
	var rows: Array = []
	var reports: Dictionary = {}
	for seat: String in _departed:
		reports[seat] = _departed[seat]
	for id: int in desks:
		reports[Net.seat_of(id)] = (desks[id] as OfficeSession).report
	for seat: String in reports:
		var report: Dictionary = reports[seat]
		for key: String in ["correct", "wrong", "unprocessed", "earnings"]:
			total[key] += int(report[key])
		total["mistakes"].append_array(report["mistakes"])
		total["incidents"].append_array(report["incidents"])
		var seen: int = int(report["correct"]) + int(report["wrong"]) + int(report["unprocessed"])
		rows.append({"name": data["seats"].get(seat, {}).get("name", "?"), "correct": report["correct"],
			"wrong": report["wrong"], "unprocessed": report["unprocessed"], "earnings": report["earnings"],
			"accuracy": 100 if seen == 0 else roundi(100.0 * int(report["correct"]) / seen)})
	var quota: String = Quota.verdict(Quota.settle(int(total["correct"])))
	publish()
	last_report = {"day": day_def.day, "total": total, "rows": rows, "money": GameManager.money(), "quota": quota,
		"reputation": data["campaign"]["reputation"], "bankrupt": Quota.bankrupt()}
	_store_day_state()
	save_now()
	Net.broadcast("day.report", last_report)


## Only the host's button moves the calendar on.
func _report_ready(id: int) -> void:
	if phase != "report":
		return
	report_ready[id] = true
	if id != 1:
		Net.broadcast("day.ready", {"names": report_ready.keys().map(name_of)})
		return
	var campaign: Dictionary = data["campaign"]
	if Quota.bankrupt():
		campaign["money"] = 50
		campaign["day_state"] = {}
		campaign["quota"] = {}
		show_ending("bankruptcy")
		return
	var limit: int = [8, 6, 5][GameManager.difficulty()] + 2 * (desks.size() - 1)
	phase = "lobby"
	Quota.charge_interest()
	GameManager.advance_day()
	if int(campaign["riny_admitted"]) >= limit:
		campaign["riny_admitted"] = 2
		show_ending("riny_takeover")
		return
	start_day()


func show_ending(ending: String) -> void:
	phase = "ended"
	GameManager.unlock_ending(ending)
	_mark_dirty()
	save_now()
	publish()
	Net.go("ending", {"ending": ending, "then": "coop"})


## The host's button on an ending screen.
func after_ending() -> void:
	if mode == "campaign" and GameManager.day() <= GameManager.LAST_DAY:
		start_day()
	else:
		return_to_lobby()


# ---------------------------------------------------------------- transfer, help, files

func _transfer(id: int, to_id: int) -> void:
	if mode != "campaign" or states.get(id, "") != "working" or to_id == id or not desks.has(to_id):
		return
	var ticket: Dictionary = tickets[id]
	if int(ticket["transfers"]) >= 2:
		Net.to(id, "notice", {"title": "Visitor Transfer", "text": "This visitor refuses to be transferred again."})
		return
	ticket["transfers"] = int(ticket["transfers"]) + 1
	ticket["from"] = name_of(id)
	if int(ticket["held_by"]) == to_id:
		ticket["held_by"] = 0
	ticket["suggestions"] = {}
	tickets.erase(id)
	(desks[id] as OfficeSession).booths[0] = null
	states[id] = "leaving"
	_help_close(id)
	queues[to_id].push_front(ticket)
	_seat_record(id)["stats"]["transfers"] += 1
	note("%s transferred a visitor to %s." % [name_of(id), name_of(to_id)])
	Net.to(id, "desk.transferred", {"to": name_of(to_id)})
	Net.to(to_id, "notice", {"title": "Visitor Transfer", "text": "%s is sending you a visitor." % name_of(id)})
	if states.get(to_id, "") == "done":
		states[to_id] = "idle"
		_seat_next(to_id)
		send_desk(to_id)
	else:
		_update_status(to_id)


func _help_request(id: int) -> void:
	var ticket: Dictionary = tickets[id]
	helping[id] = (ticket["visitor"] as Encounter).uid
	note("%s asked for help with a case." % name_of(id))
	for other: int in desks:
		if other != id:
			Net.to(other, "help.open", {"owner": id, "name": name_of(id), "visitor": NetProtocol.pack_visitor(ticket["visitor"])})


func _help_suggest(helper: int, owner: int, stamp: String) -> void:
	if helper == owner or not helping.has(owner) or not tickets.has(owner) or not STAMPS.has(stamp):
		return
	var first: bool = (tickets[owner]["suggestions"] as Dictionary).is_empty()
	tickets[owner]["suggestions"][helper] = stamp
	Net.to(owner, "help.suggestion", {"name": name_of(helper), "stamp": stamp})
	if first:
		announce("Management has detected cooperation. This is suspicious.")


func _help_close(owner: int) -> void:
	if helping.erase(owner):
		Net.broadcast("help.closed", {"owner": owner})


func _file_request(id: int) -> void:
	var ticket: Dictionary = tickets[id]
	var holder: int = int(ticket["held_by"])
	if holder > 0 and desks.has(holder) and not bool(ticket["file_sent"]):
		Net.to(holder, "file.requested", {"owner": id, "name": name_of(id), "record": (ticket["visitor"] as Encounter).claim_name})


func _file_send(holder: int, owner: int) -> void:
	if not tickets.has(owner) or int(tickets[owner]["held_by"]) != holder or bool(tickets[owner]["file_sent"]):
		return
	var ticket: Dictionary = tickets[owner]
	if GameManager.has_upgrade("evidence_relay"):
		_deliver_file(owner, ticket)
		return
	Net.to(owner, "notice", {"title": "Internal Post", "text": "%s's file is in the post." % name_of(holder)})
	get_tree().create_timer(6.0 * pace).timeout.connect(func() -> void:
		if tickets.get(owner) == ticket:
			_deliver_file(owner, ticket))


func _deliver_file(owner: int, ticket: Dictionary) -> void:
	ticket["file_sent"] = true
	send_database(owner)
	Net.to(owner, "file.received", {})


# ---------------------------------------------------------------- shared apps

func _message(from: int, to_id: int, raw: String) -> void:
	var text: String = NetProtocol.clean_text(raw)
	if text.is_empty() or Net.chat_muted:
		return
	var entry: Dictionary = {"from": from, "name": name_of(from), "text": text, "private": to_id != 0}
	if to_id == 0:
		Net.broadcast("msg", entry)
	elif Net.players.has(to_id) and to_id != from:
		entry["to_name"] = name_of(to_id)
		Net.to(to_id, "msg", entry)
		Net.to(from, "msg", entry)


func _board_add(id: int, kind: String, raw: String) -> void:
	var text: String = NetProtocol.clean_text(raw)
	if text.is_empty() or not BOARD_KINDS.has(kind):
		return
	for entry: Dictionary in board:
		if entry["text"] == text:
			return
	_request_serial += 1
	var serial: int = 1
	for entry: Dictionary in board:
		serial = maxi(serial, int(entry["id"]) + 1)
	board.append({"id": serial, "kind": kind, "text": text, "by": name_of(id), "seat": Net.seat_of(id),
		"day": GameManager.day()})
	while board.size() > 40:
		board.pop_front()
	Net.broadcast("board", {"entries": board})
	_mark_dirty()


func _board_remove(id: int, serial: int) -> void:
	for entry: Dictionary in board:
		if int(entry["id"]) == serial and (id == 1 or str(entry.get("seat", "")) == Net.seat_of(id)):
			board.erase(entry)
			Net.broadcast("board", {"entries": board})
			_mark_dirty()
			return


func _store_buy(id: int, item: String) -> void:
	var refusal: String = _why_not(item)
	if not refusal.is_empty():
		Net.to(id, "notice", {"title": "Corporate Store", "text": refusal})
		return
	for request: Dictionary in purchases:
		if request["item"] == item:
			Net.to(id, "notice", {"title": "Corporate Store", "text": "That is already awaiting approval."})
			return
	if id != 1 and CoopData.price(item) >= CoopData.APPROVAL_PRICE:
		_request_serial += 1
		purchases.append({"request": _request_serial, "item": item, "buyer": id})
		Net.to(1, "store.request", {"request": _request_serial, "item": item, "name": name_of(id)})
		Net.to(id, "notice", {"title": "Corporate Store", "text": "Expensive. Waiting for the host to approve."})
		return
	_purchase(id, item)


func _why_not(item: String) -> String:
	if not CoopData.is_upgrade(item):
		return "No such item."
	if GameManager.has_upgrade(item):
		return "The company already owns that."
	if GameManager.day() < CoopData.earliest_day(item):
		return "Not in the catalogue until day %d." % CoopData.earliest_day(item)
	if GameManager.money() < CoopData.price(item):
		return "The company cannot afford that."
	return ""


func _purchase(buyer: int, item: String) -> void:
	GameManager.add_money(-CoopData.price(item))
	(data["campaign"]["upgrades"] as Array).append(item)
	note("%s bought %s." % [name_of(buyer), CoopData.title(item)])
	_mark_dirty()
	publish()
	Net.broadcast("notice", {"title": "Corporate Store", "text": "%s delivered, courtesy of %s." % [CoopData.title(item), name_of(buyer)]})


func _store_approve(id: int, serial: int, allow: bool) -> void:
	if id != 1:
		return
	for request: Dictionary in purchases:
		if int(request["request"]) == serial:
			purchases.erase(request)
			var buyer: int = int(request["buyer"])
			# Funds may have gone since the request was made, so check again.
			var refusal: String = _why_not(str(request["item"])) if allow else "The host said no."
			if refusal.is_empty():
				_purchase(buyer, str(request["item"]))
			else:
				Net.to(buyer, "notice", {"title": "Corporate Store", "text": refusal})
			return


func _cosmetic_buy(id: int, key: String) -> void:
	var record: Dictionary = _seat_record(id)
	if not Cosmetics.PREMIUM.has(key) or (record["owned"] as Array).has(key):
		return
	var cost: int = Cosmetics.PREMIUM[key]
	if int(record["commission"]) < cost:
		Net.to(id, "notice", {"title": "Personal Shop", "text": "Not enough personal commission."})
		return
	record["commission"] -= cost
	record["owned"].append(key)
	_mark_dirty()
	_send_wallet(id)


func _discovery(id: String) -> void:
	if id == "lab_registry" and phase != "day16":
		return
	if GameManager.add_discovery(id):
		note("Evidence found: %s." % GameManager.DISCOVERIES[id][0])
		board.append({"id": 100000 + board.size(), "kind": "clue", "text": str(GameManager.DISCOVERIES[id][0]),
			"by": "Evidence", "seat": "", "day": GameManager.day()})
		Net.broadcast("board", {"entries": board})
		publish()


func _flag(name: String) -> void:
	# The only flags the desktop apps set; values are fixed here.
	var values: Dictionary = {"vault": 1, "other_you": 2}
	if values.has(name):
		GameManager.set_story_flag(name, values[name])
		_mark_dirty()
		publish()


# ---------------------------------------------------------------- joining and leaving

func player_joined(id: int) -> void:
	if phase == "lobby":
		send_lobby_wallet(id)
		return
	if data.is_empty():
		return
	_seat_record(id)
	if mode == "showdown":
		_add_contestant(id)
	elif phase != "day16" and day_def != null:
		_make_desk(id)
		queues[id] = []
		# Take a fair share of whoever has the longest queue.
		var total: int = 0
		for other: int in queues:
			total += (queues[other] as Array).size()
		while (queues[id] as Array).size() < total / maxi(1, queues.size()):
			var longest: int = id
			for other: int in queues:
				if (queues[other] as Array).size() > (queues[longest] as Array).size():
					longest = other
			if longest == id:
				break
			queues[id].append(queues[longest].pop_back())
		if phase == "incident":
			states[id] = "done"
	_extras(id)
	Net.to(id, "shared", shared())
	var params: Dictionary = {}
	if phase == "day16":
		params = {"boss_replay": boss_replay}
	Net.to(id, "goto", {"screen": Net.screen, "params": params})
	if phase == "incident":
		_broadcast_incident()


## Nothing a departed player held is allowed to block the others.
func player_left(id: int, seat: String) -> void:
	hq_poses.erase(id)
	on_break.erase(id)
	_booth_uids.erase(id)
	hunts.erase(id)
	if data.is_empty() or phase == "lobby":
		return
	if desks.has(id):
		var desk: OfficeSession = desks[id]
		_departed[seat] = desk.report
		var orphans: Array = []
		if tickets.has(id):
			var ticket: Dictionary = tickets[id]
			ticket["held_by"] = 0
			orphans.append(ticket)
			tickets.erase(id)
		orphans.append_array(queues.get(id, []))
		desks.erase(id)
		queues.erase(id)
		states.erase(id)
		_pending_events.erase(id)
		_help_close(id)
		if mode != "showdown":
			var others: Array = desks.keys()
			if others.is_empty():
				_spare.append_array(orphans)
			else:
				for i: int in orphans.size():
					var heir: int = others[i % others.size()]
					queues[heir].append(orphans[i])
					if states.get(heir, "") == "done":
						states[heir] = "idle"
						_seat_next(heir)
						send_desk(heir)
		for other: int in tickets:
			var held: Dictionary = tickets[other]
			(held["suggestions"] as Dictionary).erase(id)
			if int(held["held_by"]) == id:
				held["held_by"] = 0
				send_database(other)
				Net.to(other, "notice", {"title": "Records", "text": "The file was released to your desk."})
		for bunch: int in queues:
			for queued: Dictionary in queues[bunch]:
				if int(queued["held_by"]) == id:
					queued["held_by"] = 0
	purchases = purchases.filter(func(request: Dictionary) -> bool: return int(request["buyer"]) != id)
	report_ready.erase(id)
	if phase == "office":
		_check_day_over()
	elif phase == "incident":
		(incident["ready"] as Dictionary).erase(id)
		(incident["votes"] as Dictionary).erase(id)
		_broadcast_incident()
		_advance_if_ready()
		_count_votes()


# ---------------------------------------------------------------- the incident

func start_incident() -> void:
	phase = "incident"
	incident = {"step": "collapse", "denials": 0, "ready": {}, "records": {}, "votes": {}}
	for id: String in database:
		database[id]["name"] = "Winy"
	save_now()
	_broadcast_database()
	_broadcast_incident()


## Each employee remembers a different part of the truth.
func incident_facts(id: int) -> Array:
	var facts: PackedStringArray = Story.facts(15)
	var order: Array = desks.keys()
	order.sort()
	var at: int = order.find(id)
	if at < 0:
		return []
	var mine: Array = []
	for i: int in facts.size():
		if i % order.size() == at:
			mine.append(facts[i])
	return mine


func _send_incident(id: int) -> void:
	Net.to(id, "incident", {"step": incident["step"], "denials": incident["denials"], "records": incident["records"],
		"votes": incident["votes"].values(), "voted": (incident["votes"] as Dictionary).has(id), "facts": incident_facts(id)})


func _broadcast_incident() -> void:
	if phase != "incident":
		return
	for id: int in desks:
		_send_incident(id)


func _incident_step(step: String) -> void:
	incident["step"] = step
	incident["ready"] = {}
	_broadcast_incident()


func _incident_ready(id: int) -> void:
	if phase == "incident" and desks.has(id):
		incident["ready"][id] = true
		_advance_if_ready()


func _advance_if_ready() -> void:
	if desks.is_empty():
		return
	for id: int in desks:
		if not (incident["ready"] as Dictionary).has(id):
			return
	match str(incident["step"]):
		"collapse":
			_incident_step("ceo")
		"denied":
			_incident_step("restore")


func _incident_deny() -> void:
	if phase != "incident" or incident["step"] != "ceo":
		return
	incident["denials"] = int(incident["denials"]) + 1
	if int(incident["denials"]) >= 3:
		_incident_step("denied")
	else:
		_broadcast_incident()


func _incident_record(id: int, index: int, name: String) -> void:
	var profiles: Array = preload("res://scripts/desktop/apps/recovery_app.gd").PROFILES
	if phase != "incident" or incident["step"] != "restore" or index < 0 or index >= profiles.size():
		return
	if str(profiles[index][0]) != name:
		Net.to(id, "incident.wrong", {"index": index})
		return
	incident["records"][str(index)] = name
	note("%s restored a record." % name_of(id))
	if (incident["records"] as Dictionary).size() >= profiles.size():
		database = Catalog.database()
		for desk: OfficeSession in desks.values():
			desk.database = database
		_broadcast_database()
		_incident_step("claimants")
	else:
		_broadcast_incident()


func _incident_vote(id: int, index: int) -> void:
	if phase != "incident" or incident["step"] != "claimants" or not desks.has(id) or index < 0 or index > 2:
		return
	incident["votes"][id] = index
	_broadcast_incident()
	_count_votes()


func _count_votes() -> void:
	if phase != "incident" or incident["step"] != "claimants" or desks.is_empty():
		return
	var votes: Dictionary = incident["votes"]
	for id: int in desks:
		if not votes.has(id):
			return
	var tally: Array = [0, 0, 0]
	for choice: int in votes.values():
		tally[choice] += 1
	var best: int = tally.find(tally.max())
	# A tie goes to the host's vote.
	if tally.count(tally.max()) > 1:
		best = votes.get(1, best)
	if best != real_claimant():
		incident["votes"] = {}
		Net.broadcast("incident.wrong_claimant", {})
		_broadcast_incident()
		return
	_incident_step("blackout")
	get_tree().create_timer(14.0 * pace).timeout.connect(func() -> void:
		if phase == "incident":
			GameManager.reach_boss_day()
			start_boss(false, true))


## Matches IncidentController's shuffle, which clients draw from the same seed.
func claimant_order_seed() -> int:
	return int(data["campaign"]["seed"]) % 1000


func real_claimant() -> int:
	var list: Array = [true, false, false]
	var order: RandomNumberGenerator = RandomNumberGenerator.new()
	order.seed = 15
	for i: int in range(2, 0, -1):
		var j: int = order.randi_range(0, i)
		var held: bool = list[i]
		list[i] = list[j]
		list[j] = held
	return list.find(true)


# ---------------------------------------------------------------- the last shift

func start_boss(replay: bool, awaken: bool = false) -> void:
	phase = "day16"
	boss_run = {}
	boss_replay = replay
	desks.clear()
	_mark_dirty()
	save_now()
	publish()
	Net.go("day16", {"boss_replay": replay, "awaken": awaken})


## Called by the host's 3D scene when the last fight is won.
func record_boss(record: Dictionary) -> void:
	data["boss_records"].append(record)
	while (data["boss_records"] as Array).size() > 20:
		data["boss_records"].pop_front()
	data["profile"]["day16_complete"] = true
	data["profile"]["day16_reached"] = true
	data["campaign"]["boss"] = {}
	_mark_dirty()
	if slot_path.is_empty():
		# Replays keep their times in the chosen slot without touching its campaign.
		var target: String = CoopData.slot_path(Net.data_folder, int(Net.lobby["slot"]))
		var saved: Dictionary = CoopData.read(target)
		if saved.is_empty():
			saved = CoopData.new_save(GameManager.difficulty())
			saved["profile"]["day16_complete"] = true
		saved["boss_records"].append(record)
		saved["profile"]["boss_wins"] = int(saved["profile"].get("boss_wins", 0)) + 1
		CoopData.write(target, saved)
	else:
		save_now()


# ---------------------------------------------------------------- showdown

func start_showdown(minutes: int) -> void:
	phase = "showdown"
	day_def = Catalog.day(8).duplicate()
	day_def.two_booths = false
	day_def.tutorial = PackedStringArray()
	day_def.title = "Verification Department Showdown"
	database = Catalog.database()
	corrupted.clear()
	desks.clear()
	queues.clear()
	tickets.clear()
	states.clear()
	helping.clear()
	purchases.clear()
	_pending_events.clear()
	_spare.clear()
	_departed.clear()
	_used_events = []
	var seed_value: int = int(data["campaign"]["seed"])
	var order: RandomNumberGenerator = RandomNumberGenerator.new()
	order.seed = seed_value
	var sized: DayDefinition = day_def.duplicate()
	# Long enough that nobody runs out of visitors before the clock does.
	sized.visitors = 90 + minutes * 40
	showdown = {"seed": seed_value, "left": minutes * 60.0 * pace, "scores": {},
		"roster": Array(EncounterGenerator.roster(sized, order))}
	Net.chat_muted = true
	for id: int in Net.players:
		_add_contestant(id)
	Net.refresh_roster()
	publish()
	Net.go("office")


func _add_contestant(id: int) -> void:
	var seat: String = Net.seat_of(id)
	_make_desk(id)
	if not showdown["scores"].has(seat):
		showdown["scores"][seat] = {"name": name_of(id), "score": 0, "correct": 0, "wrong": 0, "streak": 0, "at": 0}
	queues[id] = []
	# A returning contestant carries on where they stopped.
	for i: int in range(int(showdown["scores"][seat]["at"]), (showdown["roster"] as Array).size()):
		queues[id].append(_ticket(i, str(showdown["roster"][i])))


func _score(id: int, correct: bool, ticket: Dictionary) -> void:
	var row: Dictionary = showdown["scores"][Net.seat_of(id)]
	row["at"] = int(ticket["index"]) + 1
	if correct:
		var seconds: float = (Time.get_ticks_msec() - int(ticket["seated_at"])) / 1000.0
		row["streak"] += 1
		row["correct"] += 1
		row["score"] += 100 + maxi(0, 50 - int(seconds * 2.0)) + mini(50, (int(row["streak"]) - 1) * 10)
	else:
		row["streak"] = 0
		row["wrong"] += 1
		row["score"] -= 75
	_send_scores()


func standings() -> Array:
	var rows: Array = []
	for row: Dictionary in showdown.get("scores", {}).values():
		var total: int = int(row["correct"]) + int(row["wrong"])
		var copy: Dictionary = row.duplicate()
		copy["accuracy"] = 0 if total == 0 else roundi(100.0 * int(row["correct"]) / total)
		rows.append(copy)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["score"]) > int(b["score"]))
	return rows


func _send_scores() -> void:
	Net.broadcast("showdown.score", {"rows": standings(), "left": showdown["left"]})


func finish_showdown() -> void:
	if phase != "showdown":
		return
	phase = "ended"
	# Accuracy bonus: up to 200 points for a careful match of at least five cases.
	for row: Dictionary in showdown["scores"].values():
		var total: int = int(row["correct"]) + int(row["wrong"])
		if total >= 5:
			row["score"] += roundi(200.0 * int(row["correct"]) / total)
	Net.chat_muted = false
	Net.refresh_roster()
	last_report = {"rows": standings()}
	tickets.clear()
	Net.broadcast("showdown.end", last_report)


# ---------------------------------------------------------------- time

func _process(delta: float) -> void:
	_tick_building(delta)
	_announce_cooldown = maxf(0.0, _announce_cooldown - delta)
	if _dirty:
		_save_timer -= delta
		if _save_timer <= 0.0:
			_save_timer = 2.0
			save_now()
	if phase == "showdown":
		showdown["left"] = float(showdown["left"]) - delta
		if float(showdown["left"]) <= 0.0:
			finish_showdown()
		return
	if phase != "office":
		return
	_tick_hunts(delta)
	for key: String in _repairs.keys():
		_repairs[key] -= delta / maxf(0.001, pace)
		if _repairs[key] <= 0.0:
			_repairs.erase(key)
			var clean: Dictionary = Catalog.database()
			for id: String in corrupted.duplicate():
				database[id] = clean[id]
				corrupted.erase(id)
			_broadcast_database()
			note("The shared recovery contract repaired the database.")
	_clock -= delta
	var send_time: bool = _clock <= 0.0
	if send_time:
		_clock = 1.0
	for id: int in tickets.keys():
		if states.get(id, "") != "working" or on_break.has(id):
			continue
		var desk: OfficeSession = desks[id]
		# Orientation days go gently while everyone reads the tips.
		var rate: float = 0.5 if not day_def.tutorial.is_empty() else 1.0
		match desk.tick(delta * rate):
			"complain":
				var visitor: Encounter = desk.current()
				Net.to(id, "desk.say", {"text": visitor.definition().dialogue.pick("waiting", desk.rng), "expression": "angry"})
			"leave":
				var hollow: bool = desk.current().character_id == "hollow"
				desk.timeout_leave()
				_close_case(id)
				publish()
				if hollow and mode != "showdown":
					start_hunt(id)
					Net.to(id, "hunt.start", {"report": desk.report})
				else:
					Net.to(id, "desk.left", {"report": desk.report})
				continue
		if send_time:
			Net.to(id, "desk.time", {"uid": desk.current().uid, "left": desk.current().time_left})
	_notice_timer -= delta
	if _notice_timer <= 0.0:
		_notice_timer = _rng.randf_range(55.0, 100.0)
		if desks.size() > 1:
			Net.broadcast("msg", {"from": 0, "name": "Management", "private": false,
				"text": CoopData.MANAGEMENT[_rng.randi_range(0, CoopData.MANAGEMENT.size() - 1)]})
