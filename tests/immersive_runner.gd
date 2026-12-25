extends "res://tests/test_runner.gd"
## Tests for Immersive mode: the same campaign, played on foot.
## Run: godot --headless --path . res://tests/immersive_runner.tscn -- --testmode
## One group: add --only=walk (groups: modes, reception, floors, walk, desk,
## break, mirror, campaign, day15, day16, endings).

const GROUPS: Array = ["modes", "reception", "floors", "walk", "desk", "break", "mirror", "campaign", "day15", "day16", "endings", "hunt", "menu", "beautiful"]


func _run() -> void:
	var only: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--only="):
			only = argument.trim_prefix("--only=")
	for suffix: String in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute("user://test_winy_save.json" + suffix)
	SaveManager.data = SaveManager.default_data()
	Presentation.choose("immersive")
	for name: String in GROUPS:
		if only.is_empty() or name in only.split(","):
			group = name
			var before: int = failures.size()
			catcher.errors.clear()
			Presentation.choose("immersive")
			await call("test_" + name)
			Engine.time_scale = 1.0
			await _close()
			var seen: Array[String] = []
			for error: String in catcher.errors:
				if not seen.has(error):
					seen.append(error)
			for error: String in seen:
				check(false, "engine error: " + error)
			print("[%s] %s" % [name, "ok" if failures.size() == before else "FAILED"])
	print("RESULT passed=%d failed=%d" % [passed, failures.size()])
	for line: String in failures:
		print("  FAIL ", line)
	AudioManager.stop_all()
	await _frames(3)
	get_tree().quit(0 if failures.is_empty() else 1)


## The Forward+ look. Headless draws nothing, but everything it builds is there.
func test_beautiful() -> void:
	var was: String = str(SettingsManager.value("graphics"))
	SettingsManager.set_value("graphics", "insane")
	check(Graphics.level_wanted() == "insane" and Graphics.needs_restart(), "choosing a look asks for a restart")
	var forward: PackedStringArray = Graphics.restart_args(true)
	var at: int = forward.find("--rendering-method")
	check(at >= 0 and forward[at + 1] == "forward_plus" and at < forward.find("--"), "the restart switches renderer")
	check(not Graphics.restart_args(false).has("forward_plus"), "Classic restarts without it")
	var panel: SettingsPanel = SettingsPanel.new()
	add_child(panel)
	var choice: OptionButton = panel.find_child("graphics", true, false)
	check(choice != null and choice.item_count == 3 and choice.selected == 2, "Settings offers all three looks")
	panel.queue_free()

	Graphics._start("insane")
	_fresh_campaign(1, 6)
	var hq: Node = await _hq("day")
	await _frames(3)
	check(not hq.floor_map.find_children("*", "DirectionalLight3D", true, false).is_empty(), "the sun is up outside")
	hq.load_floor("G")
	await _frames(3)
	check(hq.floor_map.find_children("*", "OmniLight3D", false, false).size() > 5, "the ceiling lamps are lit")
	var lit: int = 0
	for material: ShaderMaterial in hq.floor_map._materials:
		if material.shader == Graphics.painter.LIT_SURFACE:
			lit += 1
	check(lit > 0 and lit == hq.floor_map._materials.size(), "walls and floors take light")
	check(hq.floor_map.environment.ssr_enabled and hq.floor_map.environment.sdfgi_enabled, "everything is on at the top level")
	hq.quick_start()
	await _frames(5)
	var desk: Node = hq.booth._root
	check(desk.find_children("*", "SpotLight3D", false, false).size() == 1, "the desk has its lamp")

	await _close()
	Graphics.painter.queue_free()
	Graphics.painter = null
	Graphics.active = "classic"
	SettingsManager.set_value("graphics", was)


# ---------------------------------------------------------------- helpers

func _hq(act: String) -> Node:
	var hq: Node = await _open(Presentation.HQ_SCENE, {"act": act})
	hq.pace = 0.05
	await _physics(3)
	return hq


func _arrive_hq() -> Node:
	var hq: Node = await _arrive("immersive_hq.gd", 20.0)
	if hq != null:
		hq.pace = 0.05
		await _physics(3)
	return hq


func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Steers the real body in a straight line, with collisions.
func _steer(hq: Node, goal: Vector3, limit: float = 8.0, close: float = 0.4) -> bool:
	var spent: float = 0.0
	while _flat_distance(hq.player.global_position, goal) > close and spent < limit:
		var to: Vector3 = goal - hq.player.global_position
		hq.player.autopilot = Vector3(to.x, 0, to.z).normalized()
		await get_tree().physics_frame
		spent += 1.0 / Engine.physics_ticks_per_second
	hq.player.autopilot = Vector3.ZERO
	return _flat_distance(hq.player.global_position, goal) <= close


## Walks there the way a person would: along open floor, through doors.
func _walk(hq: Node, goal: Vector3) -> bool:
	var map: HQFloor = hq.floor_map
	var path: PackedVector3Array = map.route(hq.player.global_position, goal)
	if path.is_empty():
		return false
	for i: int in path.size():
		if not await _steer(hq, path[i], 6.0, 0.45 if i < path.size() - 1 else 0.3):
			return false
	return true


## The nearest open square from which a spot is in reach and can be walked to.
func _approach(hq: Node, spot: Dictionary, from: Vector3) -> Variant:
	var map: HQFloor = hq.floor_map
	var at: Vector3 = spot["position"]
	var reach: float = float(spot["radius"]) * 0.9
	var step: float = 0.3
	while step <= reach:
		for turn: int in 24:
			var point: Vector3 = Vector3(at.x, 0, at.z) + Vector3(step, 0, 0).rotated(Vector3.UP, turn * TAU / 24.0)
			if map.walkable(point) and not map.route(from, point).is_empty():
				return point
		step += 0.3
	return null


func _look_at(hq: Node, point: Vector3) -> void:
	hq.player.face(point)
	var eye: Vector3 = hq.player.camera.global_position
	var flat: float = _flat_distance(eye, point)
	hq.player.camera.rotation.x = atan2(point.y - eye.y, maxf(0.01, flat))


