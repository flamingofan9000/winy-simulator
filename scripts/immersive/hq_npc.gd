class_name HQNpc
extends Node3D
## A colleague with somewhere to be. They walk the floor's grid routes, stop,
## do something and move on. Only the floor the player is on is simulated.

const SPEED: float = 1.7

var id: String = ""
var display_name: String = ""
var floor_map: HQFloor
var rooms: Array = []
var stationary: bool = false
var carrying: bool = false
var spot: Dictionary = {}

var _sprite: Sprite3D
var _bubble: Label3D
var _frames: Array[ImageTexture] = []
var _path: PackedVector3Array = []
var _wait: float = 0.0
var _step: int = 0
var _animation: float = 0.0
var _bubble_time: float = 0.0
var _chatter: float = 8.0
var _lines: Array = []


func setup(map: HQFloor, data: Dictionary, day: int, at: Vector3) -> void:
	floor_map = map
	id = str(data["id"])
	name = "Npc_" + id
	display_name = str(data["name"])
	rooms = data.get("rooms", [])
	stationary = bool(data.get("stationary", false))
	carrying = bool(data.get("carry", false))
	_lines = Cast.lines(data, day)
	for step: int in 2:
		_frames.append(ImageTexture.create_from_image(PortraitPainter.paint(Cast.look(data), "neutral", step)))
	_sprite = Sprite3D.new()
	_sprite.texture = _frames[0]
	_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_sprite.pixel_size = 0.027
	_sprite.position.y = 0.87
	add_child(_sprite)
	var tag: Label3D = Label3D.new()
	tag.text = display_name
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.pixel_size = 0.004
	tag.font_size = 36
	tag.outline_size = 8
	tag.position.y = 1.85
	add_child(tag)
	_bubble = Label3D.new()
	_bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bubble.pixel_size = 0.004
	_bubble.font_size = 34
	_bubble.outline_size = 10
	_bubble.width = 520.0
	_bubble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bubble.modulate = Color("#fff3b0")
	_bubble.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_bubble.offset = Vector2(0, 40)
	_bubble.position.y = 1.95
	_bubble.visible = false
	add_child(_bubble)
	if carrying:
		var papers: MeshInstance3D = MeshInstance3D.new()
		var box: BoxMesh = BoxMesh.new()
		box.size = Vector3(0.34, 0.12, 0.34)
		var material: StandardMaterial3D = StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = Color("#f4f0e0")
		box.material = material
		papers.mesh = box
		papers.position = Vector3(0, 0.95, 0.28)
		add_child(papers)
	position = at
	_wait = randf_range(0.5, 4.0)
	_chatter = randf_range(6.0, 30.0)


## What they say when spoken to.
func talk() -> String:
	if _lines.is_empty():
		return "..."
	var line: String = _lines[_step % _lines.size()]
	_step += 1
	say(line)
	_wait = maxf(_wait, 4.0)
	_path.clear()
	return line


func say(line: String) -> void:
	_bubble.text = line
	_bubble.visible = true
	_bubble_time = maxf(3.0, line.length() * 0.07)


func _process(delta: float) -> void:
	_bubble_time -= delta
	if _bubble_time <= 0.0:
		_bubble.visible = false
	_chatter -= delta
	if _chatter <= 0.0:
		_chatter = randf_range(25.0, 60.0)
		if not _lines.is_empty() and not _bubble.visible:
			say(_lines[randi() % _lines.size()])
	var moving: bool = false
	if not _path.is_empty():
		var next: Vector3 = _path[0]
		var to: Vector3 = next - position
		to.y = 0.0
		if to.length() < 0.12:
			_path.remove_at(0)
			if _path.is_empty():
				_wait = randf_range(3.0, 11.0)
		else:
			position += to.normalized() * minf(SPEED * delta, to.length())
			moving = true
			_open_doors()
	elif not stationary and not rooms.is_empty():
		_wait -= delta
		if _wait <= 0.0:
			_wander()
	if not spot.is_empty():
		spot["position"] = position + Vector3(0, 1.1, 0)
	_animation += delta * (6.0 if moving else 0.0)
	_sprite.texture = _frames[int(_animation) % 2 if moving else 0]


func _wander() -> void:
	var room: String = rooms[randi() % rooms.size()]
	_path = floor_map.route(position, floor_map.room_spot(room, randi() % 997))
	if _path.is_empty():
		_wait = 3.0


func _open_doors() -> void:
	for door: HQDoor in floor_map.doors.values():
		if not door.locked and not door.is_open and door.position.distance_to(position) < 1.7:
			door.open()
