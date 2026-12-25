extends Control
## Immersive mode: Winy Industries, on foot. It is the main menu (reception),
## the working day, the attempt to go home after Day 15, a shared session's
## building and the postgame stroll. The shift itself is the normal office
## node, shown through BoothView; rules, money and story stay where they were.

const PLAYER_SCENE: PackedScene = preload("res://scenes/headquarters/player.tscn")
const OFFICE_SCENE: PackedScene = preload("res://scenes/office/office.tscn")
const COOP_OFFICE_SCENE: PackedScene = preload("res://scenes/office/coop_office.tscn")
const SANDWICH_PRICE: int = 3

var act: String = "menu"
var floor_id: String = ""
var floor_map: Node3D
var mood: Dictionary = {}

var view: SubViewportContainer
var viewport: SubViewport
var world: Node3D
var player: FpsPlayer
var elevator: Elevator
var hud: ImmersiveHud
var office: Control
var _held: bool = false
var _held_state: Array = []
var booth: BoothView
var office_layer: Control
var modal: Modal
var panel: Control
var menu_panels: Control
var pause_menu: PauseMenu
var mirror: HQMirror
var npcs: Array[HQNpc] = []
var focused: Dictionary = {}
var sitting_on: String = ""
## Tests shorten waits.
var pace: float = 1.0

var _announce_timer: float = 20.0
var _return_position: Vector3 = Vector3.ZERO
var _lockout_steps: Dictionary = {}
var _lockout_timer: float = 40.0
var _lockout_called: bool = false
var _passenger_time: float = 0.0
var _empty_arrival: bool = false
var _six_time: float = 0.0
var _peers: Dictionary = {}
var _peer_visitors: Dictionary = {}
var _peer_looks: Dictionary = {}
var _pose_timer: float = 0.0
var _lift: Dictionary = {}
var _riding: bool = false
var _leaving: bool = false


func _ready() -> void:
	Presentation.choose("immersive")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	act = str(SceneManager.params.get("act", "menu"))
	if act == "menu":
		if GameManager.replay:
			GameManager.end_replay()
		GameManager.campaign = SaveManager.data["campaign"]
	elif act != "coop":
		if GameManager.campaign.is_empty():
			GameManager.load_campaign()
		GameManager.ensure_campaign()
	_choose_mood()
	_build_world()
	_build_interface()
	SettingsManager.changed.connect(apply_settings)
	if act == "coop":
		Net.message.connect(_on_net)
	_enter_act()


func _choose_mood() -> void:
	var last: String = str(GameManager.profile().get("last_ending", ""))
	match act:
		"menu":
			mood = DayMood.after_story(last) if bool(GameManager.profile()["day16_complete"]) else DayMood.for_day(int(GameManager.campaign.get("day", 1)) if not GameManager.campaign.is_empty() else 1)
		"roam":
			mood = DayMood.after_story(last)
		_:
			mood = DayMood.for_day(mini(GameManager.day(), GameManager.LAST_DAY), act)


func _build_world() -> void:
	view = SubViewportContainer.new()
	view.stretch = true
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(view)
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.add_child(viewport)
	world = Node3D.new()
	viewport.add_child(world)
	player = PLAYER_SCENE.instantiate()
	world.add_child(player)
	# The player's own body exists only for mirrors.
	player.camera.cull_mask = 0xFFFFF & ~HQMirror.BODY_LAYER
	player.camera.current = true
	elevator = Elevator.new()
	world.add_child(elevator)
	elevator.remote = act == "coop"
	elevator.doorway_blocked = in_doorway
	elevator.player_inside = in_car
	elevator.pressed.connect(_on_lift_pressed)
	elevator.arrived.connect(_on_lift_arrived)
	apply_settings()


func _build_interface() -> void:
	hud = ImmersiveHud.new()
	add_child(hud)
	office_layer = Control.new()
	office_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	office_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(office_layer)
	menu_panels = (load("res://scripts/immersive/menu_panels.gd") as GDScript).new()
	add_child(menu_panels)
	menu_panels.connect("closed", _after_panel)
	pause_menu = PauseMenu.new()
	add_child(pause_menu)
	pause_menu.resumed.connect(_capture)
	pause_menu.save_requested.connect(_save_requested)
	pause_menu.quit_requested.connect(_quit_to_menu)


## Chunky on foot, but documents and the monitor need every pixel at the desk.
func _fit_resolution() -> void:
	var seated: bool = booth != null and booth.seated
	# Beautiful graphics are wasted on a chunky picture.
	view.stretch_shrink = 1 if seated or Graphics.active != "classic" else clampi(int(SettingsManager.value("render_shrink")) - 1, 1, 5)


func apply_settings() -> void:
	_fit_resolution()
	player.camera.fov = SettingsManager.number("fov")
	player.camera.far = SettingsManager.number("view_distance")


func _save_requested() -> void:
	if act == "coop":
		if Net.is_host:
			Net.game.save_now()
		pause_menu.status.text = "Shared campaign saved." if Net.is_host else "The host keeps the shared save."
		return
	GameManager.persist()
	pause_menu.status.text = "Saved."


func _quit_to_menu() -> void:
	if act == "coop":
		Net.leave()
		SceneManager.goto(Net.MENU_SCENE)
	else:
		GameManager.to_menu()


# ---------------------------------------------------------------- acts

func _enter_act() -> void:
	match act:
		"menu":
			load_floor("G")
			_place(Vector2i(3, 19), Vector2i(5, 17))
			AudioManager.play_music("menu" if str(mood.get("sign", "")) == "WINY INDUSTRIES" else "menu_off")
			AudioManager.play_ambience("")
			AudioManager.set_tension(0.0)
			hud.message("Welcome to Winy Industries. Everything on the menu is in this room. Press Tab for the directory.", 8.0)
			if not SaveManager.load_warning.is_empty():
				show_card("Save recovery", SaveManager.load_warning, ["OK"])
				SaveManager.load_warning = ""
		"day":
			AudioManager.play_music("office" if GameManager.day() < 9 else "office_uneasy")
			AudioManager.play_ambience("amb_office")
			if int((GameManager.campaign.get("day_state", {}) as Dictionary).get("day", 0)) == GameManager.day():
				_set_clocked()
				load_floor("1")
				_stand_by_desk()
				hud.message("Your shift is still open. Sit down to carry on.", 6.0)
			else:
				load_floor("EXT")
				player.global_position = (floor_map as HQExterior).spawn()
				player.face(Vector3(0, 0, 0))
				hud.message("Day %d. Go in and clock in." % GameManager.day(), 6.0)
		"lockout":
			AudioManager.play_music("tension")
			AudioManager.play_ambience("amb_hq")
			load_floor("1")
			_stand_by_desk()
			hud.message("It is over. The desk is quiet. Time to clock out.", 7.0)
		"coop":
			AudioManager.play_music("office")
			AudioManager.play_ambience("amb_office")
			elevator.park("G")
			load_floor("G")
			_place(Vector2i(3, 19), Vector2i(8, 19))
			hud.message("Clock in at reception, then take the elevator to Verification.", 7.0)
			if str(Net.lobby.get("mode", "")) == "showdown":
				quick_start.call_deferred()
		"roam":
			AudioManager.play_music("credits")
			AudioManager.play_ambience("amb_office")
			load_floor("G")
			_place(Vector2i(3, 19), Vector2i(8, 19))
			hud.message("Free roam. Nothing here changes your story.", 7.0)
	_capture()