## Walks up to a spot, looks at it and presses interact.
func _go_use(hq: Node, id: String) -> bool:
	var spot: Dictionary = hq.spot(id)
	if not check(not spot.is_empty(), "spot %s exists on floor %s" % [id, hq.floor_id]):
		return false
	var point: Variant = _approach(hq, spot, hq.player.global_position)
	if not check(point != null, "spot %s can be reached" % id):
		return false
	if not check(await _walk(hq, point), "the player can walk to %s (stuck at %s)" % [id, str(hq.player.global_position)]):
		return false
	_look_at(hq, spot["position"])
	await _frames(2)
	if not check(str(hq.focused.get("id", "")) == id, "looking at %s offers it (offered %s)" % [id, str(hq.focused.get("id", "nothing"))]):
		return false
	hq.use(hq.focused)
	await _frames(2)
	return true


func _dismiss(hq: Node) -> void:
	if hq.modal != null:
		var last: Array = hq.modal.find_children("Choice*", "Button", true, false)
		(last[-1] as Button).pressed.emit()
	hq.close_panel()
	if hq.panel_open():
		hq.menu_panels.close_overlay()
	await _frames(3)


## Calls the elevator, steps in, presses a floor and steps out again.
func _ride(hq: Node, to: String) -> bool:
	var lobby: Vector3 = Vector3(Elevator.DOOR_X - 1.5, 0, Elevator.Z0 + 1.5)
	var inside: Vector3 = Vector3(Elevator.DOOR_X + 1.6, 0, Elevator.Z0 + 1.5)
	var from: String = hq.floor_id
	if not hq.in_car():
		if not check(await _walk(hq, lobby), "the player can walk to the elevator on %s" % from):
			return false
		var call_spot: Dictionary = hq.spot("call")
		_look_at(hq, call_spot["position"])
		await _frames(2)
		hq.use(call_spot)
		if not check(await _until(func() -> bool: return hq.elevator.door_open > 0.9, 30.0), "the doors open on %s" % from):
			return false
		if not check(await _steer(hq, inside), "the player can step into the car"):
			return false
	var button: Dictionary = hq.spot("lift_" + to)
	if not check(not button.is_empty(), "there is a button for %s" % to):
		return false
	_look_at(hq, button["position"])
	await _frames(2)
	check(str(hq.focused.get("id", "")) == "lift_" + to, "the %s button can be aimed at (offered %s)" % [to, str(hq.focused.get("id", ""))])
	hq.use(button)
	if to == "6":
		return true
	if not check(await _until(func() -> bool: return hq.floor_id == to and hq.elevator.door_open > 0.9, 60.0), "the elevator takes the player from %s to %s" % [from, to]):
		return false
	check(await _steer(hq, lobby), "the player can get out on %s (at %s)" % [to, str(hq.player.global_position)])
	return true


# ---------------------------------------------------------------- mode selection

func test_modes() -> void:
	Presentation.choose("classic")
	check(Presentation.route(GameManager.OFFICE_SCENE, {})[0] == GameManager.OFFICE_SCENE, "classic keeps the flat office")
	check(Presentation.route(GameManager.MENU_SCENE, {})[0] == GameManager.MENU_SCENE, "classic keeps the flat menu")
	Presentation.choose("immersive")
	check(Presentation.route(GameManager.OFFICE_SCENE, {})[0] == Presentation.HQ_SCENE, "immersive walks to work")
	check(Presentation.route(GameManager.MENU_SCENE, {})[1]["act"] == "menu", "immersive menu is the reception")
	SettingsManager.set_value("presentation", "ask", false)
	for card: String in ["Classic", "Immersive"]:
		SaveManager.data = SaveManager.default_data()
		var select: Node = await _open(Presentation.SELECT_SCENE, {"force": true})
		if not check(select.find_child(card, true, false) != null, "mode selection offers %s" % card):
			continue
		await _hits(select, card)
		_press(select, card)
		check(Presentation.mode == card.to_lower(), "choosing %s sets the mode" % card)
		var next: Node = await _arrive("immersive_hq.gd" if card == "Immersive" else "main_menu.gd")
		check(next != null, "%s opens its menu" % card)
	SettingsManager.set_value("presentation", "ask", false)


# ---------------------------------------------------------------- reception menu

func test_reception() -> void:
	SaveManager.data = SaveManager.default_data()
	GameManager.campaign = {}
	var hq: Node = await _hq("menu")
	check(hq.floor_id == "G", "the menu is in reception")
	for id: String in ["front_door", "reception_desk", "register", "network", "settings", "gallery", "training", "museum_case"]:
		check(not hq.spot(id).is_empty(), "reception has %s" % id)
	for id: String in ["settings", "gallery", "museum_case"]:
		await _go_use(hq, id)
		check(hq.panel_open(), "%s opens its window" % id)
		await _dismiss(hq)
		check(not hq.panel_open() and hq.player.active, "%s closes and hands back the controls" % id)
	for id: String in ["training", "register", "front_door"]:
		await _go_use(hq, id)
		check(hq.modal != null, "%s shows a card" % id)
		await _dismiss(hq)
		check(hq.modal == null and hq.player.active, "%s can be dismissed" % id)

	# Outside and back again from the main menu.
	await _go_use(hq, "front_door")
	_press(hq.modal, "Choice0")
	await _frames(3)
	check(hq.floor_id == "EXT" and hq.player.active, "the front entrance leads outside from the menu")
	var door: Vector3 = hq.spot("front_door")["position"]
	check(await _steer(hq, Vector3(door.x, 0, door.z + 1.4), 20.0), "the player can walk back to the entrance")
	_look_at(hq, door)
	await _frames(2)
	hq.use(hq.focused)
	await _frames(3)
	check(hq.floor_id == "G" and hq.modal == null, "and straight back into reception")

	hq.open_directory()
	await _frames(3)
	check(hq.panel != null and hq.panel.name == "Directory", "the directory opens")
	for name: String in ["NewGame", "Slots", "DaySelect", "Multiplayer", "Gallery", "Credits", "Classic", "Quit", "Settings"]:
		check(hq.panel.find_child(name, true, false) != null, "the directory lists %s" % name)
	check(get_tree().root.gui_get_focus_owner() is Button, "the directory can be used from the keyboard")
	hq.close_panel()

	await _go_use(hq, "network")
	check(await _arrive("multiplayer_menu.gd") != null, "the networking terminal opens multiplayer")
	hq = await _hq("menu")

	# A new campaign, started at the desk.
	await _go_use(hq, "reception_desk")
	check(hq.modal != null, "reception offers work")
	_press(hq.modal, "Choice0")
	await _frames(3)
	check(hq.panel_open(), "a new campaign asks for a difficulty")
	_press(hq.menu_panels, "Choice1")
	hq = await _arrive_hq()
	if not check(hq != null and hq.act == "day", "the first day starts outside"):
		return
	check(hq.floor_id == "EXT" and GameManager.day() == 1, "day one begins at the front of the building")
	check(not hq.clocked_in(), "not yet clocked in")

	# Settings reach the 3D camera.
	SettingsManager.set_value("fov", 90.0)
	SettingsManager.set_value("view_distance", 40.0)
	await _frames(2)
	check(is_equal_approx(hq.player.camera.fov, 90.0) and is_equal_approx(hq.player.camera.far, 40.0), "field of view and view distance apply")
	SettingsManager.set_value("fov", SettingsManager.DEFAULTS["fov"])
	SettingsManager.set_value("view_distance", SettingsManager.DEFAULTS["view_distance"])
	hq.pause_menu.open()
	check(get_tree().paused, "the pause menu pauses the building")
	hq.pause_menu.close()


