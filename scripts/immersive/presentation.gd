class_name Presentation
extends RefCounted
## Which way the campaign is shown. Rules, saves, visitors, money, story and
## endings are the same in both; only the scenes a destination opens differ.

const HQ_SCENE: String = "res://scenes/immersive/immersive_hq.tscn"
const DAY16_SCENE: String = "res://scenes/immersive/immersive_day16.tscn"
const SELECT_SCENE: String = "res://scenes/immersive/mode_select.tscn"
const COOP_OFFICE: String = "res://scenes/office/coop_office.tscn"

static var mode: String = "classic"


static func immersive() -> bool:
	return mode == "immersive"


static func choose(new_mode: String) -> void:
	mode = "immersive" if new_mode == "immersive" else "classic"


## [scene, params] that should really open when the game asks for `path`.
static func route(path: String, params: Dictionary) -> Array:
	if not immersive():
		# Going to Day 16 the Classic way settles the unfinished clock-out.
		if path == GameManager.DAY16_SCENE and not bool(params.get("boss_replay", false)) and not GameManager.campaign.is_empty() and int(GameManager.story_flag("lockout_pending")) == 1:
			GameManager.set_story_flag("lockout_pending", 0)
		return [path, params]
	match path:
		GameManager.MENU_SCENE:
			return [HQ_SCENE, _with(params, "act", "menu")]
		GameManager.OFFICE_SCENE:
			return [HQ_SCENE, _with(params, "act", "day")]
		COOP_OFFICE:
			return [HQ_SCENE, _with(params, "act", "coop")]
		GameManager.DAY16_SCENE:
			if bool(params.get("boss_replay", false)):
				return [DAY16_SCENE, params]
			# After the Day 15 collapse the player still has to try to go home.
			if bool(params.get("awaken", false)) and not bool(params.get("from_lockout", false)):
				GameManager.set_story_flag("lockout_pending", 1)
				GameManager.persist()
			if int(GameManager.story_flag("lockout_pending")) == 1:
				return [HQ_SCENE, _with(params, "act", "lockout")]
			return [DAY16_SCENE, params]
	return [path, params]


static func _with(params: Dictionary, key: String, value: Variant) -> Dictionary:
	var result: Dictionary = params.duplicate()
	result[key] = value
	return result
