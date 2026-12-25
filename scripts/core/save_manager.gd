extends Node
## Versioned persistence with checksum validation, backup and migration.
## Progression is never deleted: damaged files are set aside, and starting a
## new game archives the old one first.

const CURRENT_VERSION: int = 3

var save_path: String = "user://winy_save.json"
var backup_path: String = "user://winy_save.bak"
var data: Dictionary = {}
var load_warning: String = ""


func _ready() -> void:
	if "--testmode" in OS.get_cmdline_user_args():
		var suffix: String = ""
		for argument: String in OS.get_cmdline_user_args():
			if argument.begins_with("--netprofile="):
				suffix = "_" + argument.trim_prefix("--netprofile=").validate_filename()
		use_path("user://test_winy_save%s.json" % suffix)
	load_game()


func use_path(path: String) -> void:
	save_path = path
	backup_path = path.get_basename() + ".bak"


static func default_profile() -> Dictionary:
	return {
		"endings": [], "day16_complete": false, "day16_reached": false,
		"rare_events": [], "furthest_day": 1, "boss_wins": 0,
	}


static func default_data() -> Dictionary:
	return {"version": CURRENT_VERSION, "settings": {}, "profile": default_profile(), "campaign": {}}


func load_game() -> void:
	load_warning = ""
	var main: Dictionary = read_valid(save_path)
	if not main.is_empty():
		data = sanitize(migrate(main))
		return
	var main_exists: bool = FileAccess.file_exists(save_path)
	if main_exists:
		_quarantine(save_path)
	var backup: Dictionary = read_valid(backup_path)
	if not backup.is_empty():
		data = sanitize(migrate(backup))
		load_warning = "Your save file was damaged, so the previous backup was restored."
		save_game()
		return
	if FileAccess.file_exists(backup_path):
		_quarantine(backup_path)
	if main_exists:
		load_warning = "Your save file could not be read. A copy was kept and a new profile started."
	data = default_data()


func save_game() -> bool:
	data["version"] = CURRENT_VERSION
	var payload: String = JSON.stringify(data)
	var wrapper: Dictionary = {"version": CURRENT_VERSION, "checksum": payload.sha256_text(), "payload": payload}
	var temp_path: String = save_path + ".tmp"
	var file: FileAccess = FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		push_warning("Could not write save: %s" % error_string(FileAccess.get_open_error()))
		return false
	file.store_string(JSON.stringify(wrapper))
	file.close()
	if read_valid(temp_path).is_empty():
		return false
	# Only a valid previous save may replace the backup.
	if not read_valid(save_path).is_empty():
		DirAccess.copy_absolute(save_path, backup_path)
	return DirAccess.rename_absolute(temp_path, save_path) == OK


## Returns the parsed save contents, or {} when missing, truncated or tampered.
func read_valid(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parser: JSON = JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK or not (parser.data is Dictionary):
		return {}
	var raw: Dictionary = parser.data
	# The first format carried no version number, only the run itself.
	if not raw.has("version"):
		return raw if raw.has("day") else {}
	var version: int = int(raw["version"])
	if version < 3:
		return raw
	if not raw.has("payload") or not raw.has("checksum"):
		return {}
	var payload: String = str(raw["payload"])
	if payload.sha256_text() != str(raw["checksum"]):
		return {}
	var inner: JSON = JSON.new()
	if inner.parse(payload) != OK or not (inner.data is Dictionary):
		return {}
	var result: Dictionary = inner.data
	result["version"] = version
	return result


func migrate(source: Dictionary) -> Dictionary:
	var result: Dictionary = source.duplicate(true)
	var version: int = int(result.get("version", 1))
	if version == 1:
		# v1 was a flat campaign record that called money "cash".
		var campaign: Dictionary = {}
		if result.has("day"):
			campaign = {"day": result["day"], "money": result.get("cash", 0), "difficulty": result.get("difficulty", 1)}
		var profile: Dictionary = default_profile()
		profile["endings"] = result.get("endings", [])
		profile["furthest_day"] = result.get("day", 1)
		result = {"version": 2, "profile": profile, "campaign": campaign, "settings": result.get("settings", {})}
		version = 2
	if version == 2:
		# v3 added checksums, rare event tracking and boss statistics.
		if not result.has("settings"):
			result["settings"] = {}
		version = 3
	result["version"] = version
	return result


## Fills missing keys and turns JSON floats back into integers.
func sanitize(source: Dictionary) -> Dictionary:
	var result: Dictionary = _restore_ints(source) as Dictionary
	for key: String in ["settings", "profile", "campaign"]:
		if not (result.get(key) is Dictionary):
			result[key] = {}
	var profile: Dictionary = result["profile"]
	var defaults: Dictionary = default_profile()
	for key: String in defaults:
		if not profile.has(key):
			profile[key] = defaults[key]
	return result


func _restore_ints(value: Variant) -> Variant:
	if value is float:
		var number: float = value
		if number == floorf(number) and absf(number) < 1.0e15:
			return int(number)
		return number
	if value is Dictionary:
		var out: Dictionary = {}
		var source: Dictionary = value
		for key: Variant in source:
			out[key] = _restore_ints(source[key])
		return out
	if value is Array:
		var list: Array = []
		for item: Variant in (value as Array):
			list.append(_restore_ints(item))
		return list
	return value


func _quarantine(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.copy_absolute(path, "%s.damaged-%d" % [path, int(Time.get_unix_time_from_system())])


## Keeps a dated copy of the current save before a new campaign replaces it.
func archive_current() -> void:
	if FileAccess.file_exists(save_path):
		DirAccess.copy_absolute(save_path, "%s.archive-%d" % [save_path.get_basename(), int(Time.get_unix_time_from_system())])
