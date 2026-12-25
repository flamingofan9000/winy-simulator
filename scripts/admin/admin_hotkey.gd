class_name AdminHotkey
extends Node
## Opens MENU when 1, 2, 9 and 3 are hit together: for the host of a shared
## session, and in a solo game in 3D. It reads the keys directly, so it works from
## any screen, including the middle of a chase.

const KEYS: Array = [[KEY_1, KEY_KP_1], [KEY_2, KEY_KP_2], [KEY_9, KEY_KP_9], [KEY_3, KEY_KP_3]]
## "Together": all four inside this many milliseconds.
const WINDOW: int = 450

var menu: AdminMenu

var _down: Array[bool] = [false, false, false, false]
var _pressed: Array[int] = [-10000, -10000, -10000, -10000]


func _init() -> void:
	name = "AdminHotkey"
	process_mode = Node.PROCESS_MODE_ALWAYS


static func allowed() -> bool:
	if Net.active:
		return Net.is_host and Net.game != null
	var scene: Node = (Engine.get_main_loop() as SceneTree).current_scene
	return scene != null and (Presentation.immersive() or str(scene.name).ends_with("Day16"))


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_msec()
	var fresh: bool = false
	for i: int in KEYS.size():
		var held: bool = false
		for key: Key in KEYS[i]:
			held = held or Input.is_physical_key_pressed(key) or Input.is_key_pressed(key)
		if held and not _down[i]:
			_pressed[i] = now
			fresh = true
		_down[i] = held
	if fresh and allowed() and _pressed.all(func(at: int) -> bool: return now - at <= WINDOW):
		_pressed.fill(-10000)
		toggle()


func toggle() -> void:
	if is_instance_valid(menu):
		menu.close()
		menu = null
		return
	if not allowed():
		return
	var scene: Node = get_tree().current_scene
	# 1, 2 and 3 are also stamps; put down whichever that picked up.
	if scene != null:
		for desk: Node in [scene] + scene.find_children("*", "Control", true, false):
			if desk.has_method("select_stamp"):
				desk.call("select_stamp", "")
	menu = AdminMenu.new()
	# Last in the tree, so it hears Esc before anything underneath it.
	get_tree().root.add_child(menu)
