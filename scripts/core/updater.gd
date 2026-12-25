extends Node
## Opt-in updates from the game's GitHub releases. Off until the player turns it
## on: whoever controls that GitHub page can then run code on this PC.
##
## Nothing in the game's folder is overwritten. A newer .pck is kept in
## user://updates and the game restarts into it, so turning this off goes back
## to the version that was installed.

signal changed

const WARNING: String = "yo it checks github for any updates, but if i turn evil it could turn evil, so if you dont want a chance of evil on yo pc dont enable"
const ASSET: String = "WinySimulator.pck"
const LAUNCHED_ARG: String = "--winy-updated"
const HEADERS: PackedStringArray = ["User-Agent: WinySimulator-updater", "Accept: application/vnd.github+json"]

var folder: String = "user://updates"
## Plain words for the menu: what the last check found.
var status: String = ""
## The downloaded version waiting for a restart, or "".
var ready_version: String = ""
var busy: bool = false

var _api: String = "https://api.github.com"
var _downloads: String = "https://github.com"


## True once this copy has handed over to a downloaded one and is closing.
var leaving: bool = false


func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.has("--testmode"):
		folder = "user://test_updates"
		# Lets the tests stand in for GitHub with a server on this PC.
		for arg: String in args:
			if arg.begins_with("--update-server=http://127.0.0.1:"):
				_api = arg.get_slice("=", 1)
				_downloads = _api
	if not supported():
		return
	if not args.has(LAUNCHED_ARG):
		if _start_downloaded():
			return
	if enabled():
		check.call_deferred()


## Only the packaged Windows game can restart into a downloaded copy.
func supported() -> bool:
	return OS.has_feature("windows") and FileAccess.file_exists(OS.get_executable_path().get_basename() + ".pck")


func repo() -> String:
	return str(ProjectSettings.get_setting("application/config/update_repo", ""))


func current_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0"))


func enabled() -> bool:
	return SettingsManager.flag("auto_update")


func set_enabled(value: bool) -> void:
	SettingsManager.set_value("auto_update", value)
	if not value:
		status = "Off. The game will start as the version in its folder."
		ready_version = ""
	elif not supported():
		status = "Only the downloaded Windows game can update itself."
	else:
		check()
	changed.emit()


## Called once the game has really started, so a broken download is not retried.
func booted_ok() -> void:
	var state: Dictionary = _load_state()
	if bool(state.get("trying", false)):
		state["trying"] = false
		_save_state(state)


static func newer(a: String, b: String) -> bool:
	var left: PackedStringArray = a.trim_prefix("v").split(".")
	var right: PackedStringArray = b.trim_prefix("v").split(".")
	for i: int in maxi(left.size(), right.size()):
		var x: int = left[i].to_int() if i < left.size() else 0
		var y: int = right[i].to_int() if i < right.size() else 0
		if x != y:
			return x > y
	return false


## The release's game file, or {} if the answer is not one this game trusts.
func pick_asset(release: Variant) -> Dictionary:
	if not release is Dictionary:
		return {}
	var version: String = str((release as Dictionary).get("tag_name", "")).trim_prefix("v")
	if not version.is_valid_filename() or version.is_empty():
		return {}
	for asset: Variant in (release as Dictionary).get("assets", []):
		if not asset is Dictionary or str(asset.get("name", "")) != ASSET:
			continue
		var url: String = str(asset.get("browser_download_url", ""))
		var digest: String = str(asset.get("digest", ""))
		if url.begins_with("%s/%s/releases/download/" % [_downloads, repo()]) and digest.begins_with("sha256:"):
			return {"version": version, "url": url, "sha256": digest.trim_prefix("sha256:").to_lower()}
	return {}