func _place(cell: Vector2i, facing: Vector2i) -> void:
	player.global_position = Vector3((cell.x + 0.5) * HeadquartersMap.CELL, 0, (cell.y + 0.5) * HeadquartersMap.CELL)
	player.face(Vector3((facing.x + 0.5) * HeadquartersMap.CELL, 0, (facing.y + 0.5) * HeadquartersMap.CELL))


func my_booth() -> int:
	if act != "coop":
		return 0
	var ids: Array = Net.players.keys()
	ids.sort()
	return clampi(ids.find(Net.my_id), 0, FloorData.BOOTHS.size() - 1)


func desk_position(index: int = -1) -> Vector3:
	var cell: Vector2i = FloorData.BOOTHS[my_booth() if index < 0 else index]
	return Vector3((cell.x + 0.5) * HeadquartersMap.CELL, 0, (cell.y + 0.5) * HeadquartersMap.CELL)


func _stand_by_desk() -> void:
	elevator.park("1")
	var desk: Vector3 = desk_position()
	player.global_position = desk + Vector3(-1.5, 0, 0.6)
	player.face(desk + Vector3(1.0, 0, 0))


func clocked_in() -> bool:
	if act == "coop":
		return bool(SceneManager.params.get("clocked", false))
	return int((GameManager.campaign.get("immersive", {}) as Dictionary).get("clocked", 0)) == GameManager.day()


func _set_clocked() -> void:
	if act == "coop":
		SceneManager.params["clocked"] = true
		return
	var record: Dictionary = GameManager.campaign.get("immersive", {})
	record["clocked"] = GameManager.day()
	GameManager.campaign["immersive"] = record


func shift_over() -> bool:
	return booth != null and booth.shift_over


# ---------------------------------------------------------------- floors

func load_floor(id: String) -> void:
	if floor_map != null:
		world.remove_child(floor_map)
		floor_map.queue_free()
		floor_map = null
	npcs.clear()
	mirror = null
	focused = {}
	sitting_on = ""
	player.eye_height = FpsPlayer.EYE
	floor_id = id
	if id == "EXT":
		var outside: HQExterior = HQExterior.new()
		outside.setup(mood, shift_over(), int(GameManager.campaign.get("seed", 1)) + int(mood.get("day", 1)))
		floor_map = outside
		world.add_child(outside)
	else:
		var inside: HQFloor = HQFloor.new()
		world.add_child(inside)
		inside.setup(id, mood)
		floor_map = inside
		_add_elevator_spot(inside)
		_populate(inside)
		_floor_extras(inside)
	elevator.visible = id != "EXT"
	elevator.process_mode = Node.PROCESS_MODE_INHERIT if id != "EXT" else Node.PROCESS_MODE_DISABLED
	if id == "EXT":
		elevator.music.stop()
	if booth != null:
		booth._root.visible = id == "1"
	for avatar: RemoteAvatar in _peers.values():
		avatar.visible = false
	for visitor: Sprite3D in _peer_visitors.values():
		if is_instance_valid(visitor):
			visitor.queue_free()
	_peer_visitors.clear()
	hud.place.text = "%s%s" % ["" if id == "EXT" else "Floor %s  -  " % id, FloorData.NAMES[id]]


func _add_elevator_spot(map: HQFloor) -> void:
	map.add_spot("call", Vector3(Elevator.DOOR_X - 0.1, 1.25, Elevator.Z0 - 0.3), "call", "Call the elevator")


func _populate(map: HQFloor) -> void:
	if act == "lockout":
		return
	var day: int = int(mood.get("day", 1))
	var roll: RandomNumberGenerator = RandomNumberGenerator.new()
	roll.seed = hash("staff/%d/%d/%s" % [int(GameManager.campaign.get("seed", 1)), day, map.floor_id])
	for data: Dictionary in Cast.PEOPLE:
		if str(data["floor"]) != map.floor_id:
			continue
		var rooms: Array = data["rooms"]
		if not Cast.present(data, day):
			if data.has("gone") and day > int(data.get("last_day", 99)):
				var at: Vector3 = map.room_spot(rooms[0], 5)
				map.add_box(at + Vector3(0, 0.55, 0), Vector3(0.5, 1.1, 0.5), map.paint("#4d321c"))
				map.add_box(at + Vector3(0, 1.18, 0), Vector3(0.12, 0.16, 0.12), map.paint("#f4f0e0"))
				map.add_spot("gone_" + str(data["id"]), at + Vector3(0, 1.15, 0), "text", "Something left behind", {"title": str(data["name"]).to_upper(), "body": data["gone"]})
			continue
		if act == "coop" or act == "day":
			# Familiar faces are kept longer than the crowd.
			if roll.randf() > float(mood.get("staff", 1.0)) + 0.35:
				continue
		var npc: HQNpc = HQNpc.new()
		map.add_child(npc)
		npc.setup(map, data, day, map.room_spot(rooms[0], roll.randi_range(0, 900)))
		npcs.append(npc)
		var spot: Dictionary = map.add_spot("talk_" + npc.id, npc.position + Vector3(0, 1.1, 0), "talk", "Talk to " + npc.display_name, {"npc": npc}, 2.8)
		npc.spot = spot
	# Anonymous colleagues carrying things between departments.
	var extras: int = int(round(3.0 * float(mood.get("staff", 1.0)))) if map.floor_id in ["G", "1", "2", "3", "5"] else 0
	var hall: String = "Main Hall" if map.floor_id == "1" else "Lobby"
	for i: int in extras:
		var data: Dictionary = {"id": "staff%d" % i, "name": "Employee", "floor": map.floor_id, "rooms": [hall],
			"carry": i % 2 == 0, "look": {"hair": ["#6b4226", "#2a2a2e", "#c9a227"][i % 3], "jacket": ["#2b3a6b", "#555b66", "#6b2f2f"][i % 3], "tie": "#9a9a9a"},
			"early": ["Sorry, can't stop.", "Is it lunch? It feels like lunch.", "Morning."], "mid": ["Have you seen my desk?", "I was told not to take the elevator alone."], "late": ["Don't look at the windows."]}
		var walker: HQNpc = HQNpc.new()
		map.add_child(walker)
		walker.setup(map, data, day, map.room_spot(hall, i * 41 + 3))
		npcs.append(walker)
		walker.spot = map.add_spot("talk_" + walker.id, walker.position + Vector3(0, 1.1, 0), "talk", "Talk", {"npc": walker}, 2.8)