# ---------------------------------------------------------------- every floor

func test_floors() -> void:
	_fresh_campaign(1, 2)
	Engine.time_scale = 3.0
	var hq: Node = await _hq("day")
	var lobby: Vector3 = Vector3(Elevator.DOOR_X - 1.5, 0, Elevator.Z0 + 1.5)
	for id: String in FloorData.ORDER:
		hq.load_floor(id)
		await _physics(2)
		var map: HQFloor = hq.floor_map
		check(map.walkable(lobby), "floor %s has an elevator lobby" % id)
		check(map.spots.size() > 1, "floor %s has things to do" % id)
		for spot: Dictionary in map.spots:
			check(_approach(hq, spot, lobby) != null, "floor %s: %s is reachable from the elevator" % [id, spot["id"]])
		for spot: Dictionary in map.spots.duplicate():
			if str(spot["kind"]) in ["network", "front_door", "call", "desk", "clock"]:
				continue
			hq.use(spot)
			await _frames(1)
			await _dismiss(hq)
			hq.stand_up()
		for room: String in map.rooms:
			if room == "Elevator":
				continue
			check(not map.route(lobby, map.room_spot(room, 3)).is_empty(), "floor %s: %s can be walked to" % [id, room])
	# The same floors at their worst.
	for day: int in [9, 13, 15]:
		GameManager.campaign["day"] = day
		hq.mood = DayMood.for_day(day)
		for id: String in FloorData.ORDER:
			hq.load_floor(id)
			await _physics(1)
			var map: HQFloor = hq.floor_map
			for spot: Dictionary in map.spots:
				if not str(spot["id"]).begins_with("talk_"):
					check(_approach(hq, spot, lobby) != null, "day %d floor %s: %s is still reachable" % [day, id, spot["id"]])
	hq.load_floor("EXT")
	check(not hq.spot("front_door").is_empty(), "the exterior has the front door")
	await _frames(2)


# ---------------------------------------------------------------- walking

func test_walk() -> void:
	_fresh_campaign(1, 2)
	Engine.time_scale = 3.0
	var hq: Node = await _hq("day")
	check(hq.floor_id == "EXT", "the day starts outside")
	var door: Dictionary = hq.spot("front_door")
	var at: Vector3 = door["position"]
	check(await _steer(hq, Vector3(at.x, 0, at.z + 1.4), 20.0), "the player can walk to the entrance")
	_look_at(hq, at)
	await _frames(2)
	check(str(hq.focused.get("id", "")) == "front_door", "the entrance can be used")
	hq.use(hq.focused)
	await _frames(3)
	check(hq.floor_id == "G", "the entrance leads into reception")

	# Sitting down is refused until clocked in.
	check(not hq.can_sit().is_empty(), "no shift before clocking in")
	await _go_use(hq, "clock")
	check(hq.clocked_in(), "clocking in at reception")
	var money: int = GameManager.money()
	for id: String in FloorData.ORDER:
		if id != hq.floor_id and not await _ride(hq, id):
			return
	await _ride(hq, "G")
	await _ride(hq, "1")
	check(GameManager.money() == money, "walking around costs nothing")
	if not await _go_use(hq, "desk"):
		return
	check(hq.booth != null and hq.booth.seated and hq.office != null, "sitting at the desk opens the shift")

	# The elevator never keeps anyone: waiting inside a shut car opens it.
	_press(hq.office.modal, "Choice0")
	hq.office.end_tutorial()
	check(await _until(func() -> bool: return not hq.office.busy, 10.0), "the first visitor arrives")
	hq.booth.request_break()
	check(hq.booth.on_break, "stepping away from the desk")
	hq.load_floor("G")
	hq.elevator.park("G")
	hq.player.global_position = Vector3(Elevator.DOOR_X + 1.6, 0, Elevator.Z0 + 1.5)
	check(await _until(func() -> bool: return hq.elevator.door_open > 0.9, 20.0), "a shut car opens for whoever is inside")
	# Doors do not close on somebody standing in them.
	hq.player.global_position = Vector3(Elevator.DOOR_X, 0, Elevator.Z0 + 1.5)
	await _seconds(6.0)
	check(hq.elevator.door_open > 0.9, "the doors wait for the doorway to clear")


# ---------------------------------------------------------------- the desk

