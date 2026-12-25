class_name Tailscale
extends RefCounted
## Read-only checks of an existing Tailscale install. Nothing here changes it.


static func find_cli() -> String:
	var places: Array[String] = []
	for variable: String in ["ProgramFiles", "ProgramFiles(x86)"]:
		var root: String = OS.get_environment(variable)
		if not root.is_empty():
			places.append(root.path_join("Tailscale/tailscale.exe"))
	places.append_array(["/usr/bin/tailscale", "/usr/local/bin/tailscale"])
	for path: String in places:
		if FileAccess.file_exists(path):
			return path
	return ""


## Turns `tailscale status --json` into just what the lobby needs.
static func parse_status(json_text: String) -> Dictionary:
	var result: Dictionary = {"installed": true, "running": false, "state": "Unknown", "ips": [], "name": ""}
	var parser: JSON = JSON.new()
	if parser.parse(json_text) != OK or not (parser.data is Dictionary):
		return result
	var data: Dictionary = parser.data
	result["state"] = str(data.get("BackendState", "Unknown"))
	result["running"] = result["state"] == "Running"
	var own: Variant = data.get("Self")
	if own is Dictionary:
		var ips: Variant = (own as Dictionary).get("TailscaleIPs")
		if ips is Array:
			result["ips"] = ips
		result["name"] = str((own as Dictionary).get("DNSName", "")).trim_suffix(".")
	return result


## Blocking; call from a thread when a frame hitch matters.
static func query() -> Dictionary:
	var cli: String = find_cli()
	if cli.is_empty():
		return {"installed": false, "running": false, "state": "NotInstalled", "ips": [], "name": ""}
	var output: Array = []
	OS.execute(cli, ["status", "--json"], output, false)
	return parse_status("" if output.is_empty() else str(output[0]))


static func explain(status: Dictionary) -> String:
	if not status["installed"]:
		return "Tailscale is not installed on this PC. Install it from tailscale.com, sign in, then check again."
	match str(status["state"]):
		"Running":
			return "Tailscale is connected."
		"NeedsLogin":
			return "Tailscale is installed but not signed in. Open Tailscale and sign in."
		"Stopped":
			return "Tailscale is installed but turned off. Open Tailscale and choose Connect."
	return "Tailscale is installed but not ready (state: %s). Open the Tailscale app, then check again." % status["state"]