func _floor_extras(map: HQFloor) -> void:
	match map.floor_id:
		"1":
			map.add_spot("desk", desk_position() + Vector3(-0.7, 1.1, 0), "desk", _desk_label(), {}, 2.6)
		"2":
			mirror = HQMirror.new()
			# The bathroom's east wall.
			mirror.position = Vector3(17.0 * HeadquartersMap.CELL - 0.02, 1.55, 14.5 * HeadquartersMap.CELL)
			map.add_child(mirror)
			mirror.setup(player, player.camera, Cosmetics.look(Net.players[Net.my_id]["choice"]) if act == "coop" and Net.players.has(Net.my_id) else Catalog.character("winy").look)
			mirror.thought.connect(func(line: String) -> void:
				hud.think(line)
				AudioManager.sfx("tick", 0.6, -14.0))
		"G":
			var unlocked: Array = GameManager.profile()["endings"]
			for i: int in Endings.ORDER.size():
				var found: bool = unlocked.has(Endings.ORDER[i])
				var x: float = (12.5 + (i % 4) * 1.4) * HeadquartersMap.CELL
				var z: float = 19.0 * HeadquartersMap.CELL - 0.05 if i >= 4 else 13.0 * HeadquartersMap.CELL + 0.05
				map.add_sign(str(Endings.DATA[Endings.ORDER[i]]["title"]) if found else "? ? ?", Vector3(x, 2.35, z), PI if i >= 4 else 0.0, 52, Color("#7a5a10") if found else Color("#555b66"))


func _desk_label() -> String:
	match act:
		"lockout":
			return "Your desk"
		"roam", "menu":
			return "An empty desk"
	if booth != null and booth.on_break:
		return "Return to work"
	if booth != null and booth.shift_over:
		return "Your desk (shift finished: clock out at reception)"
	return "Sit down and start your shift"


# ---------------------------------------------------------------- the shift

func can_sit() -> String:
	if act != "day" and act != "coop":
		return "Nobody is queueing."
	if shift_over():
		return "Shift complete. Clock out at reception."
	if not clocked_in():
		return "Clock in at reception first (or use Quick Start Shift in the directory)."
	return ""


func sit_down() -> void:
	var problem: String = can_sit()
	if not problem.is_empty():
		hud.message(problem, 4.0)
		return
	close_panel()
	if floor_id != "1":
		load_floor("1")
		elevator.park("1")
	player.active = false
	player.velocity = Vector3.ZERO
	var desk: Vector3 = desk_position()
	var seat: Vector3 = desk + BoothView.SEAT_OFFSET
	player.global_position = Vector3(seat.x, 0, seat.z)
	player.rotation = Vector3(0, -PI / 2, 0)
	player.camera.rotation = Vector3(-0.34, 0, 0)
	player.eye_height = seat.y
	player.camera.position.y = seat.y
	hud.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if office == null:
		_open_office()
		booth.sit()
	else:
		booth.return_to_work()
	booth._root.visible = true
	_fit_resolution()


func _open_office() -> void:
	office = (COOP_OFFICE_SCENE if act == "coop" else OFFICE_SCENE).instantiate()
	office_layer.add_child(office)
	booth = BoothView.new()
	office_layer.add_child(booth)
	booth.view_size = func() -> Vector2: return Vector2(viewport.size)
	booth.attach(office, world, player.camera, desk_position())
	booth.stand_requested.connect(_leave_desk)
	booth.clock_out_requested.connect(func() -> void:
		_leave_desk()
		hud.message("Shift complete. Walk to reception and clock out.", 8.0))
	booth.attention_needed.connect(func() -> void:
		hud.message("Something needs you at your desk.", 4.0)
		sit_down())
	# The paper memo's button reads as clocking in; the player already has.
	if office.modal != null:
		for button: Node in office.modal.find_children("*", "Button", true, false):
			if (button as Button).text == "Clock in":
				(button as Button).text = "Begin shift"


func _leave_desk() -> void:
	var desk: Vector3 = desk_position()
	player.global_position = desk + Vector3(-1.5, 0, 0.6)
	player.eye_height = FpsPlayer.EYE
	player.camera.position.y = FpsPlayer.EYE
	player.camera.rotation.x = 0.0
	hud.visible = true
	_fit_resolution()
	var spot: Dictionary = (floor_map as HQFloor).spot("desk") if floor_map is HQFloor else {}
	if not spot.is_empty():
		spot["label"] = _desk_label()
	_capture()


## Skips the walk: clocked in, upstairs and seated.
func quick_start() -> void:
	close_panel()
	_set_clocked()
	sit_down()


func quick_end() -> void:
	if not shift_over() or _leaving:
		return
	_leaving = true
	close_panel()
	office.process_mode = Node.PROCESS_MODE_INHERIT
	AudioManager.sfx("stamp")
	office.finish_day()


# ---------------------------------------------------------------- elevator

func in_car() -> bool:
	return floor_id != "EXT" and player.global_position.x > Elevator.DOOR_X + 0.35 and player.global_position.z > Elevator.Z0 and player.global_position.z < Elevator.Z0 + 3.0


func in_doorway() -> bool:
	var at: Vector3 = player.global_position
	return floor_id != "EXT" and at.x > Elevator.DOOR_X - 0.55 and at.x <= Elevator.DOOR_X + 0.55 and at.z > Elevator.Z0 - 0.2 and at.z < Elevator.Z0 + 3.2


func _on_lift_pressed(id: String) -> void:
	if act == "coop":
		if id != "6":
			Net.send("lift.go", {"floor": floor_id if id == "HELP" else id})
		return
	if id == "HELP" or id == elevator.floor_id or not in_car():
		return
	if randf() < float(mood.get("elevator_odd", 0.0)):
		_abnormality()


func _abnormality() -> void:
	var options: Array = ["announce", "display", "music", "empty", "names"]
	if bool(mood.get("sixth_floor", false)):
		options.append_array(["six", "six"])
	var kind: String = options[randi() % options.size()]
	match kind:
		"announce":
			AudioManager.announce("Elevator: Floor %s. Mind the Winy." % ["9", "43", "zero", "you"][randi() % 4], 0.8, 4.0)
		"display", "music":
			elevator.glitch(kind)
		"names":
			elevator.glitch("names", Cast.names(int(mood.get("day", 1))))
		"empty":
			_empty_arrival = true
		"six":
			elevator.offer_six(true)
			_six_time = 25.0