func check() -> void:
	if busy or not enabled() or not supported():
		return
	if repo().is_empty():
		_say("No GitHub page is set up for this copy yet.")
		return
	busy = true
	_say("Checking GitHub...")
	var answer: Array = await _fetch("%s/repos/%s/releases/latest" % [_api, repo()], "")
	var found: Dictionary = {}
	if answer[0] == 200:
		found = pick_asset(JSON.parse_string((answer[1] as PackedByteArray).get_string_from_utf8()))
	if found.is_empty():
		busy = false
		_say("Could not check for updates.")
		return
	var state: Dictionary = _load_state()
	if not newer(found["version"], current_version()) or str(state.get("bad", "")) == str(found["version"]):
		busy = false
		_say("You have the newest version (%s)." % current_version())
		return
	if str(state.get("version", "")) != str(found["version"]) or not _intact(state):
		_say("Downloading version %s..." % found["version"])
		DirAccess.make_dir_recursive_absolute(folder)
		var part: String = folder + "/download.part"
		var result: Array = await _fetch(str(found["url"]), part)
		if result[0] != 200 or not enabled() or FileAccess.get_sha256(part) != str(found["sha256"]):
			DirAccess.remove_absolute(part)
			busy = false
			_say("The download did not arrive intact. It will be tried again.")
			return
		var file: String = "WinySimulator-%s.pck" % found["version"]
		if str(state.get("file", "")) != file and not str(state.get("file", "")).is_empty():
			DirAccess.remove_absolute(folder + "/" + str(state["file"]).get_file())
		DirAccess.remove_absolute(folder + "/" + file)
		DirAccess.rename_absolute(part, folder + "/" + file)
		_save_state({"version": found["version"], "file": file, "sha256": found["sha256"], "trying": false})
	busy = false
	ready_version = str(found["version"])
	_say("Version %s is ready. Restart to play it." % ready_version)


func restart() -> void:
	if ready_version.is_empty():
		return
	SaveManager.save_game()
	_start_downloaded()


## Starts the downloaded copy and closes this one. False if there is none to run.
func _start_downloaded() -> bool:
	if not enabled():
		return false
	var state: Dictionary = _load_state()
	var version: String = str(state.get("version", ""))
	if version.is_empty() or not newer(version, current_version()):
		return false
	# Still marked from last time means it never got as far as starting.
	if bool(state.get("trying", false)):
		_save_state({"bad": version})
		return false
	if not _intact(state):
		_save_state({})
		return false
	state["trying"] = true
	_save_state(state)
	var args: PackedStringArray = ["--main-pack", ProjectSettings.globalize_path(folder + "/" + str(state["file"]).get_file()), "--"]
	for arg: String in OS.get_cmdline_user_args():
		if arg != LAUNCHED_ARG:
			args.append(arg)
	args.append(LAUNCHED_ARG)
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		args.insert(0, "forward_plus")
		args.insert(0, "--rendering-method")
	if DisplayServer.get_name() == "headless":
		args.insert(0, "--headless")
	if OS.create_process(OS.get_executable_path(), args) <= 0:
		state["trying"] = false
		_save_state(state)
		return false
	leaving = true
	get_tree().quit.call_deferred()
	return true


func _intact(state: Dictionary) -> bool:
	var path: String = folder + "/" + str(state.get("file", "")).get_file()
	return FileAccess.file_exists(path) and FileAccess.get_sha256(path) == str(state.get("sha256", ""))


## [status code, body]. With `into` set the body goes to that file instead.
func _fetch(url: String, into: String) -> Array:
	var request: HTTPRequest = HTTPRequest.new()
	request.process_mode = Node.PROCESS_MODE_ALWAYS
	request.timeout = 600.0 if not into.is_empty() else 20.0
	request.download_file = into
	request.body_size_limit = 256 * 1024 * 1024
	add_child(request)
	if request.request(url, HEADERS) != OK:
		request.queue_free()
		return [0, PackedByteArray()]
	var done: Array = await request.request_completed
	request.queue_free()
	return [int(done[1]) if int(done[0]) == HTTPRequest.RESULT_SUCCESS else 0, done[3]]


func _say(text: String) -> void:
	status = text
	changed.emit()


func _load_state() -> Dictionary:
	if not FileAccess.file_exists(folder + "/update.json"):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder + "/update.json"))
	return parsed if parsed is Dictionary else {}


func _save_state(state: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var file: FileAccess = FileAccess.open(folder + "/update.json", FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(state))
