extends Node
## Campaign state, economy, progression flow and ending unlocks.
## `campaign` points at the saved run, or at a sandbox copy while replaying.

signal money_changed
signal upgrades_changed
signal discovery_added(id: String)

const LAST_DAY: int = 15
const BOSS_DAY: int = 16
const OFFICE_SCENE: String = "res://scenes/office/office.tscn"
const DAY16_SCENE: String = "res://scenes/headquarters/day16.tscn"
const MENU_SCENE: String = "res://scenes/menus/main_menu.tscn"
const ENDING_SCENE: String = "res://scenes/endings/ending_screen.tscn"

## Hidden evidence. Finding all of them opens the secret ending.
const DISCOVERIES: Dictionary = {
	"deleted_memo": ["The deleted memo", "Something in the Recycle Bin was not meant to be thrown away."],
	"camera_glimpse": ["Caught on camera", "Flag what should not be on a security feed."],
	"hidden_folder": ["Folder 4343", "The calculator likes one number more than it should."],
	"about_log": ["The version lie", "Ask WinyOS about itself. Then insist."],
	"email_header": ["Sent from inside", "Read where a strange email really came from."],
	"lab_registry": ["The original registry", "Somewhere nobody has worked for a long time."],
}

const UPGRADE_IDS: Array[String] = [
	"fast_scanner", "better_cameras", "document_analysis", "questions", "db_recovery",
	"auto_signature", "monitor_space", "furniture", "decorations", "premium_license",
]

var campaign: Dictionary = {}
var replay: bool = false
## Multiplayer: `campaign` belongs to the session and is never written to the
## single-player save. The host passes a saver; clients hold a read-only copy.
var coop: bool = false
var coop_profile: Dictionary = {}
var coop_saver: Callable
var boss_options: Dictionary = {}
var upgrades: Dictionary = {}


func _ready() -> void:
	for id: String in UPGRADE_IDS:
		var path: String = "res://resources/upgrades/%s.tres" % id
		if ResourceLoader.exists(path):
			upgrades[id] = load(path)
	if not SaveManager.data["campaign"].is_empty():
		campaign = SaveManager.data["campaign"]


static func new_campaign(difficulty_level: int, seed_value: int = 0) -> Dictionary:
	return {
		"seed": seed_value if seed_value != 0 else randi_range(1000, 999999999),
		"day": 1, "money": 100, "difficulty": difficulty_level, "upgrades": [],
		"correct": 0, "wrong": 0, "unprocessed": 0, "riny_admitted": 0, "winy_rejected": 0,
		"reputation": 50, "history": [], "discoveries": [], "flags": {},
		"learning": {"thumb": 0, "signature": 0, "card": 0, "face": 0, "trick": 0},
		"day_state": {}, "boss": {}, "tutorials": [], "quota": {}, "interest": 0,
	}


func has_save() -> bool:
	return not (SaveManager.data["campaign"] as Dictionary).is_empty()


func ensure_campaign() -> void:
	var defaults: Dictionary = new_campaign(difficulty_setting())
	for key: String in defaults:
		if not campaign.has(key):
			campaign[key] = defaults[key]


func difficulty_setting() -> int:
	return int(SettingsManager.value("difficulty"))


func difficulty() -> int:
	return int(campaign.get("difficulty", difficulty_setting()))


func set_difficulty(level: int) -> void:
	SettingsManager.set_value("difficulty", level)
	if not campaign.is_empty():
		campaign["difficulty"] = level
		persist()


func profile() -> Dictionary:
	return coop_profile if coop else SaveManager.data["profile"]


func persist() -> void:
	if coop:
		if coop_saver.is_valid():
			coop_saver.call()
		return
	if not replay and not campaign.is_empty():
		SaveManager.data["campaign"] = campaign
	SaveManager.save_game()


func new_game() -> void:
	replay = false
	if has_save():
		SaveManager.archive_current()
	campaign = new_campaign(difficulty_setting())
	persist()


func load_campaign() -> void:
	replay = false
	campaign = SaveManager.data["campaign"]
	ensure_campaign()


func continue_game() -> void:
	load_campaign()
	enter_current_day()


func enter_current_day() -> void:
	if day() >= BOSS_DAY:
		SceneManager.goto(DAY16_SCENE, {"awaken": false})
	else:
		SceneManager.goto(OFFICE_SCENE)


## Plays an earlier day on a copy of the campaign; the real run is untouched.
func start_replay(target_day: int) -> void:
	replay = false
	var source: Dictionary = SaveManager.data["campaign"]
	campaign = source.duplicate(true) if not source.is_empty() else new_campaign(difficulty_setting())
	replay = true
	ensure_campaign()
	campaign["day"] = clampi(target_day, 1, BOSS_DAY)
	campaign["day_state"] = {}
	campaign["boss"] = {}
	enter_current_day()


func start_boss_replay(options: Dictionary) -> void:
	replay = false
	var source: Dictionary = SaveManager.data["campaign"]
	campaign = source.duplicate(true) if not source.is_empty() else new_campaign(difficulty_setting())
	replay = true
	ensure_campaign()
	boss_options = options
	campaign["difficulty"] = int(options.get("difficulty", difficulty_setting()))
	campaign["day"] = BOSS_DAY
	campaign["boss"] = {}
	SceneManager.goto(DAY16_SCENE, {"awaken": false, "boss_replay": true})


func end_replay() -> void:
	replay = false
	boss_options = {}
	campaign = SaveManager.data["campaign"]


func to_menu() -> void:
	AudioManager.stop_all()
	if replay:
		end_replay()
	SceneManager.goto(MENU_SCENE)


