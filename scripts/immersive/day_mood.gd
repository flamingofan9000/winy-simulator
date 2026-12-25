class_name DayMood
extends RefCounted
## How the building feels on a given day: who is in, what has stopped working
## and what the intercom says. Visitors and rules are not touched here.

const CALM: Array[String] = [
	"Good morning! Your future is Winy.",
	"The cafeteria reminds staff that the cheese is real this week.",
	"Would whoever keeps verifying the coffee machine please stop.",
	"Parking: spaces marked W are for Winy. All spaces are marked W.",
]
const ODD: Array[String] = [
	"A reminder that you are expected to be the same person after lunch.",
	"Would Employee Winy please collect Employee Winy from reception.",
	"The database is fine. The database would like you to know it is fine.",
	"If the elevator calls you by name, please answer politely.",
]
const MISSING: Array[String] = [
	"Employee Winy is currently on break. If you encounter Employee Winy elsewhere in the building, please notify management.",
	"Mrs. Penn is not missing. Please stop saying she is missing. Please stop saying her name.",
	"Departments reporting zero staff should report this to their staff.",
	"The lights on this floor are saving themselves for later.",
]
const EMPTY: Array[String] = [
	"Attention. If you are hearing this, you are the only one hearing this.",
	"Mirrors on floor two are performing as expected. Do not ask what was expected.",
	"Management thanks the remaining employee for remaining.",
	"Corridor closures are for your identity.",
]
const LAST: Array[String] = [
	"Good morning. Good morning. Good.",
	"Employee. Employee. Please hold your face for verification.",
	"All records are accurate. All records are Winy.",
]


static func for_day(day: int, act: String = "day") -> Dictionary:
	var mood: Dictionary = {"day": day, "announcements": CALM, "staff": 1.0, "flicker": [], "closed": [], "corruption": 0.0,
		"riny_walls": false, "elevator_odd": 0.0, "sixth_floor": false, "cars": 9, "lit": 0.9, "silhouettes": 0,
		"sky": "#9fd4ea", "sign": "WINY INDUSTRIES", "empty_desks": false}
	if day >= 5:
		mood.merge({"announcements": ODD, "staff": 0.9, "elevator_odd": 0.08, "cars": 7, "lit": 0.8, "sky": "#8fc0d8"}, true)
	if day >= 9:
		mood.merge({"announcements": MISSING, "staff": 0.6, "elevator_odd": 0.18, "cars": 5, "lit": 0.55, "silhouettes": 2,
			"flicker": ["Server Room", "Archive Stacks", "Filing Room", "Locker Room"], "empty_desks": true,
			"closed": ["power", "old_equipment"], "sky": "#8a9bb0", "sign": "WINY IND  TRIES"}, true)
	if day >= 13:
		mood.merge({"announcements": EMPTY, "staff": 0.3, "elevator_odd": 0.35, "cars": 2, "lit": 0.25, "silhouettes": 4, "sixth_floor": true,
			"flicker": ["Lobby", "Main Hall", "Server Room", "Archive Stacks", "Filing Room", "Locker Room", "Cafeteria"],
			"closed": ["power", "old_equipment", "conference", "refurb", "booth_d"], "sky": "#5a5f78", "corruption": 0.08}, true)
	if day >= 15:
		mood.merge({"announcements": LAST, "staff": 0.15, "elevator_odd": 0.7, "cars": 1, "lit": 0.1, "corruption": 0.3,
			"riny_walls": true, "sky": "#3a2638", "sign": "RINY INDUSTRIES"}, true)
	if act == "lockout":
		mood.merge({"staff": 0.0, "corruption": 0.45, "cars": 0, "lit": 0.0, "sky": "#1a0c18", "elevator_odd": 0.0,
			"announcements": [] as Array[String], "closed": [], "silhouettes": 5}, true)
	return mood


## The reception and building after the story, coloured by the last ending seen.
static func after_story(ending: String) -> Dictionary:
	var mood: Dictionary = for_day(3)
	match ending:
		"restored", "employee_month", "winy_enterprise":
			mood.merge({"staff": 1.0, "cars": 10, "lit": 1.0, "sky": "#ffd9a0", "announcements": ["Good morning. Every face accounted for.", "Mrs. Penn has found her mug."] as Array[String]}, true)
		"riny_takeover":
			mood.merge({"riny_walls": true, "corruption": 0.2, "sky": "#7a3040", "sign": "RINY INDUSTRIES", "staff": 0.7}, true)
		"never_registered", "identity_crisis":
			mood.merge({"staff": 0.3, "cars": 2, "lit": 0.3, "sky": "#20243a", "announcements": EMPTY, "sixth_floor": true}, true)
		_:
			mood.merge({"staff": 0.6, "cars": 5, "flicker": ["Server Room"], "announcements": ODD}, true)
	return mood