func test_desk() -> void:
	_fresh_campaign(1, 8)
	var hq: Node = await _hq("day")
	hq.quick_start()
	await _frames(3)
	var office: Node = hq.office
	var booth: BoothView = hq.booth
	check(hq.floor_id == "1" and booth.seated, "quick start seats the player")
	_press(office.modal, "Choice0")
	office.pace = 0.02
	office.end_tutorial()
	await _until(func() -> bool: return not office.busy and office.session.current() != null, 10.0)
	await _physics(5)

	# Every object answers the mouse where it is drawn.
	for id: String in booth._order:
		var entry: Dictionary = booth._targets[id]
		if not entry["enabled"]:
			continue
		var screen: Vector2 = hq.player.camera.unproject_position((entry["box"] as AABB).get_center()) / (Vector2(hq.viewport.size) / Vector2(960, 540))
		check(Rect2(0, 0, 960, 540).has_point(screen), "%s is in view from the chair (%s)" % [id, str(screen)])
		check(booth.pick(screen) == id, "%s can be pointed at (got %s)" % [id, booth.pick(screen)])
	var scale: Vector2 = Vector2(hq.viewport.size) / Vector2(960, 540)
	var face: Dictionary = {}
	for region: String in VisitorView.REGIONS:
		var rect: Rect2 = booth._region_rect(region)
		var middle: Vector2 = rect.get_center()
		var world: Vector3 = booth._visitor.global_position + Vector3(0, (32.0 - middle.y) * BoothView.PIXEL, (middle.x - 24.0) * BoothView.PIXEL)
		var screen: Vector2 = hq.player.camera.unproject_position(world) / scale
		if booth.pick(screen) == "visitor:" + region:
			face[region] = screen
	check(face.size() >= 4, "the visitor's features can be pointed at (%s)" % str(face.keys()))

	# A real mouse click on a real object.
	var card_at: Vector2 = hq.player.camera.unproject_position((booth._targets["manual"]["box"] as AABB).get_center()) / scale
	await _click(card_at)
	check(office.papers.window("manual") != null, "clicking the manual opens it")
	office.papers.close_all()

	for id: String in ["card", "scanner", "thumb", "sign", "belongings", "intercom"]:
		if not booth._targets[id]["enabled"]:
			continue
		var before: int = office.papers.get_child_count() + office.desktop.windows.get_child_count()
		var said: String = office.visitor_view._speech.text
		booth.use(id)
		await _frames(3)
		if id == "scanner" or id == "thumb":
			check(booth.computer_open, "%s brings up the reading on the monitor" % id)
			booth.close_computer()
		check(office.papers.get_child_count() + office.desktop.windows.get_child_count() > before or office.visitor_view._speech.text != said, "%s does something" % id)
		office.papers.close_all()
		await _frames(2)
	# Inspecting leans in instead of opening a window.
	var fov: float = hq.player.camera.fov
	booth.use("visitor:eyes")
	await _seconds(0.5)
	var described: Label = booth.find_child("Description", true, false)
	check(booth.zoomed == "eyes" and hq.player.camera.fov < fov - 20.0, "inspecting the eyes zooms in (fov %d)" % int(hq.player.camera.fov))
	check(described.is_visible_in_tree() and described.text == office.describe(office.session.current(), "eyes"), "and says what you see")
	check(office.papers.window("inspect") == null, "no magnifier window")
	var mouth: Vector2 = hq.player.camera.unproject_position(booth._pixel_point(booth._region_rect("tie").get_center())) / scale
	await _click(mouth)
	await _seconds(0.4)
	check(booth.zoomed == "tie", "clicking another feature looks at that instead (%s)" % booth.zoomed)
	await _click(Vector2(60, 200))
	await _seconds(0.4)
	check(booth.zoomed.is_empty() and is_equal_approx(hq.player.camera.fov, fov), "clicking away sits back")
	booth.use("visitor:hair")
	await _seconds(0.4)
	_key(KEY_ESCAPE)
	await _seconds(0.4)
	check(booth.zoomed.is_empty() and not office.pause_menu.visible and not hq.pause_menu.visible, "Esc sits back without pausing")

	# The pointer turns into the stamp in hand.
	office.select_stamp("riny")
	booth.use("visitor:hair")
	await _frames(3)
	check(StampCursor.current == "riny" and booth.zoomed.is_empty(), "picking up a stamp changes the pointer")
	office.select_stamp("riny")
	check(StampCursor.current.is_empty(), "putting it down changes it back")
	check(StampCursor.image("winy", Color.GREEN).get_size() == Vector2i(32, 32), "the pointer is a normal size")

	# The intercom, with the mouse, all the way to a question.
	office.papers.close_all()
	await _frames(2)
	var intercom_at: Vector2 = hq.player.camera.unproject_position((booth._targets["intercom"]["box"] as AABB).get_center()) / scale
	await _click(intercom_at)
	var window: WinyWindow = office.papers.window("intercom")
	if check(window != null, "clicking the intercom opens it"):
		await _frames(2)
		var ask: Button = window.find_children("Ask_*", "Button", true, false)[0]
		var heard: String = office.visitor_view._speech.text
		await _click(ask.get_global_rect().get_center())
		await _frames(3)
		check(office.visitor_view._speech.text != heard, "and a question can be asked with the mouse")
	office.papers.close_all()

	# WinyOS on the monitor, with the mouse.
	office.desktop.windows.close("scanner")
	booth.use("computer")
	await _frames(3)
	check(booth.computer_open, "the computer can be used")
	for app: String in ["database", "calculator"]:
		var icon: Control = office.desktop.find_child(str(WinyDesktop.APPS[app][0]).validate_node_name(), true, false)
		if not check(icon != null, "the %s icon is on the monitor" % app):
			continue
		await _click(booth.screen_point(icon.get_global_rect().get_center()))
		check(office.desktop.windows.window(app) != null, "clicking %s on the monitor opens it" % app)
		if app != "calculator":
			office.desktop.windows.close(app)
			await _frames(2)
	var key: Control = office.desktop.find_child("Key_0", true, false)
	if check(key != null, "the calculator has keys on the monitor"):
		var display: Array = office.desktop.windows.window("calculator").find_children("*", "Label", true, false).map(func(label: Node) -> String: return (label as Label).text)
		await _click(booth.screen_point(key.get_global_rect().get_center()))
		var after: Array = office.desktop.windows.window("calculator").find_children("*", "Label", true, false).map(func(label: Node) -> String: return (label as Label).text)
		check(after != display, "a calculator key on the monitor types (%s to %s)" % [str(display), str(after)])
	for app: String in WinyDesktop.APPS:
		office.desktop.open_app(app)
		await _frames(1)
		check(office.desktop.windows.window(app) != null, "%s runs on the monitor" % app)
		office.desktop.windows.close(app)
	_key(KEY_ESCAPE)
	await _frames(3)
	check(not booth.computer_open and booth.seated and not hq.pause_menu.visible and not office.pause_menu.visible, "Esc leaves the computer and nothing else")
	booth.toggle_power()
	check(not booth.monitor_on, "the power button switches the monitor off")
	booth.use("computer")
	check(booth.monitor_on and booth.computer_open, "using the computer switches it back on")
	booth.close_computer()

	# Keyboard only.
	booth.hovered = ""
	booth.cycle(1)
	check(booth.hovered == "form", "Tab starts at the entry form")
	for i: int in 3:
		booth.cycle(1)
	check(not booth.hovered.is_empty(), "Tab moves round the desk")

	# A verdict by hand: pick up the stamp, press the form.
	await _until(func() -> bool: return not office.busy, 10.0)
	var visitor: Encounter = office.session.current()
	var verdict: String = str(EncounterSolver.solve(visitor, office.session.database)["verdict"])
	if not booth._targets["stamp_" + verdict]["enabled"]:
		verdict = visitor.truth
	booth.use("stamp_" + verdict)
	check(office.selected_stamp == verdict, "the stamp is picked up")
	var checked: int = int(GameManager.campaign["correct"])
	booth.use("form")
	await _until(func() -> bool: return int(GameManager.campaign["correct"]) > checked, 5.0)
	check(int(GameManager.campaign["correct"]) == checked + 1, "pressing the form with it decides the case")


