class_name HQFloor
extends HeadquartersMap
## One floor of the building in Immersive mode: the Day 16 map builder with a
## different layout, plus furniture, signs, things to use and walking routes.

var floor_id: String = "G"
var spots: Array[Dictionary] = []
var mood: Dictionary = {}

var _path: AStarGrid2D
var _paints: Dictionary = {}
var _flicker: float = 0.0


func setup(id: String, day_mood: Dictionary) -> void:
	floor_id = id
	name = "Floor_" + id
	mood = day_mood
	var data: Dictionary = FloorData.floor_data(id)
	rooms = data["rooms"]
	door_cells = data["doors"]
	terminal_data = {}
	prop_data = data["props"]
	plant_spots = data["plants"]
	# Skips the single navigation mesh; employees use the grid routes below.
	camera_feed = true
	build()
	for door_id: String in data["locked"]:
		(doors[door_id] as HQDoor).set_locked(true)
	for door_id: String in mood.get("closed", []):
		if doors.has(door_id):
			(doors[door_id] as HQDoor).set_locked(true)
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 1
	add_child(body)
	for row: Array in data["decor"]:
		_decorate(body, row)
	for row: Array in data["signs"]:
		add_sign(row[0], cell_center(row[1], float(row[5])) + Vector3(row[2], 0, row[3]), float(row[4]))
	for row: Array in data["spots"]:
		add_spot(row[0], cell_center(row[1], 1.2) + Vector3(row[2], 0, row[3]), row[4], row[5], row[6])
	set_corruption(float(mood.get("corruption", 0.0)))
	if mood.get("riny_walls", false):
		set_riny_walls(true)
	_build_paths()


func add_spot(id: String, at: Vector3, kind: String, label: String, data: Dictionary = {}, radius: float = 2.4) -> Dictionary:
	var spot: Dictionary = {"id": id, "position": at, "kind": kind, "label": label, "data": data, "radius": radius, "enabled": true}
	spots.append(spot)
	return spot


func remove_spot(id: String) -> void:
	for i: int in range(spots.size() - 1, -1, -1):
		if str(spots[i]["id"]) == id:
			spots.remove_at(i)


func spot(id: String) -> Dictionary:
	for entry: Dictionary in spots:
		if str(entry["id"]) == id:
			return entry
	return {}


func add_sign(text: String, at: Vector3, turn: float, size: int = 64, color: Color = Color("#1d2a55")) -> Label3D:
	var label: Label3D = Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = 0.006
	label.modulate = color
	label.outline_size = 10
	label.outline_modulate = Color(0.95, 0.93, 0.85)
	label.position = at
	label.rotation.y = turn
	add_child(label)
	return label


func paint(color: String) -> StandardMaterial3D:
	if not _paints.has(color):
		_paints[color] = _prop_material("", Color(color))
	return _paints[color]


func _part(at: Vector3, turn: float, offset: Vector3, size: Vector3, color: String) -> MeshInstance3D:
	return add_box(at + offset.rotated(Vector3.UP, turn), size, paint(color), turn)


func _block(body: StaticBody3D, at: Vector3, turn: float, size: Vector3) -> void:
	var flat: Vector3 = size
	if absf(sin(turn)) > 0.7:
		flat = Vector3(size.z, size.y, size.x)
	_add_box_collider(body, at + Vector3(0, flat.y * 0.5, 0), flat)
	_blocked.append(Rect2(at.x - flat.x * 0.5, at.z - flat.z * 0.5, flat.x, flat.z))


