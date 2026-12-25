class_name Elevator
extends Node3D
## The one elevator car. It never moves in the world: the floor around it is
## exchanged while the doors are shut, so nobody can be left in a loading gap.

signal arrived(floor_id: String)
signal pressed(floor_id: String)

const DOOR_X: float = 11.0 * HeadquartersMap.CELL
const Z0: float = 20.0 * HeadquartersMap.CELL
const DOOR_TIME: float = 0.9
## Inside buttons, in panel order.
const BUTTONS: Array[String] = ["5", "4", "3", "2", "1", "G", "B", "6", "HELP"]

var floor_id: String = "G"
var target: String = ""
## "closed", "opening", "open", "closing" or "moving".
var state: String = "closed"
var door_open: float = 0.0
## Tests shorten travel.
var pace: float = 1.0
## Set in a shared session: the host says what the car does.
var remote: bool = false
var six_offered: bool = false
var locked_to_six: bool = false
## Returns true while somebody stands in the doorway.
var doorway_blocked: Callable
var player_inside: Callable

var music: AudioStreamPlayer
var passenger: Sprite3D
var button_positions: Dictionary = {}

var _panels: Array[MeshInstance3D] = []
var _collider: CollisionShape3D
var _outside: Label3D
var _inside: Label3D
var _lamps: Dictionary = {}
var _six_parts: Array[Node3D] = []
var _timer: float = 0.0
var _travel: float = 0.0
var _from: String = "G"
var _idle_shut: float = 0.0
var _glitch: String = ""
var _glitch_time: float = 0.0


func _ready() -> void:
	for side: int in 2:
		var panel: MeshInstance3D = _box(Vector3(DOOR_X + 0.1, 1.6, Z0 + 0.75 + side * 1.5), Vector3(0.1, 3.2, 1.5), "#9aa0a8")
		(panel.material_override as StandardMaterial3D).albedo_texture = load("res://assets/textures/door.png")
		_panels.append(panel)
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = HQDoor.LAYER_DOORS
	body.collision_mask = 0
	_collider = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(0.24, 3.2, 3.0)
	_collider.shape = shape
	_collider.position = Vector3(DOOR_X + 0.1, 1.6, Z0 + 1.5)
	body.add_child(_collider)
	add_child(body)
	# Frame, call button and displays.
	_box(Vector3(DOOR_X - 0.04, 2.9, Z0 + 1.5), Vector3(0.08, 0.55, 3.0), "#4a4f58")
	_box(Vector3(DOOR_X - 0.05, 1.25, Z0 - 0.3), Vector3(0.06, 0.45, 0.3), "#c9a227")
	_box(Vector3(DOOR_X - 0.09, 1.25, Z0 - 0.3), Vector3(0.04, 0.12, 0.12), "#b0302c")
	_outside = _label("G", Vector3(DOOR_X - 0.1, 2.9, Z0 + 1.5), -PI / 2, 56)
	_inside = _label("G", Vector3(DOOR_X + 0.18, 2.9, Z0 + 1.5), PI / 2, 56)
	_box(Vector3(DOOR_X + 0.16, 2.9, Z0 + 1.5), Vector3(0.02, 0.4, 1.2), "#12161f")
	_build_buttons()
	passenger = Sprite3D.new()
	passenger.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	passenger.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	passenger.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	passenger.pixel_size = 0.027
	passenger.position = Vector3(DOOR_X + 2.3, 0.87, Z0 + 0.6)
	passenger.visible = false
	add_child(passenger)
	music = AudioStreamPlayer.new()
	music.bus = "Music"
	music.stream = AudioManager.stream("res://assets/music/elevator.wav", true)
	music.volume_db = -8.0
	add_child(music)


func _box(at: Vector3, size: Vector3, color: String) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(color)
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	add_child(instance)
	return instance


func _label(text: String, at: Vector3, turn: float, size: int, color: Color = Color("#ff7a5a")) -> Label3D:
	var label: Label3D = Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = 0.005
	label.modulate = color
	label.position = at
	label.rotation.y = turn
	add_child(label)
	return label


func _build_buttons() -> void:
	var east: float = DOOR_X + HeadquartersMap.CELL - 0.05
	_box(Vector3(east, 1.45, Z0 + 1.5), Vector3(0.06, 1.35, 0.9), "#c9c3b0")
	for i: int in BUTTONS.size():
		var id: String = BUTTONS[i]
		# Two columns, top floor first; 6 and the help button sit underneath.
		var at: Vector3 = Vector3(east - 0.05, 1.95 - (i / 2) * 0.25, Z0 + 1.32 + (i % 2) * 0.36)
		button_positions[id] = at
		var cap: MeshInstance3D = _box(at, Vector3(0.05, 0.17, 0.26), "#8a909a")
		var label: Label3D = _label("CALL" if id == "HELP" else id, at + Vector3(-0.035, 0, 0), -PI / 2, 30 if id == "HELP" else 40, Color("#12161f"))
		_lamps[id] = cap
		if id == "6":
			_six_parts = [cap, label]
	offer_six(false)