func day() -> int:
	return int(campaign.get("day", 1))


func money() -> int:
	return int(campaign.get("money", 0))


func add_money(amount: int) -> void:
	campaign["money"] = money() + amount
	money_changed.emit()


func add_reputation(amount: int) -> void:
	campaign["reputation"] = clampi(int(campaign.get("reputation", 50)) + amount, 0, 100)


func accuracy() -> float:
	var total: int = int(campaign.get("correct", 0)) + int(campaign.get("wrong", 0))
	if total == 0:
		return 100.0
	return 100.0 * float(campaign.get("correct", 0)) / float(total)


func has_upgrade(id: String) -> bool:
	return (campaign.get("upgrades", []) as Array).has(id)


func buy_upgrade(id: String) -> bool:
	if coop:
		# The host checks the shared funds; the new balance arrives with the next update.
		Net.send("store.buy", {"id": id})
		return false
	if has_upgrade(id) or not upgrades.has(id):
		return false
	var price: int = (upgrades[id] as UpgradeDefinition).price
	if money() < price:
		return false
	add_money(-price)
	(campaign["upgrades"] as Array).append(id)
	upgrades_changed.emit()
	persist()
	return true


func has_discovery(id: String) -> bool:
	return (campaign.get("discoveries", []) as Array).has(id)


func add_discovery(id: String) -> bool:
	if has_discovery(id) or not DISCOVERIES.has(id):
		return false
	if coop and not Net.is_host:
		Net.send("discovery", {"id": id})
		return true
	(campaign["discoveries"] as Array).append(id)
	discovery_added.emit(id)
	persist()
	return true


func story_flag(name: String) -> Variant:
	return (campaign.get("flags", {}) as Dictionary).get(name, 0)


func set_story_flag(name: String, flag_value: Variant = 1) -> void:
	(campaign["flags"] as Dictionary)[name] = flag_value
	if coop and not Net.is_host:
		Net.send("flag", {"name": name})


func record_rare_event(id: String) -> void:
	var seen: Array = profile()["rare_events"]
	if not seen.has(id):
		seen.append(id)


func unlock_ending(id: String) -> void:
	profile()["last_ending"] = id
	var unlocked: Array = profile()["endings"]
	if not unlocked.has(id):
		unlocked.append(id)
	SaveManager.save_game()


func show_ending(id: String, then: String = "menu") -> void:
	unlock_ending(id)
	SceneManager.goto(ENDING_SCENE, {"ending": id, "then": then})


## Called after the daily report. Returns the next day number.
func advance_day() -> int:
	campaign["day"] = day() + 1
	campaign["day_state"] = {}
	if not replay:
		profile()["furthest_day"] = maxi(int(profile()["furthest_day"]), mini(day(), BOSS_DAY))
	persist()
	return day()


func reach_boss_day() -> void:
	campaign["day"] = BOSS_DAY
	campaign["day_state"] = {}
	campaign["boss"] = {}
	if not replay:
		profile()["furthest_day"] = BOSS_DAY
		profile()["day16_reached"] = true
	persist()


func complete_boss() -> void:
	profile()["day16_complete"] = true
	profile()["day16_reached"] = true
	profile()["boss_wins"] = int(profile().get("boss_wins", 0)) + 1
	campaign["boss"] = {}
	SaveManager.save_game()
	persist()


# ---------------------------------------------------------------- personnel files

## Three campaigns in one save file. `campaign` in the file is always the one
## in use, so the Classic menu and older builds keep working unchanged.
const SLOTS: int = 3


func active_slot() -> int:
	return int(SaveManager.data.get("active_slot", 1))


func slot_campaign(slot: int) -> Dictionary:
	if slot == active_slot():
		return SaveManager.data["campaign"]
	return (SaveManager.data.get("slots", {}) as Dictionary).get(str(slot), {})


func use_slot(slot: int) -> void:
	if coop or slot == active_slot() or slot < 1 or slot > SLOTS:
		return
	end_replay()
	var slots: Dictionary = SaveManager.data.get("slots", {})
	slots[str(active_slot())] = SaveManager.data["campaign"]
	SaveManager.data["campaign"] = slots.get(str(slot), {})
	slots.erase(str(slot))
	SaveManager.data["slots"] = slots
	SaveManager.data["active_slot"] = slot
	campaign = SaveManager.data["campaign"]
	SaveManager.save_game()


## Postgame wandering on a copy of the file: nothing here moves the story.
func start_free_roam() -> void:
	replay = false
	var source: Dictionary = SaveManager.data["campaign"]
	campaign = source.duplicate(true) if not source.is_empty() else new_campaign(difficulty_setting())
	replay = true
	ensure_campaign()
	campaign["day_state"] = {}
	SceneManager.goto(Presentation.HQ_SCENE, {"act": "roam"})


# ---------------------------------------------------------------- multiplayer

func begin_coop(session_campaign: Dictionary, session_profile: Dictionary, saver: Callable = Callable()) -> void:
	coop = true
	replay = false
	campaign = session_campaign
	coop_profile = session_profile
	coop_saver = saver
	ensure_campaign()


## A client's copy of the shared numbers, refreshed by the host.
func apply_coop_replica(data: Dictionary) -> void:
	coop = true
	replay = false
	campaign = data["campaign"]
	coop_profile = data["profile"]
	coop_saver = Callable()
	ensure_campaign()
	money_changed.emit()
	upgrades_changed.emit()


func end_coop() -> void:
	if not coop:
		return
	coop = false
	coop_saver = Callable()
	coop_profile = {}
	boss_options = {}
	campaign = SaveManager.data["campaign"]
