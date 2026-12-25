class_name CoopData
extends RefCounted
## Multiplayer save slots, multiplayer-only upgrades and shared wording.

const SLOTS: int = 3
const COOP_VERSION: int = 1
const APPROVAL_PRICE: int = 500

## id -> [name, price, description, earliest day, advantage on the last shift]
const UPGRADES: Dictionary = {
	"evidence_relay": ["Pneumatic Evidence Tubes", 350, "Department files arrive instantly instead of after six seconds.", 3, "A colleague gets you up faster."],
	"shared_recovery": ["Shared Recovery Contract", 550, "Corrupted records repair themselves after 20 seconds.", 6, "Terminals restore 10% faster."],
	"extra_equipment": ["Second Set of Everything", 650, "Scanners never error and visitors wait 20% longer.", 6, "Staplers reload faster."],
	"multi_cameras": ["Networked Cameras", 800, "Cameras post every sighting to the shared board.", 8, "The minimap always shows Riny."],
	"backup_terminals": ["Emergency Backup Terminals", 1400, "A spare of the spare. +2 reputation each morning.", 11, "Each employee gets one self-recovery."],
	"premium_plants": ["Premium Corporate Plants", 1900, "A plant for every desk. They are very real. +3 reputation each morning.", 12, "Everyone starts with 15 extra health."],
}

const MANAGEMENT: Array[String] = [
	"Reminder: collaboration is mandatory and will be measured.",
	"Please stop looking at each other's desks unless it is for work.",
	"Friday is Casual Identity Day. It is cancelled.",
	"Whoever keeps scanning their own thumb: we know.",
	"The team-building exercise is the job.",
	"Your booths are now 4% closer together. You may not notice.",
	"If you see a colleague with a sword, that is not your colleague.",
]

const MODES: Array = [["campaign", "Co-op Campaign"], ["boss", "Boss Replay"], ["showdown", "Verification Showdown"]]
## The five single-player modifiers, then the ones that need colleagues.
const BOSS_MODIFIERS: Array = [
	["caffeinated", "Caffeinated Riny", "He is faster."],
	["glass", "Glass Identity", "You take double damage."],
	["bottomless", "Bottomless Stapler", "Unlimited ammo."],
	["tiny_riny", "Riny 0.5", "Smaller, somehow ruder."],
	["no_hud", "Unregistered Employee", "No health bar."],
	["double", "Double Management", "Two Rinys, each a little weaker."],
	["restructuring", "Corporate Restructuring", "The floor plan keeps changing."],
	["teamwork", "Mandatory Teamwork", "Terminals need two people."],
	["budget", "Budget Cuts", "Half the pickups."],
	["meetings", "Unlimited Meetings", "Far more popups."],
	["timed", "Employee of the Minute", "Eight minutes, or start again."],
]

## WinyOS additions, in the same shape as WinyDesktop.APPS.
const APPS: Dictionary = {
	"messenger": ["Corporate Messenger", "mail", "res://scripts/coop/apps/messenger_app.gd", Vector2(360, 320)],
	"board": ["Shared Evidence", "evidence", "res://scripts/coop/apps/board_app.gd", Vector2(400, 340)],
	"monitor": ["Connection Monitor", "camera", "res://scripts/coop/apps/monitor_app.gd", Vector2(360, 240)],
	"transfers": ["Visitor Transfers", "files", "res://scripts/coop/apps/transfer_app.gd", Vector2(350, 330)],
	"mplog": ["Team Incident Log", "incident", "res://scripts/coop/apps/log_app.gd", Vector2(360, 280)],
	"store": ["Shared Store", "store", "res://scripts/coop/apps/coop_store_app.gd", Vector2(430, 390)],
	"recovery": ["Record Recovery", "database", "res://scripts/coop/apps/coop_recovery_app.gd", Vector2(450, 420)],
}

const CANNED: Array[String] = [
	"Can you check this one?", "I have a bad feeling about mine.", "That was definitely Riny.",
	"Coffee?", "Not my department.", "Per my last message.",
]


static func slot_path(folder: String, slot: int) -> String:
	return folder.path_join("campaign_%d.json" % clampi(slot, 1, SLOTS))


static func new_save(difficulty: int) -> Dictionary:
	return {"coop_version": COOP_VERSION, "campaign": GameManager.new_campaign(difficulty),
		"profile": SaveManager.default_profile(), "seats": {}, "boss_records": [],
		"config": {"difficulty": difficulty}}


## Same checksummed wrapper and backup rule as the single-player save.
static func write(path: String, data: Dictionary) -> bool:
	var payload: String = JSON.stringify(data)
	var temp: String = path + ".tmp"
	var file: FileAccess = FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		push_warning("Could not write multiplayer save: %s" % error_string(FileAccess.get_open_error()))
		return false
	file.store_string(JSON.stringify({"version": SaveManager.CURRENT_VERSION, "checksum": payload.sha256_text(), "payload": payload}))
	file.close()
	if SaveManager.read_valid(temp).is_empty():
		return false
	if not SaveManager.read_valid(path).is_empty():
		DirAccess.copy_absolute(path, path + ".bak")
	return DirAccess.rename_absolute(temp, path) == OK


## {} when the slot is empty or both copies are unreadable.
static func read(path: String) -> Dictionary:
	for candidate: String in [path, path + ".bak"]:
		var raw: Dictionary = SaveManager.read_valid(candidate)
		if raw.has("campaign"):
			return _repair(SaveManager._restore_ints(raw))
	if FileAccess.file_exists(path):
		DirAccess.copy_absolute(path, "%s.damaged-%d" % [path, int(Time.get_unix_time_from_system())])
	return {}


static func _repair(data: Dictionary) -> Dictionary:
	var fresh: Dictionary = new_save(int((data.get("config", {}) as Dictionary).get("difficulty", 1)))
	for key: String in fresh:
		if not data.has(key):
			data[key] = fresh[key]
	for key: String in fresh["profile"]:
		if not (data["profile"] as Dictionary).has(key):
			data["profile"][key] = fresh["profile"][key]
	return data


static func summary(folder: String, slot: int) -> String:
	var data: Dictionary = read(slot_path(folder, slot))
	if data.is_empty():
		return "Slot %d: empty" % slot
	var campaign: Dictionary = data["campaign"]
	var day: int = int(campaign.get("day", 1))
	return "Slot %d: Day %s, $%d" % [slot, str(day) if day <= 15 else "16", int(campaign.get("money", 0))]


static func is_upgrade(id: String) -> bool:
	return UPGRADES.has(id) or GameManager.upgrades.has(id)


static func price(id: String) -> int:
	if UPGRADES.has(id):
		return int(UPGRADES[id][1])
	return (GameManager.upgrades[id] as UpgradeDefinition).price


static func title(id: String) -> String:
	if UPGRADES.has(id):
		return str(UPGRADES[id][0])
	return (GameManager.upgrades[id] as UpgradeDefinition).display_name


static func earliest_day(id: String) -> int:
	return int(UPGRADES[id][3]) if UPGRADES.has(id) else 1
