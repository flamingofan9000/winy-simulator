class_name Catalog
extends RefCounted
## Loads the data Resources and builds the company database from them.

const CHARACTER_IDS: Array[String] = [
	"winy", "riny", "tiny", "biny", "winy_exe", "riny_pro", "winy_enterprise",
	"unregistered_winy", "refurbished_winy", "winy_10", "winy_11", "gary", "hollow",
]
const EVENT_IDS: Array[String] = [
	"account_nag", "shortcuts", "assignment", "attendance", "scanner_os", "vending", "winycoins",
	"screenshot_id", "db_swap", "buggy_update", "company_name", "riny_email", "fire_drill",
	"late_43", "riny_self", "two_winys", "other_you", "printer", "golden_winy", "own_call",
]

static var _characters: Dictionary = {}
static var _events: Array[EventDefinition] = []
static var _days: Dictionary = {}


static func character(id: String) -> CharacterDefinition:
	if not _characters.has(id):
		_characters[id] = load("res://resources/characters/%s.tres" % id)
	return _characters[id]


static func day(number: int) -> DayDefinition:
	var index: int = clampi(number, 1, 15)
	if not _days.has(index):
		_days[index] = load("res://resources/encounters/day_%02d.tres" % index)
	return _days[index]


static func events() -> Array[EventDefinition]:
	if _events.is_empty():
		for id: String in EVENT_IDS:
			_events.append(load("res://resources/events/%s.tres" % id) as EventDefinition)
	return _events


static func event(id: String) -> EventDefinition:
	for item: EventDefinition in events():
		if item.id == id:
			return item
	return null


## Canonical records keyed by character id. Always a fresh copy.
static func database() -> Dictionary:
	var records: Dictionary = {}
	for id: String in CHARACTER_IDS:
		var definition: CharacterDefinition = character(id)
		if not definition.record.is_empty():
			var record: Dictionary = definition.record.duplicate(true)
			record["name"] = definition.display_name
			record["title"] = definition.role_title
			record["requirement"] = definition.requirement
			record["rule"] = definition.rule_text
			records[id] = record
	return records