func _on_lift_arrived(id: String) -> void:
	if act == "coop":
		return
	if act == "lockout" and id == "6":
		_to_management()
		return
	if id == "6":
		# Ordinary days: management is not receiving.
		hud.message("The doors stay shut for a long moment. The car says you are already there, and goes back.", 6.0)
		elevator.offer_six(false)
		elevator.floor_id = floor_id
		elevator.target = ""
		elevator._show_floor(floor_id)
		return
	if in_car() or elevator.floor_id != floor_id:
		var riding: bool = in_car()
		if riding:
			load_floor(id)
			if _empty_arrival:
				_empty_arrival = false
				for npc: HQNpc in npcs:
					(floor_map as HQFloor).remove_spot("talk_" + npc.id)
					npc.queue_free()
				npcs.clear()
				hud.message("The floor is very quiet. Unusually quiet.", 5.0)
	_maybe_passenger()


func _maybe_passenger() -> void:
	if act == "lockout" or in_car() or randf() > 0.18 * float(mood.get("staff", 1.0)):
		return
	var data: Dictionary = Cast.PEOPLE[randi() % Cast.PEOPLE.size()]
	if not Cast.present(data, int(mood.get("day", 1))):
		return
	elevator.passenger.texture = PortraitPainter.texture(Cast.look(data))
	elevator.passenger.visible = true
	_passenger_time = 8.0
	hud.message("%s is in the elevator." % data["name"], 4.0)


# ---------------------------------------------------------------- the last evening

func _lockout_attempt(what: String) -> void:
	_lockout_steps[what] = true
	AudioManager.sfx("door_locked")
	if _lockout_steps.has("clock") and _lockout_steps.has("door"):
		_lockout_summon()
	else:
		_lockout_timer = minf(_lockout_timer, 25.0)


func _lockout_summon() -> void:
	if _lockout_called:
		return
	_lockout_called = true
	elevator.park(floor_id if floor_id != "EXT" else "G")
	elevator.offer_six(true)
	elevator.locked_to_six = true
	AudioManager.sfx("notify", 0.6)
	elevator.open()
	hud.message("Behind you, the elevator arrives. Nobody called it.", 7.0)


func _to_management() -> void:
	if _leaving:
		return
	_leaving = true
	player.active = false
	GameManager.set_story_flag("lockout_pending", 0)
	GameManager.persist()
	AudioManager.sfx("power_down")
	SceneManager.goto(GameManager.DAY16_SCENE, {"awaken": true, "from_lockout": true}, 1.2 * pace)


# ---------------------------------------------------------------- interaction

func all_spots() -> Array:
	var list: Array = []
	if floor_map == null:
		return list
	list.append_array(floor_map.get("spots"))
	if floor_id != "EXT" and in_car():
		for id: String in Elevator.BUTTONS:
			if id == "6" and not elevator.six_offered:
				continue
			list.append({"id": "lift_" + id, "position": elevator.button_positions[id], "kind": "lift", "label": elevator.button_label(id), "data": {"floor": id}, "radius": 2.8, "enabled": true})
	return list


func spot(id: String) -> Dictionary:
	for entry: Dictionary in all_spots():
		if str(entry["id"]) == id:
			return entry
	return {}


func _find_focus() -> Dictionary:
	var eye: Vector3 = player.camera.global_position
	var forward: Vector3 = -player.camera.global_transform.basis.z
	var best: Dictionary = {}
	var score: float = 0.8
	for entry: Dictionary in all_spots():
		if not entry["enabled"]:
			continue
		var to: Vector3 = (entry["position"] as Vector3) - eye
		var flat: float = Vector2(to.x, to.z).length()
		if flat > float(entry["radius"]):
			continue
		# Looking a little high or low still counts.
		var aim: Vector3 = Vector3(to.x, to.y * (1.0 if str(entry["kind"]) == "lift" else 0.45), to.z).normalized()
		var look: Vector3 = Vector3(forward.x, forward.y * (1.0 if str(entry["kind"]) == "lift" else 0.45), forward.z).normalized()
		# Nose to the wall under a terminal still counts as using it.
		var dot: float = aim.dot(look) if flat > 0.3 or str(entry["kind"]) == "lift" else 0.9
		if dot > score:
			score = dot
			best = entry
	return best


## Everything that can be used on foot goes through here.
func use(entry: Dictionary) -> void:
	if entry.is_empty() or modal != null or panel != null:
		return
	var data: Dictionary = entry["data"]
	match str(entry["kind"]):
		"call":
			if act == "menu":
				hud.message("The elevator is for employees on shift. Start or continue at reception.", 4.0)
			else:
				elevator.press(floor_id)
		"lift":
			elevator.press(str(data["floor"]))
		"desk":
			_use_desk()
		"front_door":
			_use_front_door()
		"clock":
			_use_clock()
		"reception":
			_use_reception()
		"register":
			_use_register()
		"network":
			if act == "coop" or act == "roam":
				show_card("NETWORKING", "The networking terminal is busy being a network.", ["OK"])
			else:
				SceneManager.goto(Net.MENU_SCENE)
		"settings":
			_open_panel("settings")
		"gallery":
			_open_panel("gallery")
		"credits":
			_open_panel("credits")
		"boss_replay":
			if bool(GameManager.profile()["day16_complete"]):
				_open_panel("boss")
			else:
				show_card("SECURITY TRAINING", "The simulator is locked. It unlocks after you have met the real thing.", ["OK"])
		"talk":
			var npc: HQNpc = data["npc"]
			var line: String = npc.talk()
			hud.message("%s: %s" % [npc.display_name, line], 5.0)
			var record: Dictionary = GameManager.campaign.get("immersive", {})
			var talked: Array = record.get("talked", [])
			if npc.display_name != "Employee" and not talked.has(npc.display_name):
				talked.append(npc.display_name)
				record["talked"] = talked
				if not GameManager.campaign.is_empty():
					GameManager.campaign["immersive"] = record
		"text":
			show_card(str(data["title"]), str(data["body"]), ["Close"])
		"sandwich":
			_buy_sandwich()
		"vend":
			AudioManager.sfx("coin")
			show_card("VENDING MACHINE", ["It dispenses one (1) Winy-flavoured crisp packet. It is flavourless.", "OUT OF STOCK: everything. IN STOCK: the concept of a snack.", "The display asks for proof of identity. You show it your thumb. It is satisfied.", "A can of CorpFizz drops. Then, after some thought, climbs back up."][randi() % 4], ["Close"])
		"seat":
			_sit_on(entry)
		"flush":
			AudioManager.sfx("door", 0.6)
			hud.message("You do not discuss this.", 3.0)
		"notice":
			show_card("NOTICEBOARD", _notices(), ["Close"])
		"locker":
			_use_locker()
		"window":
			show_card("THE VIEW", "The car park, %d cars. Across the road, a building with windows exactly like yours.%s" % [int(mood.get("cars", 9)), "\n\nIn one of them somebody is looking back. They do not move when you do." if int(mood.get("silhouettes", 0)) > 0 else ""], ["Close"])
		"look_up":
			show_card("WINY INDUSTRIES", "Ground and five floors. The directory is very clear about this." if not bool(mood.get("sixth_floor", false)) else "Ground, five floors, and one more above them with two lit windows. The directory is very clear that there are five.", ["Close"])
		"scanner_gate":
			var unknown: bool = int(mood.get("day", 1)) >= 13
			AudioManager.sfx("error" if unknown else "scan")
			hud.message("ID SCANNER: IDENTITY UNKNOWN. PROCEEDING ANYWAY." if unknown else "ID SCANNER: WINY. Welcome.", 4.0)
		"supervisor":
			_use_supervisor()
		"cameras":
			_open_cameras()
		"database":
			_show_database()
		"records":
			_show_records()
		"variants":
			_show_variants(bool(data.get("discontinued", false)))