func _decorate(body: StaticBody3D, row: Array) -> void:
	var at: Vector3 = cell_center(row[1]) + Vector3(row[2], 0, row[3])
	var turn: float = row[4]
	match str(row[0]):
		"counter":
			_part(at, turn, Vector3(0, 0.55, 0), Vector3(3.2, 1.1, 0.8), "#7a5230")
			_part(at, turn, Vector3(0, 1.13, 0), Vector3(3.4, 0.07, 0.95), "#c9a227")
			_block(body, at, turn, Vector3(3.2, 1.2, 0.8))
		"sofa":
			_part(at, turn, Vector3(0, 0.3, 0), Vector3(2.2, 0.45, 0.8), "#2f6b63")
			_part(at, turn, Vector3(0, 0.8, 0.34), Vector3(2.2, 0.6, 0.2), "#275a54")
			_block(body, at, turn, Vector3(2.2, 0.7, 0.8))
		"table":
			_part(at, turn, Vector3(0, 0.75, 0), Vector3(1.4, 0.07, 0.9), "#d9c9a0")
			_part(at, turn, Vector3(0, 0.37, 0), Vector3(0.12, 0.74, 0.12), "#555b66")
			_block(body, at, turn, Vector3(1.4, 0.8, 0.9))
		"longtable":
			_part(at, turn, Vector3(0, 0.78, 0), Vector3(7.0, 0.1, 1.6), "#4d321c")
			for side: float in [-3.0, 3.0]:
				_part(at, turn, Vector3(side, 0.37, 0), Vector3(0.3, 0.74, 1.0), "#3a2614")
			_block(body, at, turn, Vector3(7.0, 0.85, 1.6))
		"chair":
			_part(at, turn, Vector3(0, 0.45, 0), Vector3(0.5, 0.08, 0.5), "#2b3a6b")
			_part(at, turn, Vector3(0, 0.82, -0.22), Vector3(0.5, 0.65, 0.07), "#2b3a6b")
			_part(at, turn, Vector3(0, 0.22, 0), Vector3(0.1, 0.44, 0.1), "#555b66")
		"bench":
			_part(at, turn, Vector3(0, 0.45, 0), Vector3(1.8, 0.12, 0.5), "#a9784a")
			_part(at, turn, Vector3(0, 0.2, 0), Vector3(1.5, 0.4, 0.14), "#555b66")
			_block(body, at, turn, Vector3(1.8, 0.5, 0.5))
		"gate":
			_part(at, turn, Vector3(0, 0.55, 0), Vector3(0.3, 1.1, 0.9), "#9aa0a8")
			_part(at, turn, Vector3(0, 1.14, 0), Vector3(0.34, 0.08, 0.94), "#35e0c8")
			_block(body, at, turn, Vector3(0.3, 1.2, 0.9))
		"terminal":
			_part(at, turn, Vector3(0, 0.55, 0), Vector3(0.8, 1.1, 0.45), "#b8b2a0")
			_part(at, turn, Vector3(0, 1.38, -0.02), Vector3(0.75, 0.6, 0.3), "#c9c3b0")
			_part(at, turn, Vector3(0, 1.4, 0.14), Vector3(0.6, 0.45, 0.02), "#1f6f78")
			_block(body, at, turn, Vector3(0.8, 1.7, 0.45))
		"cabinet":
			_part(at, turn, Vector3(0, 0.45, 0), Vector3(1.6, 0.9, 0.6), "#4d321c")
			_part(at, turn, Vector3(0, 1.4, 0), Vector3(1.5, 1.0, 0.5), "#8fb7c4")
			_part(at, turn, Vector3(0, 1.15, 0.27), Vector3(0.45, 0.45, 0.02), "#f2c29a")
			_block(body, at, turn, Vector3(1.6, 1.9, 0.6))
		"board":
			_part(at, turn, Vector3(0, 1.55, 0), Vector3(1.8, 1.1, 0.06), "#a9784a")
			for i: int in 5:
				_part(at, turn, Vector3(-0.6 + i * 0.3, 1.45 + 0.3 * (i % 2), 0.05), Vector3(0.24, 0.3, 0.01), ["#f4f0e0", "#ffe27a", "#bfe3ff", "#f4f0e0", "#ffb0a8"][i])
		"window":
			_part(at, turn, Vector3(0, 1.75, 0), Vector3(2.4, 1.5, 0.05), "#2b3a6b")
			_part(at, turn, Vector3(0, 1.75, 0.03), Vector3(2.2, 1.3, 0.02), str(mood.get("sky", "#9fd4ea")))
			for i: int in 5:
				_part(at, turn, Vector3(-0.88 + i * 0.44, 1.1 + 0.1 * ((i * 3) % 4), 0.05), Vector3(0.34, 0.2 * ((i * 3) % 4) + 0.2, 0.01), "#4a5670")
		"filing":
			_part(at, turn, Vector3(0, 0.75, 0), Vector3(0.7, 1.5, 0.55), "#7d8794")
			for i: int in 3:
				_part(at, turn, Vector3(0, 0.3 + i * 0.45, 0.29), Vector3(0.3, 0.05, 0.02), "#2a2a2e")
			_block(body, at, turn, Vector3(0.7, 1.5, 0.55))
		"locker":
			_part(at, turn, Vector3(0, 1.05, 0), Vector3(0.9, 2.1, 0.55), "#3b7fb0")
			_part(at, turn, Vector3(0.28, 1.1, 0.29), Vector3(0.05, 0.2, 0.02), "#c9a227")
			_block(body, at, turn, Vector3(0.9, 2.1, 0.55))
		"stall":
			for side: float in [-0.85, 0.85]:
				_part(at, turn, Vector3(side, 1.05, 0.2), Vector3(0.08, 1.9, 1.5), "#8fa5a0")
			_part(at, turn, Vector3(0, 0.25, 0.7), Vector3(0.5, 0.5, 0.55), "#f4f4f4")
			_part(at, turn, Vector3(0, 0.75, 0.94), Vector3(0.6, 0.55, 0.16), "#f4f4f4")
		"sink":
			_part(at, turn, Vector3(0, 0.82, -0.08), Vector3(0.6, 0.1, 0.34), "#f4f4f4")
			_part(at, turn, Vector3(0, 0.4, -0.1), Vector3(0.14, 0.8, 0.14), "#9aa0a8")
			_part(at, turn, Vector3(0, 1.0, -0.2), Vector3(0.08, 0.16, 0.08), "#9aa0a8")
			_block(body, at, turn, Vector3(0.8, 0.9, 0.5))
		"screenwall":
			for i: int in 6:
				var column: float = -1.3 + (i % 3) * 1.3
				var height: float = 1.35 + floorf(i / 3.0) * 0.8
				_part(at, turn, Vector3(column, height, 0), Vector3(1.15, 0.7, 0.12), "#2a2a2e")
				_part(at, turn, Vector3(column, height, 0.08), Vector3(1.0, 0.55, 0.02), "#2f6b63" if i != 4 else "#6b2f2f")
		"pod":
			_part(at, turn, Vector3(0, 0.2, 0), Vector3(1.0, 0.4, 0.9), "#555b66")
			_part(at, turn, Vector3(0, 2.3, 0), Vector3(1.0, 0.25, 0.9), "#555b66")
			var figure: Sprite3D = Sprite3D.new()
			figure.texture = PortraitPainter.texture(Catalog.character(["winy", "biny", "tiny", "winy_exe"][absi(int(at.x + at.z)) % 4]).look)
			figure.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			figure.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
			figure.pixel_size = 0.028
			figure.modulate = Color(0.55, 0.85, 0.85)
			figure.position = at + Vector3(0, 1.3, 0)
			figure.rotation.y = turn
			add_child(figure)
			_block(body, at, turn, Vector3(1.0, 2.4, 0.9))


