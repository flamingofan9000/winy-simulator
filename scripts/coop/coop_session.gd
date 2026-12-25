class_name CoopSession
extends OfficeSession
## One player's view of their own desk. Evidence is examined locally and reported
## to the host; verdicts, money and patience are decided there.

var waiting_count: int = 0
var company_total: int = 0

var _reported: Dictionary = {}


func setup_mirror(day_number: int) -> void:
	day_def = Catalog.day(day_number).duplicate()
	day_def.two_booths = false
	difficulty = GameManager.difficulty()
	rng.randomize()
	database = Catalog.database()
	report = {"correct": 0, "wrong": 0, "unprocessed": 0, "earnings": 0, "mistakes": [], "incidents": []}


func apply_state(state: Dictionary) -> void:
	database = state["database"]
	corrupted.assign(state["corrupted"])
	report = state["report"]
	waiting_count = int(state["waiting"])
	company_total = int(state["company_total"])
	ui_broken = bool(state["ui_broken"])
	booths[0] = null if state["visitor"] == null else NetProtocol.unpack_visitor(state["visitor"])


func apply_database(records: Dictionary, broken: Array) -> void:
	database = records
	corrupted.assign(broken)
	database_changed.emit()


func clear_visitor() -> void:
	booths[0] = null


func fill_booths() -> void:
	pass


func visitors_left() -> int:
	return waiting_count + (1 if booths[0] != null else 0)


func is_day_complete() -> bool:
	return false


func save_state() -> void:
	pass


func _uid() -> String:
	return current().uid if current() != null else ""


func note_check(method: String) -> void:
	super(method)
	var key: String = _uid() + method
	if current() != null and not _reported.has(key):
		_reported[key] = true
		Net.send("desk.check", {"uid": _uid(), "method": method})


func perform_scan(kind: String) -> void:
	super(kind)
	if current() != null:
		note_check(kind)


func scan_problem(kind: String) -> String:
	var problem: String = super(kind)
	if problem.begins_with("SCANNER ERROR") and GameManager.has_upgrade("extra_equipment"):
		return ""
	return problem


func request_signature() -> bool:
	var available: bool = super()
	if available:
		note_check("signature")
	return available


func _asked(question: String) -> void:
	Net.send("desk.asked", {"uid": _uid(), "question": question})


func ask(question: String) -> Dictionary:
	_asked(question)
	return super(question)


func ask_trick() -> String:
	_asked("trick")
	return super()


func accuse() -> String:
	_asked("accuse")
	return super()


func restore_record(id: String) -> void:
	Net.send("desk.restore", {"id": id})


func request_file(_id: String) -> void:
	if current() != null:
		Net.send("file.request", {"uid": _uid()})