func _use_desk() -> void:
	match act:
		"lockout":
			show_card("YOUR DESK", "The monitor shows one line: IDENTITY VERIFICATION FAILED.\nThe stamps are still warm.", ["Step back"])
		"roam", "menu":
			show_card("A DESK", "Paper, stamps, a monitor, a chair. It could be anybody's. It was yours.", ["Close"])
		_:
			sit_down()


func _use_front_door() -> void:
	if act == "lockout":
		hud.message("The doors do not open.", 4.0)
		_lockout_attempt("door")
		return
	# A browser tab has nothing to quit to, so the door just leads outside there.
	if act == "menu" and floor_id != "EXT" and not OS.has_feature("web"):
		show_card("FRONT ENTRANCE", "Step outside for a look, or close the game?", ["Step outside", "Quit game", "Stay"], func(index: int) -> void:
			if index == 0:
				_pass_front_door()
			elif index == 1:
				get_tree().quit())
		return
	_pass_front_door()


func _pass_front_door() -> void:
	AudioManager.sfx("door")
	if floor_id == "EXT":
		load_floor("G")
		elevator.park("G")
		_place(Vector2i(2, 19), Vector2i(6, 19))
	else:
		load_floor("EXT")
		player.global_position = Vector3(0, 0, 3.0)
		player.face(Vector3(0, 0, 20))


func _use_clock() -> void:
	match act:
		"lockout":
			show_card("CLOCK OUT", "ACCESS DENIED.\n\nEmployee record: none.\nShift: 16.", ["..."])
			_lockout_attempt("clock")
		"menu", "roam":
			show_card("CLOCK", "Nothing to clock. The hands read nine, as usual.", ["Close"])
		_:
			if shift_over():
				quick_end()
			elif clocked_in():
				hud.message("You are clocked in. Verification is on floor 1.", 4.0)
			else:
				_set_clocked()
				if act == "day":
					GameManager.persist()
				AudioManager.sfx("stamp")
				hud.message("CLOCKED IN - Day %d. Your future is Winy." % mini(GameManager.day(), 15), 5.0)


func _use_reception() -> void:
	if act == "roam":
		show_card("RECEPTION", "The visitor book is open. Every line says Winy, in different handwriting.", ["Close"])
		return
	if act != "menu":
		show_card("RECEPTION", "Good morning. Clock in at the terminal, then take the elevator to floor 1.", ["Thanks"])
		return
	var choices: Array = []
	var actions: Array[Callable] = []
	if GameManager.has_save():
		choices.append("Continue (day %d)" % GameManager.day())
		actions.append(GameManager.continue_game)
	choices.append("New campaign")
	actions.append(func() -> void: _open_panel("new"))
	if bool(GameManager.profile()["day16_complete"]):
		choices.append("Free roam")
		actions.append(GameManager.start_free_roam)
	choices.append("Not yet")
	show_card("RECEPTION DESK", "Welcome to Winy Industries.\nPersonnel file %d is open." % GameManager.active_slot(), choices, func(index: int) -> void:
		if index < actions.size():
			actions[index].call())


func _use_register() -> void:
	if act != "menu":
		show_card("REGISTRATION", "You are already registered. Probably.", ["Close"])
		return
	var choices: Array = []
	for slot: int in range(1, GameManager.SLOTS + 1):
		var run: Dictionary = GameManager.slot_campaign(slot)
		choices.append("File %d: %s%s" % [slot, "empty" if run.is_empty() else "day %d, $%d" % [int(run.get("day", 1)), int(run.get("money", 0))], " *" if slot == GameManager.active_slot() else ""])
	choices.append_array(["Day selection", "Close"])
	show_card("EMPLOYEE REGISTRATION", "Choose a personnel file. The one marked * is in use by the reception desk and by Classic mode.", choices, func(index: int) -> void:
		if index < GameManager.SLOTS:
			GameManager.use_slot(index + 1)
			hud.message("Personnel file %d is open." % (index + 1), 4.0)
		elif index == GameManager.SLOTS:
			_open_panel("days"))


func _buy_sandwich() -> void:
	show_card("SANDWICH COUNTER", "Cheese sandwich, $%d.\nMade by someone, for someone." % SANDWICH_PRICE, ["Buy and eat ($%d)" % SANDWICH_PRICE, "No thanks"], func(index: int) -> void:
		if index != 0:
			return
		if act == "coop":
			Net.send("hq.buy", {"id": "sandwich"})
			return
		if GameManager.money() < SANDWICH_PRICE:
			hud.message("You cannot afford the cheese.", 4.0)
			return
		GameManager.add_money(-SANDWICH_PRICE)
		var record: Dictionary = GameManager.campaign.get("immersive", {})
		record["sandwiches"] = int(record.get("sandwiches", 0)) + 1
		GameManager.campaign["immersive"] = record
		GameManager.persist()
		AudioManager.sfx("coin")
		hud.message("A very good cheese sandwich. Somehow you feel more like yourself.", 5.0))


func _sit_on(entry: Dictionary) -> void:
	sitting_on = str(entry["id"])
	player.active = false
	player.velocity = Vector3.ZERO
	var at: Vector3 = entry["position"]
	_return_position = player.global_position
	player.global_position = Vector3(at.x, 0, at.z)
	player.eye_height = 1.05
	hud.message("Press any movement key to stand up.", 3.0)