## Floor 1 keeps a desk base in every booth; the live desk is added on top.
func _build_office_desk() -> void:
	if floor_id != "1":
		return
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 1
	add_child(body)
	for booth: Vector2i in FloorData.BOOTHS:
		var center: Vector3 = cell_center(booth)
		add_box(center + Vector3(0, 0.44, 0), Vector3(1.2, 0.88, 3.4), _prop_material("desk", Color.WHITE))
		_add_box_collider(body, center + Vector3(0, 0.7, 0), Vector3(1.2, 1.4, 3.4))
		_blocked.append(Rect2(center.x - 0.6, center.z - 1.7, 1.2, 3.4))
		# Posts and a rail where the booth glass used to be.
		for side: float in [-1.68, 1.68]:
			add_box(center + Vector3(0.62, 1.3, side), Vector3(0.08, 2.6, 0.08), paint("#4a4f58"))
		add_box(center + Vector3(0.62, 2.62, 0), Vector3(0.08, 0.08, 3.44), paint("#4a4f58"))


func booth_desk(booth: int) -> Vector3:
	return cell_center(FloorData.BOOTHS[clampi(booth, 0, FloorData.BOOTHS.size() - 1)])


# ---------------------------------------------------------------- routes

func _build_paths() -> void:
	_path = AStarGrid2D.new()
	_path.region = Rect2i(0, 0, WIDTH * SUB, DEPTH * SUB)
	_path.cell_size = Vector2.ONE * (CELL / SUB)
	_path.offset = _path.cell_size * 0.5
	_path.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_path.update()
	_path.fill_solid_region(_path.region, true)
	for cell: Vector2i in _floor:
		if str(_floor[cell]) == "Elevator":
			continue
		for i: int in SUB:
			for j: int in SUB:
				var square: Vector2i = Vector2i(cell.x * SUB + i, cell.y * SUB + j)
				var middle: Vector2 = (Vector2(square) + Vector2(0.5, 0.5)) * (CELL / SUB)
				if not _inside_prop(middle, 0.25):
					_path.set_point_solid(square, false)


func _square(point: Vector3) -> Vector2i:
	return Vector2i(int(floorf(point.x / (CELL / SUB))), int(floorf(point.z / (CELL / SUB))))


func walkable(point: Vector3) -> bool:
	var square: Vector2i = _square(point)
	return _path.region.has_point(square) and not _path.is_point_solid(square)


## Waypoints from one walkable spot to another; empty when there is no way.
func route(from: Vector3, to: Vector3) -> PackedVector3Array:
	var result: PackedVector3Array = []
	if not walkable(from) or not walkable(to):
		return result
	for point: Vector2 in _path.get_point_path(_square(from), _square(to)):
		result.append(Vector3(point.x, 0, point.y))
	return result


## Somewhere open inside a room, picked by a number so it can be repeated.
func room_spot(room: String, pick: int) -> Vector3:
	var rect: Rect2i = rooms[room][0]
	var open: Array[Vector3] = []
	for y: int in range(rect.position.y * SUB, rect.end.y * SUB):
		for x: int in range(rect.position.x * SUB, rect.end.x * SUB):
			if not _path.is_point_solid(Vector2i(x, y)):
				open.append(Vector3((x + 0.5) * CELL / SUB, 0, (y + 0.5) * CELL / SUB))
	if open.is_empty():
		return room_center(room)
	return open[posmod(pick * 7919, open.size())]


# ---------------------------------------------------------------- mood

func _process(delta: float) -> void:
	super(delta)
	var unreliable: Array = mood.get("flicker", [])
	if unreliable.is_empty() or SettingsManager.flag("reduced_flashing"):
		return
	_flicker += delta
	for material: ShaderMaterial in _materials:
		if unreliable.has(str(material.get_meta("room"))):
			var pulse: float = sin(_flicker * 11.0) * sin(_flicker * 4.3)
			material.set_shader_parameter("room_light", float(material.get_meta("light")) * (0.4 if pulse > 0.6 else 1.0))