func _click(at: Vector2) -> void:
	var window: Window = get_tree().root
	var where: Vector2 = window.get_final_transform() * at
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = where
	motion.global_position = where
	window.push_input(motion)
	await _frames(1)
	for pressed: bool in [true, false]:
		var button: InputEventMouseButton = InputEventMouseButton.new()
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = pressed
		button.position = where
		button.global_position = where
		window.push_input(button)
		await _frames(1)
	await _frames(1)


func _key(code: int) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = pressed
		get_tree().root.push_input(event)


# ---------------------------------------------------------------- ON BREAK

## The Hollow One, from the chair.
func test_hunt() -> void:
	_fresh_campaign(1, 6)
	var hq: Node = await _hq("day")
	hq.quick_start()
	await _frames(3)
	var office: Node = hq.office
	_press(office.modal, "Choice0")
	office.pace = 0.02
	office.end_tutorial()
	await _until(func() -> bool: return not office.busy and office.session.current() != null, 10.0)
	office.session.queued.append({"id": "hollow"})
	office.session.dismiss()
	office.next_visitor()
	await _physics(5)
	check(hq.booth._targets["stamp_staff"]["enabled"], "the staff stamp is on the 3D desk from day three")
	# Shot at the 3D desk with the mouse: pick the gun up, then click the thing.
	var booth: BoothView = hq.booth
	var scale: Vector2 = Vector2(hq.viewport.size) / Vector2(960, 540)
	await _seconds(0.6)
	check(booth._targets["gun"]["enabled"], "the gun is on the 3D desk for it")
	var gun_at: Vector2 = hq.player.camera.unproject_position((booth._targets["gun"]["box"] as AABB).get_center()) / scale
	await _click(gun_at)
	check(office.selected_stamp == "gun", "clicking it picks it up")
	# Between the eyes and the tie, where no feature is marked.
	var chin: Vector2 = hq.player.camera.unproject_position(booth._pixel_point(Vector2(24, 29))) / scale
	await _click(chin)
	await _frames(3)
	check(office._form_mark.text == "BANG" and int(office.session.report["correct"]) == 1, "clicking anywhere on it shoots")
	await _until(func() -> bool: return (not office.busy and office.session.current() != null) or office.modal != null, 10.0)
	check(office.hunt == null, "and it does not get up")
	office.close_modal()
	office.busy = false
	await _frames(3)
	check(booth._targets["gun"]["enabled"] == (office.session.current() != null), "the gun stays for whoever is next")
	office.session.queued.append({"id": "hollow"})
	office.session.dismiss()
	office.next_visitor()
	await _physics(5)
	hq.booth.use("stamp_winy")
	hq.booth.use("form")
	check(await _until(func() -> bool: return office.hunt != null, 8.0), "stamping it WINY starts the chase in 3D")
	await _frames(5)
	check(not hq.player.active, "the body in the building holds still")
	_press(office.hunt, "HuntButton")
	await _frames(5)
	office.hunt.sim.time = HuntSim.SURVIVE - 0.05
	check(await _until(func() -> bool: return office.hunt == null, 10.0), "and surviving returns to the desk")
	await _frames(3)
	check(hq.booth.seated, "still in the chair")
	# A shared shift can start a chase while its player is away from the desk.
	await _until(func() -> bool: return not office.busy or office.modal != null, 8.0)
	office.close_modal()
	office.busy = false
	hq.booth.request_break()
	await _frames(5)
	check(hq.booth.on_break and hq.player.active, "standing in the lobby")
	office.open_hunt(true)
	await _frames(5)
	check(not hq.player.active, "a chase holds them still there too")
	office.close_hunt()
	await _frames(5)
	check(hq.player.active, "and lets them walk again")


## The four keys, hit together.
func _hit_menu() -> void:
	for down: bool in [true, false]:
		for keycode: Key in [KEY_1, KEY_2, KEY_9, KEY_3]:
			var event: InputEventKey = InputEventKey.new()
			event.keycode = keycode
			event.physical_keycode = keycode
			event.pressed = down
			Input.parse_input_event(event)
		await _seconds(0.1)