func stand_up() -> void:
	if sitting_on.is_empty():
		return
	sitting_on = ""
	player.eye_height = FpsPlayer.EYE
	player.global_position = _return_position
	player.active = true


func _use_locker() -> void:
	var sandwiches: int = int((GameManager.campaign.get("immersive", {}) as Dictionary).get("sandwiches", 0))
	var body: String = "A spare tie (green, striped). A photo of somebody with your face. %d sandwich wrapper%s." % [sandwiches, "" if sandwiches == 1 else "s"]
	var day: int = int(mood.get("day", 1))
	if day >= 9:
		body += "\nA note in your handwriting: 'Check the archive. Do not check the mirror.'"
	if day >= 14:
		body += "\nA second spare tie. You only ever owned one."
	show_card("YOUR LOCKER", body, ["Close"])


func _notices() -> String:
	var day: int = int(mood.get("day", 1))
	var lines: Array = ["- Cheese sandwiches: now with cheese.", "- Lost: one identity. Answers to Winy.", "- Fire drill Friday. Please bring yourself."]
	if day >= 5:
		lines.append("- Elevator users: announce your floor, not your name.")
	if day >= 9:
		lines = ["- MISSING: night cleaner. Also: the night.", "- Mrs. Penn's desk is not available.", "- Do not tidy an empty desk. Its owner may return."]
	if day >= 13:
		lines = ["- Management will see you.", "- Management will see you.", "- There are five floors."]
	return "\n".join(lines)


func _use_supervisor() -> void:
	var total: int = int(GameManager.campaign.get("correct", 0)) + int(GameManager.campaign.get("wrong", 0))
	var verdict: String = "No verdicts yet. A clean sheet, or a blank one." if total == 0 else "Accuracy %d%% over %d visitors. Reputation %d out of 100." % [roundi(GameManager.accuracy()), total, int(GameManager.campaign.get("reputation", 50))]
	show_card("SUPERVISOR'S DESK", verdict, ["Close"])


func _show_database() -> void:
	var lines: PackedStringArray = []
	var records: Dictionary = office.session.database if office != null else Catalog.database()
	for id: String in records:
		lines.append("%s  -  %s" % [records[id]["name"], records[id]["title"]])
	if int(mood.get("day", 1)) >= 7:
		lines.append("Winy  -  (duplicate, unresolved)")
	show_card("EMPLOYEE DATABASE (read only)", "\n".join(lines), ["Close"])


func _show_records() -> void:
	var campaign: Dictionary = GameManager.campaign
	show_card("EXECUTIVE RECORDS", "Verified correctly: %d\nMistakes: %d\nRiny admitted: %d\nUpgrades bought: %d\nEvidence found: %d of %d\nEndings on file: %d of %d" % [
		int(campaign.get("correct", 0)), int(campaign.get("wrong", 0)), int(campaign.get("riny_admitted", 0)), (campaign.get("upgrades", []) as Array).size(),
		(campaign.get("discoveries", []) as Array).size(), GameManager.DISCOVERIES.size(), (GameManager.profile()["endings"] as Array).size(), Endings.ORDER.size()], ["Close"])


func _show_variants(discontinued: bool) -> void:
	var ids: Array = ["unregistered_winy", "refurbished_winy", "winy_10"] if discontinued else ["winy", "tiny", "biny", "winy_exe", "winy_11", "winy_enterprise"]
	var index: int = randi() % ids.size()
	var definition: CharacterDefinition = Catalog.character(ids[index])
	show_card(("DISCONTINUED: " if discontinued else "SPECIMEN: ") + definition.display_name.to_upper(), "%s\n\n%s" % [definition.role_title, definition.rule_text], ["Close"], Callable(), PortraitPainter.texture(definition.look))


func _open_cameras() -> void:
	close_panel()
	var map: HQFloor = floor_map as HQFloor
	var holder: PanelContainer = UIKit.panel(Color("#14161c"), UIKit.INK, 10)
	UIKit.place(holder, Rect2(180, 40, 600, 460))
	var column: VBoxContainer = UIKit.vbox(6)
	holder.add_child(column)
	var title: Label = UIKit.label("", 14, Color("#35e0c8"))
	column.add_child(title)
	var container: SubViewportContainer = SubViewportContainer.new()
	container.stretch = true
	container.custom_minimum_size = Vector2(580, 370)
	column.add_child(container)
	var feed: SubViewport = SubViewport.new()
	feed.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	container.add_child(feed)
	# The feed looks at this same floor.
	feed.world_3d = viewport.find_world_3d()
	var camera: Camera3D = Camera3D.new()
	camera.fov = 80.0
	feed.add_child(camera)
	var names: Array = map.rooms.keys()
	names.erase("Elevator")
	var current: Array = [0]
	var show_room: Callable = func() -> void:
		var room: String = names[current[0] % names.size()]
		var rect: Rect2i = map.rooms[room][0]
		var corner: Vector3 = Vector3(rect.position.x * 3.0 + 0.4, 2.9, rect.position.y * 3.0 + 0.4)
		camera.look_at_from_position(corner, map.room_center(room) + Vector3(0, 0.8, 0), Vector3.UP)
		camera.current = true
		title.text = "CAMERA %d  -  %s" % [current[0] % names.size() + 1, room.to_upper()]
	var row: HBoxContainer = UIKit.hbox(8)
	column.add_child(row)
	var next: Button = UIKit.button("Next camera", func() -> void:
		current[0] += 1
		show_room.call(), Vector2(140, 28))
	row.add_child(next)
	var close: Button = UIKit.button("Close", close_panel, Vector2(100, 28))
	row.add_child(close)
	_show_panel(holder)
	show_room.call_deferred()
	next.grab_focus.call_deferred()


# ---------------------------------------------------------------- cards and panels

func _free_mouse() -> void:
	player.active = false
	player.velocity = Vector3.ZERO
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _capture() -> void:
	if booth != null and booth.seated:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	if modal != null or panel != null or _leaving:
		return
	player.active = sitting_on.is_empty()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func show_card(title: String, body: String, choices: Array, then: Callable = Callable(), picture: Texture2D = null) -> Modal:
	close_panel()
	if modal != null:
		_discard(modal)
	_free_mouse()
	modal = Modal.new()
	modal.setup(title, body, choices, UIKit.BLUE, picture)
	add_child(modal)
	var box: Modal = modal
	modal.chosen.connect(func(index: int) -> void:
		if modal == box:
			modal = null
			_discard(box)
		if then.is_valid():
			then.call(index)
		_capture())
	move_child(pause_menu, -1)
	return modal


