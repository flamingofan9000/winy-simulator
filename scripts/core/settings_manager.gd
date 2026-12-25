extends Node
## Owns player settings, InputMap bindings, display mode and audio volumes.

signal changed

const DEFAULTS: Dictionary = {
	"display_mode": "windowed", "vsync": true, "max_fps": 0, "render_shrink": 3,
	"master": 0.8, "music": 0.7, "sfx": 0.8, "ambience": 0.7, "dialogue": 0.8,
	"mouse_sensitivity": 1.0, "fov": 75.0, "reduced_flashing": false, "reduced_shake": false,
	"text_speed": 1.0, "subtitles": true, "ui_scale": 1.0, "color_independent": false,
	"difficulty": 1, "wallpaper": 0, "accent": 0, "icon_labels": true,
	"presentation": "ask", "head_bob": true, "view_distance": 90.0,
	"auto_update": false, "graphics": "classic",
}

## action -> [label, binding]. Bindings are "key:<physical keycode>" or "mouse:<button>".
const ACTIONS: Dictionary = {
	"move_forward": ["Move forward", "key:87"], "move_back": ["Move back", "key:83"],
	"move_left": ["Move left", "key:65"], "move_right": ["Move right", "key:68"],
	"sprint": ["Sprint", "key:4194325"], "interact": ["Interact", "key:69"],
	"attack": ["Attack", "mouse:1"], "block": ["Block", "mouse:2"],
	"pause": ["Pause", "key:4194305"],
	"stamp_winy": ["Stamp: Winy", "key:49"], "stamp_riny": ["Stamp: Riny", "key:50"],
	"stamp_staff": ["Stamp: Staff", "key:51"], "stamp_reject": ["Stamp: Reject", "key:52"],
	"directory": ["Directory / next desk item", "key:4194306"], "desk_computer": ["Desk: use computer", "key:70"],
	"desk_break": ["Desk: ON BREAK", "key:66"],
}

const DISPLAY_MODES: Array[String] = ["windowed", "maximized", "borderless", "fullscreen"]
const DIFFICULTY_NAMES: Array[String] = ["Easy", "Normal", "Hard"]


func _ready() -> void:
	apply_all()


func value(key: String) -> Variant:
	var settings: Dictionary = SaveManager.data.get("settings", {})
	return settings.get(key, DEFAULTS.get(key))


func flag(key: String) -> bool:
	return bool(value(key))


func number(key: String) -> float:
	return float(value(key))


func set_value(key: String, new_value: Variant, persist: bool = true) -> void:
	var settings: Dictionary = SaveManager.data["settings"]
	settings[key] = new_value
	match key:
		"master", "music", "sfx", "ambience", "dialogue":
			apply_audio()
		"display_mode", "vsync", "max_fps":
			apply_display()
		"ui_scale":
			apply_theme()
	if persist:
		SaveManager.save_game()
	changed.emit()


func apply_all() -> void:
	apply_audio()
	apply_input()
	apply_display()
	apply_theme.call_deferred()


func apply_audio() -> void:
	var buses: Dictionary = {"master": "Master", "music": "Music", "sfx": "SFX", "ambience": "Ambience", "dialogue": "Dialogue"}
	for key: String in buses:
		var index: int = AudioServer.get_bus_index(str(buses[key]))
		if index < 0:
			continue
		var volume: float = clampf(number(key), 0.0, 1.0)
		AudioServer.set_bus_mute(index, volume <= 0.001)
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(volume, 0.001)))


func apply_display() -> void:
	Engine.max_fps = int(value("max_fps"))
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if flag("vsync") else DisplayServer.VSYNC_DISABLED)
	var mode: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_WINDOWED
	match str(value("display_mode")):
		"maximized":
			mode = DisplayServer.WINDOW_MODE_MAXIMIZED
		"borderless":
			mode = DisplayServer.WINDOW_MODE_FULLSCREEN
		"fullscreen":
			mode = DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)


func apply_theme() -> void:
	get_tree().root.theme = UIKit.build_theme(number("ui_scale"))


func binding(action: String) -> String:
	var binds: Dictionary = value("keybinds") if value("keybinds") is Dictionary else {}
	var entry: Array = ACTIONS[action]
	return str(binds.get(action, entry[1]))


func apply_input() -> void:
	for action: String in ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		InputMap.action_erase_events(action)
		var event: InputEvent = event_from_binding(binding(action))
		if event != null:
			InputMap.action_add_event(action, event)


static func event_from_binding(text: String) -> InputEvent:
	var parts: PackedStringArray = text.split(":")
	if parts.size() != 2:
		return null
	if parts[0] == "key":
		var key: InputEventKey = InputEventKey.new()
		key.physical_keycode = parts[1].to_int() as Key
		return key
	var mouse: InputEventMouseButton = InputEventMouseButton.new()
	mouse.button_index = parts[1].to_int() as MouseButton
	return mouse


static func binding_from_event(event: InputEvent) -> String:
	if event is InputEventKey:
		var key: InputEventKey = event
		return "key:%d" % int(key.physical_keycode if key.physical_keycode != 0 else key.keycode)
	if event is InputEventMouseButton:
		return "mouse:%d" % int((event as InputEventMouseButton).button_index)
	return ""


func binding_label(action: String) -> String:
	var parts: PackedStringArray = binding(action).split(":")
	if parts[0] == "mouse":
		var names: Dictionary = {1: "Left Mouse", 2: "Right Mouse", 3: "Middle Mouse"}
		return str(names.get(parts[1].to_int(), "Mouse %s" % parts[1]))
	return OS.get_keycode_string(parts[1].to_int())


## Rebinds an action; an action already using the same input swaps to the old one.
func rebind(action: String, new_binding: String) -> void:
	var binds: Dictionary = {}
	if value("keybinds") is Dictionary:
		binds = (value("keybinds") as Dictionary).duplicate()
	var old_binding: String = binding(action)
	for other: String in ACTIONS:
		if other != action and binding(other) == new_binding:
			binds[other] = old_binding
	binds[action] = new_binding
	set_value("keybinds", binds)
	apply_input()


func reset_keybinds() -> void:
	set_value("keybinds", {})
	apply_input()