func _admin() -> AdminMenu:
	return get_tree().get_first_node_in_group("admin_menu") as AdminMenu


## Opens MENU if need be and presses one of its buttons.
func _menu(button: String) -> void:
	if _admin() == null:
		await _hit_menu()
	if not check(_admin() != null, "MENU is open for %s" % button):
		return
	var found: Button = _admin().find_child(button, true, false) as Button
	if check(found != null and not found.disabled, "the %s button can be pressed" % button):
		found.pressed.emit()
	await _frames(3)


## MENU in a solo game in 3D.
func test_menu() -> void:
	_fresh_campaign(1, 5)
	var hq: Node = await _hq("day")
	await _hit_menu()
	check(_admin() != null and get_tree().paused, "1+2+9+3 opens MENU on foot in 3D, and the game waits")
	await _hit_menu()
	check(_admin() == null and not get_tree().paused, "the same keys close it")
	var money: int = GameManager.money()
	await _menu("GiveMoney")
	check(GameManager.money() == money + 500, "money is added")
	check(_admin().find_child("Text", true, false).is_visible_in_tree() == false, "there is nobody to announce to")
	_admin().close()
	await _frames(3)

	# A chase from the lobby floor.
	await _menu("Chase1")
	var view: HuntView = AdminSolo.chase_view()
	if check(view != null and get_tree().paused, "Chase now starts it where you stand"):
		_press(view, "HuntButton")
		await _frames(3)
		await _hit_menu()
		var at: float = view.sim.time
		await _seconds(0.4)
		check(is_equal_approx(view.sim.time, at), "MENU freezes the chase")
		_admin().close()
		money = GameManager.money()
		view.sim.time = HuntSim.SURVIVE - 0.05
		check(await _until(func() -> bool: return AdminSolo.chase_view() == null, 10.0), "surviving ends it")
		check(GameManager.money() == money + 75 and not get_tree().paused, "with hazard pay, and the world runs again")
	money = GameManager.money()
	await _menu("Chase1")
	await _menu("Stop1")
	check(AdminSolo.chase_view() == null and not get_tree().paused and GameManager.money() == money, "a chase can be called off, unpaid")

	# At the desk.
	hq.quick_start()
	await _frames(3)
	var office: Node = hq.office
	_press(office.modal, "Choice0")
	office.pace = 0.02
	office.end_tutorial()
	await _until(func() -> bool: return not office.busy and office.session.current() != null, 10.0)
	var left: int = office.session.visitors_left()
	await _menu("Hollow1")
	check(office.session.current().character_id == "hollow", "the Hollow One is at the window")
	check(office.session.visitors_left() == left, "and nobody lost their place")
	await _menu("FinishDay")
	check(await _until(func() -> bool: return office.report_panel != null, 5.0), "the shift can be finished")
	var day: int = GameManager.day()
	await _menu("DayForward")
	hq = await _arrive_hq()
	check(hq != null and GameManager.day() == day + 1, "a day can be skipped")
	await _until(func() -> bool: return not SceneManager.busy, 5.0)
	await _menu("DayBack")
	hq = await _arrive_hq()
	check(hq != null and GameManager.day() == day, "and taken back")


func test_break() -> void:
	_fresh_campaign(1, 5)
	var hq: Node = await _hq("day")
	hq.quick_start()
	await _frames(3)
	var office: Node = hq.office
	var booth: BoothView = hq.booth
	_press(office.modal, "Choice0")
	office.pace = 0.02
	office.end_tutorial()
	await _until(func() -> bool: return not office.busy and office.session.current() != null, 10.0)
	var visitor: Encounter = office.session.current()
	await _seconds(0.5)
	var waiting: float = visitor.time_left
	var money: int = GameManager.money()
	var verdicts: int = int(GameManager.campaign["correct"]) + int(GameManager.campaign["wrong"])
	booth.use("break")
	await _frames(3)
	check(booth.on_break and not booth.seated, "ON BREAK closes the booth")
	check(hq.player.active and hq.hud.visible, "the player can stand and walk")
	check(booth._break_sign.visible, "the sign says ON BREAK")
	await _seconds(1.5)
	check(is_equal_approx(visitor.time_left, waiting), "nobody loses patience during a break (%.2f then %.2f)" % [waiting, visitor.time_left])
	check(office.session.current() == visitor, "the same visitor is still at the window")
	office.decide("reject")
	check(office.process_mode == Node.PROCESS_MODE_DISABLED, "the booth ignores input while closed")
	_key(KEY_1)
	await _frames(2)
	check(office.selected_stamp.is_empty(), "stamp keys do nothing from across the room")

	hq.load_floor("2")
	var money_before: int = GameManager.money()
	GameManager.campaign["money"] = 10
	hq.use(hq.spot("sandwiches"))
	_press(hq.modal, "Choice0")
	await _frames(2)
	check(GameManager.money() == 7, "a cheese sandwich costs $3")
	GameManager.campaign["money"] = 1
	hq.use(hq.spot("sandwiches"))
	_press(hq.modal, "Choice0")
	await _frames(2)
	check(GameManager.money() == 1, "no sandwich on credit")
	GameManager.campaign["money"] = money_before

	hq.sit_down()
	await _frames(3)
	check(booth.seated and not booth.on_break and not office.busy, "return to work reopens the booth")
	check(office.session.current() == visitor, "the visitor was preserved")
	check(int(GameManager.campaign["correct"]) + int(GameManager.campaign["wrong"]) == verdicts and GameManager.money() == money, "a break neither pays nor judges")

	# Not in the middle of a verdict.
	_clear_hold(office)
	office.decide(str(visitor.truth))
	booth.use("break")
	booth.request_break()
	check(not booth.on_break, "no break while a case is being processed")

	# Leaving for the menu and coming back keeps the shift.
	await _until(func() -> bool: return not office.busy and office.session.current() != null, 10.0)
	booth.request_break()
	await _frames(2)
	var uid: String = office.session.current().uid
	GameManager.persist()
	hq = await _hq("day")
	check(hq.floor_id == "1" and hq.clocked_in(), "a saved shift resumes upstairs, clocked in")
	hq.sit_down()
	await _frames(3)
	check(hq.office.session.current() != null and hq.office.session.current().uid == uid, "leaving cannot swap the visitor out")