## Hidden now, freed at the end of the frame, so pending focus calls stay valid.
func _discard(control: Control) -> void:
	control.hide()
	control.queue_free()


func _show_panel(control: Control) -> void:
	_free_mouse()
	panel = control
	add_child(panel)
	move_child(pause_menu, -1)


func close_panel() -> void:
	if panel != null:
		_discard(panel)
		panel = null
		_capture()


func _open_panel(which: String) -> void:
	close_panel()
	if modal != null:
		_discard(modal)
		modal = null
	_free_mouse()
	move_child(menu_panels, -1)
	move_child(pause_menu, -1)
	match which:
		"settings":
			menu_panels.open_settings()
		"gallery":
			menu_panels.open_gallery()
		"update":
			menu_panels.open_update()
		"credits":
			menu_panels.open_credits()
		"boss":
			menu_panels.open_boss_replay()
		"new":
			menu_panels.ask_new_game()
		"days":
			menu_panels.open_day_select()


func panel_open() -> bool:
	return menu_panels.overlay != null


func _after_panel() -> void:
	_capture()


# ---------------------------------------------------------------- directory

## Everything important, reachable by keyboard from anywhere on foot.
func open_directory() -> void:
	if modal != null or panel != null or panel_open():
		return
	var holder: PanelContainer = UIKit.panel(UIKit.PAPER, UIKit.INK, 10)
	holder.name = "Directory"
	UIKit.place(holder, Rect2(300, 24, 360, 492))
	var area: Array = UIKit.scroll_column(4)
	holder.add_child(area[0])
	(area[0] as ScrollContainer).follow_focus = true
	var column: VBoxContainer = area[1]
	column.add_child(UIKit.label("DIRECTORY  -  %s" % FloorData.NAMES[floor_id], 16, UIKit.BLUE))
	var add: Callable = func(text: String, node_name: String, action: Callable) -> void:
		var button: Button = UIKit.button(text, func() -> void:
			close_panel()
			action.call(), Vector2(320, 27), 13)
		button.name = node_name
		column.add_child(button)
	add.call("Back", "Back", func() -> void: pass)
	match act:
		"menu":
			if GameManager.has_save():
				add.call("Continue campaign (day %d)" % GameManager.day(), "Continue", GameManager.continue_game)
			add.call("New campaign", "NewGame", func() -> void: _open_panel("new"))
			add.call("Personnel files (save slots)", "Slots", _use_register)
			add.call("Day selection", "DaySelect", func() -> void: _open_panel("days"))
			add.call("Multiplayer", "Multiplayer", func() -> void: SceneManager.goto(Net.MENU_SCENE))
			add.call("Ending gallery", "Gallery", func() -> void: _open_panel("gallery"))
			if bool(GameManager.profile()["day16_complete"]):
				add.call("Boss replay", "BossReplay", func() -> void: _open_panel("boss"))
				add.call("Free roam", "FreeRoam", GameManager.start_free_roam)
			add.call("Credits", "Credits", func() -> void: _open_panel("credits"))
			add.call("Switch to Classic mode", "Classic", func() -> void:
				Presentation.choose("classic")
				SettingsManager.set_value("presentation", "ask" if str(SettingsManager.value("presentation")) == "ask" else "classic")
				SceneManager.goto(GameManager.MENU_SCENE))
			if not OS.has_feature("web"):
				add.call(menu_panels.update_label(), "AutoUpdate", func() -> void: _open_panel("update"))
				add.call("Quit game", "Quit", func() -> void: get_tree().quit())
		"day", "coop":
			if shift_over():
				add.call("Quick End Shift (clock out now)", "QuickEnd", quick_end)
			elif booth != null and booth.on_break:
				add.call("Return to work", "Return", sit_down)
			else:
				add.call("Quick Start Shift", "QuickStart", quick_start)
	if in_car():
		for id: String in FloorData.ORDER:
			add.call("Elevator: " + elevator.button_label(id), "Floor" + id, func() -> void: elevator.press(id))
		if elevator.six_offered:
			add.call("Elevator: " + elevator.button_label("6"), "Floor6", func() -> void: elevator.press("6"))
	add.call("Settings", "Settings", func() -> void: _open_panel("settings"))
	if act != "menu":
		add.call("Return to the main menu", "Menu", _quit_to_menu)
	_show_panel(holder)
	(column.get_child(1) as Button).grab_focus.call_deferred()


# ---------------------------------------------------------------- input and time

func _input(event: InputEvent) -> void:
	if pause_menu.visible or _held:
		return
	var seated: bool = booth != null and booth.seated
	if event.is_action_pressed("pause") and not seated:
		get_viewport().set_input_as_handled()
		if panel != null:
			close_panel()
		elif panel_open():
			menu_panels.close_overlay()
		elif modal != null:
			pass
		else:
			pause_menu.open()
	elif event.is_action_pressed("directory") and not seated:
		get_viewport().set_input_as_handled()
		if panel != null and panel.name == "Directory":
			close_panel()
		else:
			open_directory()


func _unhandled_input(event: InputEvent) -> void:
	if _held or (booth != null and booth.seated) or modal != null or panel != null or panel_open() or pause_menu.visible:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		player.apply_look((event as InputEventMouseMotion).relative)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			_capture()
		else:
			use(focused)
	elif event.is_action_pressed("interact"):
		use(focused)
	elif not sitting_on.is_empty() and (event.is_action_pressed("move_forward") or event.is_action_pressed("move_back") or event.is_action_pressed("move_left") or event.is_action_pressed("move_right")):
		stand_up()


## A chase at the desk, or MENU, holds still whoever is walking around out here.
func _watch_hold() -> void:
	var held: bool = (is_instance_valid(office) and office.hunt != null) or get_tree().get_first_node_in_group("admin_menu") != null
	if held == _held:
		return
	_held = held
	if held:
		_held_state = [player.active, Input.mouse_mode]
		player.active = false
		player.velocity = Vector3.ZERO
	elif booth == null or not booth.seated:
		player.active = _held_state[0]
		Input.mouse_mode = _held_state[1]


func _process(delta: float) -> void:
	_watch_hold()
	var seated: bool = booth != null and booth.seated
	if not seated:
		_tick_walking(delta)
	_tick_building(delta)
	if act == "coop":
		_tick_coop(delta)