func offer_six(value: bool) -> void:
	six_offered = value
	for part: Node3D in _six_parts:
		part.visible = value


func index_of(id: String) -> int:
	return 7 if id == "6" else FloorData.ORDER.find(id)


func button_label(id: String) -> String:
	match id:
		"HELP":
			return "Emergency call button"
		"6":
			return "6  -  MANAGEMENT"
	return "%s  -  %s" % [id, FloorData.NAMES[id]]


## A button was used, inside or outside.
func press(id: String) -> void:
	AudioManager.sfx("click", 1.4)
	if id == "HELP":
		AudioManager.announce("Intercom: Help is on the way. Help is Gary. Doors opening.", 1.0, 3.0)
	pressed.emit(id)
	if not remote:
		request(floor_id if id == "HELP" else id)


func request(id: String) -> void:
	if state == "moving":
		return
	if locked_to_six and id != "6" and id != floor_id:
		AudioManager.sfx("door_locked")
		return
	if id == floor_id:
		open()
		return
	target = id
	if _lamps.has(id):
		(_lamps[id].material_override as StandardMaterial3D).albedo_color = Color("#ffe27a")
	if state == "closed":
		_depart()
	else:
		state = "closing"


func open() -> void:
	if state != "open" and state != "opening" and state != "moving":
		state = "opening"
		AudioManager.sfx("door", 1.3, -8.0)
	elif state == "open":
		_timer = 0.0


## Put the car on a floor without travelling (scene entry).
func park(id: String, opened: bool = false) -> void:
	floor_id = id
	target = ""
	state = "open" if opened else "closed"
	door_open = 1.0 if opened else 0.0
	_timer = 0.0
	_apply_doors()
	_show_floor(id)


func _depart() -> void:
	state = "moving"
	_from = floor_id
	_travel = (1.0 + 0.55 * absf(index_of(target) - index_of(floor_id))) * pace
	_timer = 0.0


func _inside_now() -> bool:
	return player_inside.is_valid() and bool(player_inside.call())


func _blocked() -> bool:
	return doorway_blocked.is_valid() and bool(doorway_blocked.call())


func _process(delta: float) -> void:
	# In a shared session the host's state is copied in instead.
	if not remote:
		_animate(delta)
	_apply_doors()
	_update_music(delta)
	if _glitch_time > 0.0:
		_glitch_time -= delta
		if _glitch_time <= 0.0:
			_glitch = ""
			_show_floor(floor_id)


func _animate(delta: float) -> void:
	match state:
		"opening":
			door_open = minf(1.0, door_open + delta / (DOOR_TIME * pace))
			if door_open >= 1.0:
				state = "open"
				_timer = 0.0
		"open":
			_timer += delta
			if target != "" and target != floor_id:
				state = "closing"
			elif _timer > 7.0 and not _inside_now() and not _blocked():
				state = "closing"
		"closing":
			if _blocked():
				state = "opening"
				return
			door_open = maxf(0.0, door_open - delta / (DOOR_TIME * pace))
			if door_open <= 0.0:
				state = "closed"
				_idle_shut = 0.0
				if target != "" and not remote:
					_depart()
		"moving":
			_timer += delta
			var from: int = index_of(_from)
			var to: int = index_of(target)
			var at: int = int(round(lerpf(from, to, clampf(_timer / maxf(0.01, _travel), 0.0, 1.0))))
			if _glitch.is_empty():
				_set_display(("6" if at == 7 else FloorData.ORDER[clampi(at, 0, 6)]) + (" ^" if to > from else " v"))
			if _timer >= _travel and not remote:
				finish(target)
		"closed":
			# Never leave anybody shut in: an idle car with a passenger opens.
			if _inside_now() and not remote:
				_idle_shut += delta
				if _idle_shut > 1.5 * pace:
					open()


## The car reaches a floor; the building is swapped before the doors move.
func finish(id: String) -> void:
	floor_id = id
	target = ""
	state = "closed"
	for lamp: MeshInstance3D in _lamps.values():
		(lamp.material_override as StandardMaterial3D).albedo_color = Color("#8a909a")
	_show_floor(id)
	arrived.emit(id)
	AudioManager.sfx("notify", 1.5, -4.0)
	state = "opening"


func _apply_doors() -> void:
	_panels[0].position.z = Z0 + 0.75 - door_open * 1.42
	_panels[1].position.z = Z0 + 2.25 + door_open * 1.42
	_collider.disabled = door_open > 0.6


func _show_floor(id: String) -> void:
	_set_display(id)


func _set_display(text: String) -> void:
	_outside.text = text
	_inside.text = text


func glitch(kind: String, names: Array = []) -> void:
	_glitch = kind
	_glitch_time = 5.0
	match kind:
		"display":
			_set_display("#%&")
		"names":
			_set_display(str(names[randi() % names.size()]) if not names.is_empty() else "WINY")
		"music":
			music.stream_paused = true
			_glitch_time = 8.0


func _update_music(delta: float) -> void:
	var wanted: bool = _inside_now()
	if wanted and not music.playing:
		music.play()
	elif not wanted and music.playing:
		music.stop()
	if _glitch != "music":
		music.stream_paused = false