# ---------------------------------------------------------------- mirror

func test_mirror() -> void:
	_fresh_campaign(1, 6)
	var hq: Node = await _hq("day")
	hq.load_floor("2")
	await _physics(2)
	var mirror: HQMirror = hq.mirror
	if not check(mirror != null, "the bathroom has a mirror"):
		return
	var front: Vector3 = mirror.global_position + Vector3(-1.4, -1.55, 0)
	check(hq.floor_map.room_name_at(front) == "Bathrooms" or hq.floor_map.walkable(front), "there is room to stand in front of it (%s)" % hq.floor_map.room_name_at(front))
	hq.player.global_position = front
	_look_at(hq, mirror.global_position)
	await _physics(3)
	check(mirror.looking_at_mirror(), "facing the mirror counts as looking")
	var lines: Array = []
	mirror.thought.connect(func(line: String) -> void: lines.append(line))
	hq.player.face(mirror.global_position + Vector3(-10, 0, 0))
	await _physics(2)
	check(not mirror.looking_at_mirror(), "turning away does not")
	mirror.set_process(false)
	mirror.think(HQMirror.FORGIVE, false)
	lines.clear()
	for i: int in 25:
		mirror.think(0.1, true)
	check(lines.is_empty(), "nothing in the first moments")
	for i: int in 50:
		mirror.think(0.1, true)
	check(lines == ["..."] or lines == ["...", "That's me, isn't it?"], "the first thought comes at three seconds (%s)" % str(lines))
	for i: int in 30:
		mirror.think(0.1, false)
	for i: int in 400:
		mirror.think(0.1, true)
	check(lines == ["...", "That's me, isn't it?", "I can't remember what I look like.", "When did I forget?", "I've spent so long looking at everyone else's face.", "Would I recognize myself?"], "a glance away does not start it again (%s)" % str(lines))

	var plain: Image = PortraitPainter.texture(Catalog.character("winy").look).get_image()
	plain.convert(Image.FORMAT_RGBA8)
	var masked: Image = plain.duplicate()
	HQMirror.obscure(masked, 0)
	var changed: int = 0
	var low: int = 0
	var rows: Dictionary = {}
	for y: int in plain.get_height():
		for x: int in plain.get_width():
			if masked.get_pixel(x, y) != plain.get_pixel(x, y):
				changed += 1
				rows[y] = int(rows.get(y, 0)) + 1
				if y > plain.get_height() * 0.6:
					low += 1
	var widths: Dictionary = {}
	for y: int in rows:
		widths[rows[y]] = true
	check(changed > 150, "the face is obscured (%d pixels)" % changed)
	check(low == 0, "the rest of the body is untouched")
	check(widths.size() > 3, "the shape is irregular, not a rectangle")


# ---------------------------------------------------------------- fourteen days

func test_campaign() -> void:
	_fresh_campaign(1, 1)
	var hq: Node = await _hq("day")
	for day: int in range(1, 15):
		check(GameManager.day() == day and hq.floor_id == "EXT", "day %d begins outside" % day)
		hq.quick_start()
		await _frames(3)
		var office: Node = hq.office
		if not check(office.session.day_def.day == day, "the desk shows day %d" % day):
			return
		await _play_day(office)
		if not check(office.report_panel != null, "day %d ends with a report" % day):
			return
		check(int(office.session.report["wrong"]) == 0, "day %d perfect play has no mistakes" % day)
		if GameManager.money() > 200 and not GameManager.has_upgrade("decorations"):
			GameManager.buy_upgrade("decorations")
		_press(office.report_panel, "Store")
		await _frames(2)
		_press(office.report_panel, "CloseStore")
		await _frames(2)
		if day % 2 == 0:
			# On foot: stand up, go down, clock out.
			_press(office.report_panel, "WalkOut")
			await _frames(3)
			check(hq.shift_over() and hq.player.active, "day %d: the shift is over and the player is standing" % day)
			check(not hq.can_sit().is_empty(), "day %d cannot be replayed by sitting again" % day)
			hq.load_floor("G")
			await _physics(2)
			hq.use(hq.spot("clock"))
		else:
			_press(office.report_panel, "NextDay")
		hq = await _arrive_hq()
		if not check(hq != null and hq.act == "day", "day %d leads to the next morning" % day):
			return
	check(GameManager.day() == 15, "fourteen immersive days lead to day 15")


# ---------------------------------------------------------------- day 15