func _tick_walking(delta: float) -> void:
	focused = _find_focus() if modal == null and panel == null and not panel_open() else {}
	hud.prompt.text = "" if focused.is_empty() else "%s:  %s" % [SettingsManager.binding_label("interact"), focused["label"]]
	hud.objective.text = _objective()
	if floor_map is HQFloor:
		var map: HQFloor = floor_map
		# Doors slide open for whoever walks up to them.
		var walkers: Array[Vector3] = [player.global_position]
		for avatar: RemoteAvatar in _peers.values():
			if avatar.visible:
				walkers.append(avatar.position)
		for door: HQDoor in map.doors.values():
			if door.is_open or door.locked:
				continue
			for walker: Vector3 in walkers:
				if door.position.distance_to(walker) < 1.9:
					door.open()
					break
		var desk: Dictionary = map.spot("desk")
		if not desk.is_empty():
			desk["label"] = _desk_label()


func _objective() -> String:
	var line: String = ""
	match act:
		"menu":
			line = "Reception. Start or continue at the desk."
		"roam":
			line = "Free roam. Every floor is open."
		"lockout":
			line = "Take the elevator to 6 - MANAGEMENT." if _lockout_called else "Clock out at reception (ground floor)."
		_:
			if shift_over():
				line = "Clock out at reception."
			elif booth != null and booth.on_break:
				line = "On break. Return to your desk (floor 1) when ready."
			elif not clocked_in():
				line = "Clock in at reception."
			else:
				line = "Go to your desk on floor 1."
	if act != "menu":
		line = "Day %d   $%d\n%s" % [mini(GameManager.day(), 15), GameManager.money(), line]
	return line


func _tick_building(delta: float) -> void:
	_announce_timer -= delta
	if _announce_timer <= 0.0:
		_announce_timer = randf_range(40.0, 75.0)
		var lines: Array = mood.get("announcements", [])
		if not lines.is_empty() and (booth == null or not booth.seated):
			AudioManager.announce("PA: " + str(lines[randi() % lines.size()]), 1.0 - float(mood.get("corruption", 0.0)) * 0.4)
	if _passenger_time > 0.0:
		_passenger_time -= delta
		if _passenger_time <= 0.0 or (in_car() and _passenger_time < 6.0):
			elevator.passenger.visible = false
			_passenger_time = 0.0
	if _six_time > 0.0:
		_six_time -= delta
		if _six_time <= 0.0 and act != "lockout":
			elevator.offer_six(false)
	if act == "lockout" and not _lockout_called:
		_lockout_timer -= delta
		if _lockout_timer <= 0.0 and not _lockout_steps.is_empty():
			_lockout_summon()


# ---------------------------------------------------------------- shared building

func _floor_index() -> int:
	return 7 if floor_id == "EXT" else FloorData.ORDER.find(floor_id)


func _tick_coop(delta: float) -> void:
	_pose_timer -= delta
	if _pose_timer > 0.0:
		return
	_pose_timer = 0.1
	var flags: int = (1 if booth != null and booth.seated else 0) | (2 if booth != null and booth.on_break else 0)
	var pose: PackedFloat32Array = [player.global_position.x, player.global_position.z, player.rotation.y, float(_floor_index()), float(flags)]
	if Net.is_host:
		Net.game.handle_pose(1, pose)
		_apply_building(Net.game.hq_state())
	else:
		Net.send_pose(pose)


func _on_net(kind: String, data: Dictionary) -> void:
	match kind:
		"snap":
			if data.has("hq"):
				_apply_building(data)
		"hq.booth":
			_peer_looks[int(data["peer"])] = data["look"]
		"hq.toast":
			hud.message(str(data["text"]), 4.0)


## Colleagues and the elevator, as the host last described them.
func _apply_building(data: Dictionary) -> void:
	_apply_lift(data.get("lift", {}))
	var poses: Dictionary = data.get("hq", {})
	var ids: Array = Net.players.keys()
	ids.sort()
	for peer: int in _peers.keys():
		if not Net.players.has(peer):
			_peers[peer].queue_free()
			_peers.erase(peer)
			_peer_looks.erase(peer)
	for index: int in ids.size():
		var peer: int = ids[index]
		if peer == Net.my_id:
			continue
		if not _peers.has(peer):
			var avatar: RemoteAvatar = RemoteAvatar.new()
			world.add_child(avatar)
			avatar.setup(str(Net.players[peer]["name"]), Net.players[peer]["choice"])
			avatar.position = desk_position(mini(index, 3)) + BoothView.SEAT_OFFSET * Vector3(1, 0, 1)
			_peers[peer] = avatar
		var avatar: RemoteAvatar = _peers[peer]
		var seat: Vector3 = desk_position(mini(index, 3)) + Vector3(-1.05, 0, 0)
		var pose: PackedFloat32Array = poses.get(peer, PackedFloat32Array())
		var seated: bool = pose.is_empty() or (int(pose[4]) & 1) == 1
		if seated:
			# Colleagues in Classic mode are simply at their desks.
			avatar.visible = floor_id == "1"
			avatar.goal = seat
		else:
			avatar.visible = int(pose[3]) == _floor_index()
			avatar.goal = Vector3(pose[0], 0, pose[1])
		var at_break: bool = not pose.is_empty() and (int(pose[4]) & 2) == 2
		avatar._label.text = str(Net.players[peer]["name"]) + ("\nON BREAK" if at_break else "")
		_show_peer_visitor(peer, desk_position(mini(index, 3)))


func _show_peer_visitor(peer: int, desk: Vector3) -> void:
	var look: Dictionary = _peer_looks.get(peer, {})
	var sprite: Sprite3D = _peer_visitors.get(peer)
	if look.is_empty() or floor_id != "1":
		if sprite != null:
			sprite.visible = false
		return
	if sprite == null:
		sprite = Sprite3D.new()
		sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		sprite.pixel_size = BoothView.PIXEL
		world.add_child(sprite)
		_peer_visitors[peer] = sprite
	sprite.texture = PortraitPainter.texture(look)
	sprite.position = desk + Vector3(BoothView.STAND_X, 32.0 * BoothView.PIXEL, 0)
	sprite.visible = true


## The host owns the elevator; each screen only shows the part it can see.
func _apply_lift(lift: Dictionary) -> void:
	if lift.is_empty() or floor_id == "EXT":
		return
	var phase: String = lift["state"]
	var car: String = lift["floor"]
	_lift = lift.duplicate()
	if phase == "moving" and in_car():
		_riding = true
	# Anyone standing in the car goes where it goes, even if the trip itself
	# fell between two updates.
	if phase != "moving" and car != floor_id and (_riding or in_car()):
		load_floor(car)
	if phase != "moving":
		_riding = false
	elevator.floor_id = car
	var here: bool = car == floor_id or _riding
	elevator.door_open = float(lift["door"]) if here and phase != "moving" else 0.0
	elevator.state = "moving" if phase == "moving" else ("closed" if elevator.door_open <= 0.0 else "open")
	elevator.target = ""
	elevator._set_display(car + ("" if phase != "moving" else " > " + str(lift["target"])))
