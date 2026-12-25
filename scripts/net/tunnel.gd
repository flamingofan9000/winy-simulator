class_name CloudflareTunnel
extends Node
## Runs an already installed cloudflared as a Quick Tunnel to the game's own
## WebSocket port, reads the address from its log, and shuts it down with us.
## Only the game server on 127.0.0.1 is ever exposed.

signal url_ready(url: String)
signal failed(detail: String)

const START_TIMEOUT: float = 45.0

var url: String = ""
var pid: int = -1

var _log_path: String = "user://tunnel.log"
var _pid_path: String = "user://tunnel.pid"
var _wait: float = 0.0
var _poll: float = 0.0


func use_folder(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	_log_path = folder.path_join("tunnel.log")
	_pid_path = folder.path_join("tunnel.pid")


## The first cloudflared found, or "". Never downloads anything.
static func find_executable(chosen: String = "") -> String:
	if not chosen.is_empty():
		return chosen if FileAccess.file_exists(chosen) else ""
	var places: PackedStringArray = []
	for folder: String in OS.get_environment("PATH").split(";" if OS.get_name() == "Windows" else ":", false):
		places.append(folder)
	for variable: String in ["ProgramFiles", "ProgramFiles(x86)"]:
		places.append(OS.get_environment(variable).path_join("cloudflared"))
	places.append(OS.get_environment("LOCALAPPDATA").path_join("Microsoft/WinGet/Links"))
	for folder: String in places:
		for name: String in ["cloudflared.exe", "cloudflared"]:
			var path: String = folder.path_join(name)
			if not folder.is_empty() and FileAccess.file_exists(path):
				return path
	return ""


## Quick Tunnels refuse to start while a named-tunnel config file exists.
static func blocking_config() -> String:
	var home: String = OS.get_environment("USERPROFILE")
	if home.is_empty():
		home = OS.get_environment("HOME")
	for name: String in ["config.yaml", "config.yml"]:
		var path: String = home.path_join(".cloudflared").path_join(name)
		if FileAccess.file_exists(path):
			return path
	return ""


static func parse_url(log_text: String) -> String:
	var pattern: RegEx = RegEx.create_from_string("https://([a-z0-9-]+)\\.trycloudflare\\.com")
	for found: RegExMatch in pattern.search_all(log_text):
		# api.trycloudflare.com only shows up in error messages.
		if found.get_string(1) != "api":
			return found.get_string(0)
	return ""


static func arguments(port: int, log_file: String) -> PackedStringArray:
	return PackedStringArray(["tunnel", "--no-autoupdate", "--url", "http://127.0.0.1:%d" % port, "--logfile", log_file])


func is_running() -> bool:
	return pid > 0 and OS.is_process_running(pid)


## `prefix` lets tests stand in a fake executable for cloudflared.
func start(executable: String, port: int, prefix: PackedStringArray = PackedStringArray()) -> bool:
	stop()
	close_stale()
	url = ""
	DirAccess.remove_absolute(_log_path)
	var args: PackedStringArray = prefix.duplicate()
	args.append_array(arguments(port, ProjectSettings.globalize_path(_log_path)))
	pid = OS.create_process(executable, args)
	if pid <= 0:
		failed.emit("cloudflared could not be started from %s." % executable)
		return false
	var file: FileAccess = FileAccess.open(_pid_path, FileAccess.WRITE)
	if file != null:
		file.store_string("%d\n%s" % [pid, executable.get_file()])
	_wait = 0.0
	return true


func stop() -> void:
	if pid > 0:
		if OS.is_process_running(pid):
			OS.kill(pid)
		pid = -1
		DirAccess.remove_absolute(_pid_path)
	url = ""


## Ends a tunnel left behind by a crash, only if that process id is still that program.
func close_stale() -> void:
	if not FileAccess.file_exists(_pid_path) or OS.get_name() != "Windows":
		return
	var lines: PackedStringArray = FileAccess.get_file_as_string(_pid_path).split("\n")
	DirAccess.remove_absolute(_pid_path)
	if lines.size() < 2 or not lines[0].is_valid_int() or not lines[1].to_lower().contains("cloudflared"):
		return
	var output: Array = []
	OS.execute("tasklist", ["/FI", "PID eq %s" % lines[0], "/FO", "CSV", "/NH"], output)
	if not output.is_empty() and str(output[0]).to_lower().contains("\"%s\"" % lines[1].to_lower()):
		OS.kill(lines[0].to_int())


func _log_tail() -> String:
	var text: String = FileAccess.get_file_as_string(_log_path)
	return text.right(400)


func _process(delta: float) -> void:
	if pid <= 0:
		return
	_poll -= delta
	_wait += delta
	if _poll > 0.0:
		return
	_poll = 0.4
	if not OS.is_process_running(pid):
		var tail: String = _log_tail()
		pid = -1
		url = ""
		DirAccess.remove_absolute(_pid_path)
		failed.emit("The tunnel program stopped unexpectedly.\n%s" % tail)
		return
	if url.is_empty():
		url = parse_url(FileAccess.get_file_as_string(_log_path))
		if not url.is_empty():
			url_ready.emit(url)
		elif _wait > START_TIMEOUT:
			var detail: String = _log_tail()
			stop()
			failed.emit("No tunnel address after %d seconds. Check the internet connection.\n%s" % [int(START_TIMEOUT), detail])


func _exit_tree() -> void:
	stop()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		stop()