func test_day15() -> void:
	_fresh_campaign(1, 15)
	var hq: Node = await _hq("day")
	hq.quick_start()
	await _frames(3)
	var office: Node = hq.office
	await _play_day(office)
	if not check(office.incident != null, "day 15 triggers the incident at the 3D desk"):
		return
	var incident: IncidentController = office.incident
	check(hq.booth.seated, "the player is at the desk for it")
	_press(office.modal, "Choice0")
	await _frames(2)
	_press(office.modal, "Choice1")
	await _frames(2)
	for i: int in 3:
		_press(office.modal, "Choice0")
		await _frames(2)
	_press(office.modal, "Choice0")
	await _frames(3)
	check(incident.step == "restore", "record recovery opens")
	hq.booth.use("computer")
	await _frames(2)
	var recovery: WinyWindow = office.desktop.windows.window("recovery")
	if not check(recovery != null and hq.booth.computer_open, "registry restoration is on the monitor"):
		return
	var app: Node = recovery.content
	for i: int in app.PROFILES.size():
		app.choices[i] = str(app.PROFILES[i][0])
	app.call("submit")
	await _until(func() -> bool: return incident.step == "claimants", 6.0)
	if not check(incident.step == "claimants", "three claimants appear"):
		return
	await _frames(2)
	hq.booth.close_computer()
	var real: int = 0
	for i: int in incident.claimants.size():
		if incident.claimants[i]["real"]:
			real = i
	_press(incident, "Claim%d" % real)
	await _frames(2)
	_press(office.modal, "Choice0")
	await _frames(1)

	# Then: going home.
	var shift_scene: Node = hq
	await _until(func() -> bool: return not is_instance_valid(shift_scene) or get_tree().current_scene != shift_scene, 30.0)
	hq = await _arrive_hq()
	if not check(hq != null and hq.act == "lockout", "after the collapse the player tries to clock out"):
		return
	check(int(GameManager.story_flag("lockout_pending")) == 1 and GameManager.day() == 16, "the night is saved half done")
	Engine.time_scale = 3.0
	await _ride(hq, "G")
	check(hq.npcs.is_empty(), "reception is empty")
	await _go_use(hq, "clock")
	check(hq.modal != null, "clocking out is refused")
	await _dismiss(hq)
	var door: Dictionary = hq.spot("front_door")
	await _walk(hq, _approach(hq, door, hq.player.global_position))
	hq.use(door)
	await _frames(3)
	check(hq.floor_id == "G", "the exterior doors do not open")
	check(await _until(func() -> bool: return hq.elevator.six_offered and hq.elevator.door_open > 0.9, 40.0), "the elevator arrives unasked, offering the sixth floor")
	await _walk(hq, Vector3(Elevator.DOOR_X - 1.5, 0, Elevator.Z0 + 1.5))
	await _steer(hq, Vector3(Elevator.DOOR_X + 1.6, 0, Elevator.Z0 + 1.5))
	var six: Dictionary = hq.spot("lift_6")
	if not check(not six.is_empty(), "the button reads 6 - MANAGEMENT"):
		return
	check(str(six["label"]).contains("MANAGEMENT"), "and says so (%s)" % six["label"])
	_look_at(hq, six["position"])
	await _frames(2)
	hq.use(six)
	var boss: Node = await _arrive("immersive_day16.gd", 40.0)
	check(boss != null, "management is the sixteenth day")
	check(int(GameManager.story_flag("lockout_pending")) == 0, "the lockout does not repeat")
	if boss != null:
		check(boss.relics.size() >= 8, "the departments are recognisable up there")


# ---------------------------------------------------------------- day 16

func _open_day16(params: Dictionary = {}) -> Node:
	var day16: Node = await _open(Presentation.DAY16_SCENE, params)
	day16.pace = 0.05
	await _physics(4)
	return day16


# test_day16 is inherited: the whole fight, run in the immersive scene.


# ---------------------------------------------------------------- endings

func test_endings() -> void:
	var cases: Array = [
		["bankruptcy", {"money": -250}],
		["riny_takeover", {"riny_admitted": 12}],
	]
	var earlier: Array = []
	for case: Array in cases:
		_fresh_campaign(1, 4)
		SaveManager.data["profile"]["endings"] = earlier.duplicate()
		GameManager.campaign.merge(case[1], true)
		var hq: Node = await _hq("day")
		hq.quick_start()
		await _frames(3)
		hq.office.finish_day()
		var screen: Node = await _arrive("ending_screen.gd", 15.0)
		check(screen != null and screen.ending == case[0], "the %s ending arrives from the 3D desk" % case[0])
		earlier = SaveManager.data["profile"]["endings"].duplicate()
		_press(screen, "Done")
		hq = await _arrive_hq()
		check(hq != null and hq.act == "day", "%s: keep working returns to the building" % case[0])

	var all_found: Array = GameManager.DISCOVERIES.keys()
	var victories: Array = [
		["never_registered", {"discoveries": all_found}, 6, true],
		["identity_crisis", {"correct": 5, "wrong": 25}, 6, false],
		["employee_month", {"correct": 30, "wrong": 0}, 6, false],
		["winy_enterprise", {"upgrades": ["premium_license", "a", "b", "c", "d", "e", "f", "g"]}, 6, false],
		["restored", {}, 6, false],
		["real_winy", {}, 2, false],
	]
	for case: Array in victories:
		var kept: Array = SaveManager.data["profile"]["endings"].duplicate()
		_fresh_campaign(1, 16)
		SaveManager.data["profile"]["endings"] = kept
		GameManager.campaign.merge(case[1], true)
		var day16: Node = await _open_day16({})
		day16.restored.clear()
		for i: int in int(case[2]):
			day16.restored.append("t%d" % i)
		day16.checked_record = bool(case[3])
		day16.state = "victory"
		day16.conclude()
		var screen: Node = await _arrive("ending_screen.gd", 15.0)
		check(screen != null and screen.ending == case[0], "the %s ending (got %s)" % [case[0], screen.ending if screen != null else "nothing"])
		_press(screen, "Done")
		var hq: Node = await _arrive_hq()
		check(hq != null and hq.act == "menu", "%s returns to reception" % case[0])
	var unlocked: Array = SaveManager.data["profile"]["endings"]
	for id: String in Endings.ORDER:
		check(unlocked.has(id), "%s is in the gallery" % id)

	# Reception remembers, and the postgame is open.
	var reception: Node = await _hq("menu")
	var signs: Array = reception.floor_map.find_children("*", "Label3D", true, false).map(func(label: Node) -> String: return (label as Label3D).text)
	for id: String in Endings.ORDER:
		check(signs.has(str(Endings.DATA[id]["title"])), "reception displays %s" % id)
	reception.use(reception.spot("reception_desk"))
	var roam_button: int = -1
	for button: Node in reception.modal.find_children("Choice*", "Button", true, false):
		if (button as Button).text == "Free roam":
			roam_button = int(str(button.name).trim_prefix("Choice"))
	if not check(roam_button >= 0, "reception offers free roam"):
		return
	var saved: Dictionary = (SaveManager.data["campaign"] as Dictionary).duplicate(true)
	_press(reception.modal, "Choice%d" % roam_button)
	var hq: Node = await _arrive_hq()
	if not check(hq != null and hq.act == "roam", "free roam opens"):
		return
	for id: String in FloorData.ORDER + ["EXT"]:
		hq.load_floor(id)
		await _physics(2)
	check(not hq.can_sit().is_empty(), "there is no shift in free roam")
	check(SaveManager.data["campaign"] == saved, "free roam leaves the campaign alone")
	GameManager.end_replay()
