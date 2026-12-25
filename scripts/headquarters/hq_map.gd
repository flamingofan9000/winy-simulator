class_name HeadquartersMap
extends Node3D
## Winy Company headquarters, built from a grid: geometry, collision, doors,
## terminals, furniture and the navigation mesh. Security cameras and the last
## shift look at the same building.

const WIDTH: int = 32
const DEPTH: int = 25
const CELL: float = 3.0
const HEIGHT: float = 3.2
const SUB: int = 3
const SURFACE: Shader = preload("res://scripts/headquarters/surface.gdshader")

## name -> [rect, wall texture, floor texture, light level]
const ROOMS: Dictionary = {
	"Verification Office": [Rect2i(1, 17, 7, 7), "wall_office", "floor_wood", 0.95],
	"Break Room": [Rect2i(1, 10, 7, 6), "wall_office", "floor_tile", 0.85],
	"Security HQ": [Rect2i(1, 3, 7, 6), "wall_security", "floor_metal", 0.75],
	"Main Hall": [Rect2i(9, 1, 2, 23), "wall_logo", "floor_tile", 0.85],
	"Employee Cubicles": [Rect2i(12, 12, 9, 10), "wall_cubicle", "floor_carpet", 0.85],
	"Server Room": [Rect2i(12, 3, 9, 8), "wall_server", "floor_metal", 0.7],
	"North Corridor": [Rect2i(11, 1, 14, 1), "wall_maint", "floor_tile", 0.7],
	"South Corridor": [Rect2i(11, 23, 12, 1), "wall_maint", "floor_tile", 0.7],
	"Maintenance": [Rect2i(22, 3, 1, 19), "wall_maint", "floor_concrete", 0.65],
	"Storage": [Rect2i(24, 17, 7, 7), "wall_maint", "floor_concrete", 0.6],
	"WinyOS Development Lab": [Rect2i(24, 11, 7, 5), "wall_lab", "floor_tile", 0.6],
	"Executive Offices": [Rect2i(24, 5, 7, 5), "wall_exec", "floor_wood", 0.8],
	"CEO's Office": [Rect2i(26, 1, 5, 3), "wall_exec", "floor_carpet", 0.8],
	"Closet 43": [Rect2i(1, 1, 3, 1), "wall_lab", "floor_concrete", 0.5],
}
## id -> cell
const DOORS: Dictionary = {
	"office_hall": Vector2i(8, 20), "break_hall": Vector2i(8, 13), "security_hall": Vector2i(8, 6),
	"office_break": Vector2i(3, 16), "break_security": Vector2i(4, 9), "cubicles_hall": Vector2i(11, 17),
	"server_hall": Vector2i(11, 6), "server_north": Vector2i(16, 2), "cubicles_south": Vector2i(16, 22),
	"maint_cubicles": Vector2i(21, 15), "maint_server": Vector2i(21, 8), "maint_south": Vector2i(22, 22),
	"maint_storage": Vector2i(23, 19), "maint_lab": Vector2i(23, 13), "maint_exec": Vector2i(23, 7),
	"maint_north": Vector2i(22, 2), "exec_ceo": Vector2i(28, 4), "north_ceo": Vector2i(25, 1),
	"storage_lab": Vector2i(27, 16), "closet": Vector2i(2, 2),
}
## id -> [cell, offset within the cell, room]
const TERMINALS: Dictionary = {
	"security": [Vector2i(2, 4), Vector2(0, -0.6), "Security HQ"],
	"cubicles": [Vector2i(19, 13), Vector2(0.6, 0), "Employee Cubicles"],
	"break": [Vector2i(2, 11), Vector2(-0.6, -0.6), "Break Room"],
	"server": [Vector2i(19, 4), Vector2(0.6, -0.6), "Server Room"],
	"lab": [Vector2i(29, 12), Vector2(0.6, 0), "WinyOS Development Lab"],
	"ceo": [Vector2i(29, 2), Vector2(0.6, 0), "CEO's Office"],
}
## [kind, cell, offset x, offset z, width, height, depth, tilt]
const PROPS: Array = [
	["desk", Vector2i(14, 14), 0.0, 0.0, 1.8, 0.8, 1.0, 0.0], ["desk", Vector2i(14, 17), 0.0, 0.0, 1.8, 0.8, 1.0, 0.0],
	["desk", Vector2i(14, 20), 0.0, 0.0, 1.8, 0.8, 1.0, 1.2], ["desk", Vector2i(18, 14), 0.0, 0.0, 1.8, 0.8, 1.0, 0.0],
	["desk", Vector2i(18, 17), 0.0, 0.0, 1.8, 0.8, 1.0, -0.9], ["desk", Vector2i(18, 20), 0.0, 0.0, 1.8, 0.8, 1.0, 0.0],
	["partition", Vector2i(16, 14), 0.0, 0.0, 0.3, 1.5, 3.0, 0.0], ["partition", Vector2i(16, 20), 0.0, 0.0, 0.3, 1.5, 3.0, 0.0],
	["rack", Vector2i(14, 4), 0.0, 0.0, 1.0, 2.4, 3.0, 0.0], ["rack", Vector2i(14, 5), 0.0, 0.0, 1.0, 2.4, 3.0, 0.0],
	["rack", Vector2i(14, 8), 0.0, 0.0, 1.0, 2.4, 3.0, 0.0], ["rack", Vector2i(17, 4), 0.0, 0.0, 1.0, 2.4, 3.0, 0.0],
	["rack", Vector2i(17, 8), 0.0, 0.0, 1.0, 2.4, 3.0, 0.0], ["rack", Vector2i(17, 9), 0.0, 0.0, 1.0, 2.4, 3.0, 0.0],
	["vending", Vector2i(7, 10), 0.6, -0.8, 1.2, 2.2, 0.9, 0.0], ["desk", Vector2i(4, 12), 0.0, 0.0, 1.8, 0.8, 1.8, 0.0],
	["desk", Vector2i(5, 14), 0.0, 0.0, 1.0, 0.6, 1.0, 1.57], ["desk", Vector2i(4, 5), 0.0, 0.0, 2.4, 0.9, 0.9, 0.0],
	["rack", Vector2i(6, 3), 0.0, -0.9, 2.0, 2.0, 0.8, 0.0], ["crate", Vector2i(26, 19), 0.0, 0.0, 1.6, 1.6, 1.6, 0.0],
	["crate", Vector2i(26, 20), 0.0, 0.0, 1.6, 1.6, 1.6, 0.0], ["crate", Vector2i(28, 22), 0.0, 0.0, 1.6, 2.2, 1.6, 0.0],
	["crate", Vector2i(29, 18), 0.0, 0.0, 1.4, 1.2, 1.4, 0.4], ["desk", Vector2i(26, 12), 0.0, 0.0, 1.8, 0.8, 1.0, 0.0],
	["desk", Vector2i(27, 14), 0.0, 0.0, 1.8, 0.8, 1.0, -1.3], ["desk", Vector2i(26, 7), 0.0, 0.0, 2.2, 0.9, 1.2, 0.0],
	["desk", Vector2i(29, 8), 0.0, 0.0, 1.4, 0.9, 1.2, 0.8], ["desk", Vector2i(27, 2), 0.0, 0.0, 2.0, 0.9, 1.2, 0.0],
]
const CAMERAS: Array = [
	["Main Hall", Vector2i(9, 22), Vector2i(9, 14)], ["Employee Cubicles", Vector2i(12, 21), Vector2i(16, 17)],
	["Server Room", Vector2i(12, 10), Vector2i(16, 6)], ["Break Room", Vector2i(7, 15), Vector2i(3, 12)],
	["Storage", Vector2i(24, 23), Vector2i(27, 20)], ["Executive Offices", Vector2i(24, 9), Vector2i(27, 6)],
]

## The layout being built. The Immersive floors supply their own.
var rooms: Dictionary = ROOMS
var door_cells: Dictionary = DOORS
var terminal_data: Dictionary = TERMINALS
var prop_data: Array = PROPS
var plant_spots: Array = [Vector2i(1, 17), Vector2i(7, 23), Vector2i(12, 12), Vector2i(20, 21), Vector2i(24, 5), Vector2i(30, 3)]

var camera_feed: bool = false
var doors: Dictionary = {}
var terminals: Dictionary = {}
var nav_region: NavigationRegion3D
var environment: Environment

var _floor: Dictionary = {}
var _materials: Array[ShaderMaterial] = []
var _room_materials: Dictionary = {}
var _wall_materials: Array[ShaderMaterial] = []
var _blocked: Array[Rect2] = []
var _flicker_time: float = 0.0
var _corruption: float = 0.0
var _riny_walls: bool = false


func build() -> void:
	_carve()
	_build_geometry()
	_build_collision()
	_build_doors()
	_build_terminals()
	_build_props()
	_build_office_desk()
	var world: WorldEnvironment = WorldEnvironment.new()
	environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.02, 0.02, 0.05)
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.02, 0.02, 0.05)
	environment.fog_density = 0.035
	world.environment = environment
	add_child(world)
	if not camera_feed:
		_build_navigation()


# ---------------------------------------------------------------- grid

func _carve() -> void:
	_floor.clear()
	for room: String in rooms:
		var rect: Rect2i = rooms[room][0]
		for y: int in range(rect.position.y, rect.end.y):
			for x: int in range(rect.position.x, rect.end.x):
				_floor[Vector2i(x, y)] = room
	for id: String in door_cells:
		_floor[door_cells[id]] = "Doorway"


func is_floor(cell: Vector2i) -> bool:
	return _floor.has(cell)


func floor_cells() -> Array:
	return _floor.keys()


func cell_center(cell: Vector2i, height: float = 0.0) -> Vector3:
	return Vector3((cell.x + 0.5) * CELL, height, (cell.y + 0.5) * CELL)


func world_to_cell(point: Vector3) -> Vector2i:
	return Vector2i(int(floorf(point.x / CELL)), int(floorf(point.z / CELL)))


func room_name_at(point: Vector3) -> String:
	return str(_floor.get(world_to_cell(point), ""))


func room_center(room: String) -> Vector3:
	var rect: Rect2i = rooms[room][0]
	return Vector3((rect.position.x + rect.size.x * 0.5) * CELL, 0.0, (rect.position.y + rect.size.y * 0.5) * CELL)


func camera_points() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for row: Array in CAMERAS:
		list.append({"name": row[0], "position": cell_center(row[1], HEIGHT - 0.35), "target": cell_center(row[2], 0.6)})
	return list


## A walkable spot at least `minimum` metres from `avoid`, preferring ones near `ideal` metres.
func spawn_point(avoid: Vector3, minimum: float, ideal: float) -> Vector3:
	var best: Vector3 = room_center("Main Hall")
	var best_score: float = INF
	for cell: Vector2i in _floor:
		var room: String = _floor[cell]
		if room == "Doorway" or room == "Closet 43" or room == "Maintenance":
			continue
		var point: Vector3 = cell_center(cell)
		if _inside_prop(Vector2(point.x, point.z), 0.8):
			continue
		var distance: float = point.distance_to(avoid)
		if distance < minimum:
			continue
		var score: float = absf(distance - ideal)
		if score < best_score:
			best_score = score
			best = point
	return best


# ---------------------------------------------------------------- geometry

func _material(texture_name: String, room: String, light: float) -> ShaderMaterial:
	var key: String = room + "|" + texture_name
	if not _room_materials.has(key):
		var material: ShaderMaterial = ShaderMaterial.new()
		material.shader = SURFACE
		material.set_shader_parameter("albedo_tex", load("res://assets/textures/%s.png" % texture_name))
		material.set_shader_parameter("room_light", light)
		material.set_meta("light", light)
		material.set_meta("room", room)
		material.set_meta("texture", texture_name)
		_room_materials[key] = material
		_materials.append(material)
		if texture_name.begins_with("wall"):
			_wall_materials.append(material)
	return _room_materials[key]


func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, shade: float) -> void:
	var corners: Array = [a, b, c, d]
	var uvs: Array = [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	for i: int in [0, 1, 2, 0, 2, 3]:
		var corner: Vector3 = corners[i]
		# A soft pool of light under each ceiling lamp.
		var lamp: float = 1.0 - clampf(Vector2(fposmod(corner.x, CELL * 2) - CELL, fposmod(corner.z, CELL * 2) - CELL).length() / (CELL * 1.6), 0.0, 1.0)
		var value: float = clampf(shade * (0.82 + lamp * 0.3), 0.0, 1.0)
		tool.set_color(Color(value, value, value))
		tool.set_uv(uvs[i])
		tool.add_vertex(corner)


func _build_geometry() -> void:
	var tools: Dictionary = {}
	for cell: Vector2i in _floor:
		var room: String = _floor[cell]
		var owner_room: String = room
		if room == "Doorway":
			for offset: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var neighbour: String = str(_floor.get(cell + offset, ""))
				if rooms.has(neighbour):
					owner_room = neighbour
					break
		var info: Array = rooms[owner_room]
		var light: float = info[3]
		var x0: float = cell.x * CELL
		var x1: float = x0 + CELL
		var z0: float = cell.y * CELL
		var z1: float = z0 + CELL
		var floor_tool: SurfaceTool = _tool(tools, _material(info[2], owner_room, light))
		_quad(floor_tool, Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1), 0.9)
		var lamp: bool = cell.x % 2 == 1 and cell.y % 2 == 1
		var ceiling_tool: SurfaceTool = _tool(tools, _material("ceiling_lamp" if lamp else "ceiling", owner_room, light))
		_quad(ceiling_tool, Vector3(x0, HEIGHT, z0), Vector3(x1, HEIGHT, z0), Vector3(x1, HEIGHT, z1), Vector3(x0, HEIGHT, z1), 0.95 if lamp else 0.6)
		var sides: Array = [
			[Vector2i.UP, Vector3(x0, HEIGHT, z0), Vector3(x1, HEIGHT, z0), Vector3(x1, 0, z0), Vector3(x0, 0, z0), 1.0],
			[Vector2i.DOWN, Vector3(x1, HEIGHT, z1), Vector3(x0, HEIGHT, z1), Vector3(x0, 0, z1), Vector3(x1, 0, z1), 1.0],
			[Vector2i.LEFT, Vector3(x0, HEIGHT, z1), Vector3(x0, HEIGHT, z0), Vector3(x0, 0, z0), Vector3(x0, 0, z1), 0.76],
			[Vector2i.RIGHT, Vector3(x1, HEIGHT, z0), Vector3(x1, HEIGHT, z1), Vector3(x1, 0, z1), Vector3(x1, 0, z0), 0.76],
		]
		for side: Array in sides:
			if not _floor.has(cell + (side[0] as Vector2i)):
				var wall: String = info[1]
				if wall == "wall_logo" and (cell.x + cell.y) % 5 != 0:
					wall = "wall_office"
				_quad(_tool(tools, _material(wall, owner_room, light)), side[1], side[2], side[3], side[4], side[5])
	for material: ShaderMaterial in tools:
		var instance: MeshInstance3D = MeshInstance3D.new()
		instance.mesh = (tools[material] as SurfaceTool).commit()
		instance.material_override = material
		add_child(instance)


func _tool(tools: Dictionary, material: ShaderMaterial) -> SurfaceTool:
	if not tools.has(material):
		var tool: SurfaceTool = SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tools[material] = tool
	return tools[material]


func _add_box_collider(body: StaticBody3D, center: Vector3, size: Vector3) -> void:
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = center
	body.add_child(shape)


## Wall cells that touch the floor, merged into long boxes row by row.
func _build_collision() -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "Walls"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	for y: int in DEPTH:
		var start: int = -1
		for x: int in WIDTH + 1:
			var solid: bool = x < WIDTH and not _floor.has(Vector2i(x, y)) and _touches_floor(Vector2i(x, y))
			if solid and start < 0:
				start = x
			elif not solid and start >= 0:
				var length: int = x - start
				_add_box_collider(body, Vector3((start + length * 0.5) * CELL, HEIGHT * 0.5, (y + 0.5) * CELL), Vector3(length * CELL, HEIGHT, CELL))
				start = -1


func _touches_floor(cell: Vector2i) -> bool:
	for dx: int in [-1, 0, 1]:
		for dy: int in [-1, 0, 1]:
			if _floor.has(cell + Vector2i(dx, dy)):
				return true
	return false


func _build_doors() -> void:
	for id: String in door_cells:
		var cell: Vector2i = door_cells[id]
		var along_x: bool = _floor.has(cell + Vector2i.LEFT) and _floor.has(cell + Vector2i.RIGHT)
		var door: HQDoor = HQDoor.new()
		add_child(door)
		var hidden: bool = id == "closet"
		door.setup(id, along_x, load("res://assets/textures/%s.png" % ("wall_security" if hidden else "door")), hidden)
		door.position = cell_center(cell)
		doors[id] = door
	if not doors.has("north_ceo"):
		return
	# Shortcuts open from the far side first.
	(doors["north_ceo"] as HQDoor).shortcut = true
	(doors["north_ceo"] as HQDoor).opens_from = Vector3.RIGHT
	(doors["storage_lab"] as HQDoor).shortcut = true
	(doors["storage_lab"] as HQDoor).opens_from = Vector3.FORWARD
	(doors["break_security"] as HQDoor).malfunctioning = true
	(doors["cubicles_south"] as HQDoor).malfunctioning = true


func _build_terminals() -> void:
	for id: String in terminal_data:
		var row: Array = terminal_data[id]
		var terminal: HQTerminal = HQTerminal.new()
		add_child(terminal)
		terminal.setup(id, row[2])
		var offset: Vector2 = row[1]
		terminal.position = cell_center(row[0]) + Vector3(offset.x, 0, offset.y)
		terminals[id] = terminal
		_blocked.append(Rect2(terminal.position.x - 0.5, terminal.position.z - 0.35, 1.0, 0.7))


func _prop_material(texture_name: String, tint: Color = Color(0.78, 0.78, 0.78)) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if not texture_name.is_empty():
		material.albedo_texture = load("res://assets/textures/%s.png" % texture_name)
	material.albedo_color = tint
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	material.uv1_scale = Vector3(3, 2, 1)
	return material


func add_box(center: Vector3, size: Vector3, material: Material, rotation_y: float = 0.0) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = center
	instance.rotation.y = rotation_y
	add_child(instance)
	return instance


func _build_props() -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "Furniture"
	body.collision_layer = 1
	add_child(body)
	var materials: Dictionary = {
		"desk": _prop_material("desk"), "partition": _prop_material("wall_cubicle"), "rack": _prop_material("rack"),
		"vending": _prop_material("vending"), "crate": _prop_material("crate"),
	}
	var monitor: StandardMaterial3D = _prop_material("terminal_off")
	monitor.uv1_scale = Vector3(3, 2, 1)
	for row: Array in prop_data:
		var at: Vector3 = cell_center(row[1]) + Vector3(row[2], 0, row[3])
		var size: Vector3 = Vector3(row[4], row[5], row[6])
		var tilt: float = row[7]
		var instance: MeshInstance3D = add_box(at + Vector3(0, size.y * 0.5, 0), size, materials[row[0]], 0.0)
		var footprint: Vector3 = size
		if absf(tilt) > 0.01:
			# Knocked over: tip it on its side.
			instance.rotation = Vector3(tilt, tilt * 0.4, 0)
			instance.position.y = size.z * 0.4
			footprint = Vector3(size.x, size.y, size.z)
		elif row[0] == "desk":
			var screen: MeshInstance3D = add_box(at + Vector3(0, size.y + 0.28, 0), Vector3(0.7, 0.5, 0.12), monitor)
			screen.rotation.y = float(row[1].x % 3) * 0.4 - 0.4
		_add_box_collider(body, at + Vector3(0, footprint.y * 0.5, 0), footprint)
		_blocked.append(Rect2(at.x - footprint.x * 0.5, at.z - footprint.z * 0.5, footprint.x, footprint.z))
	for spot: Vector2i in plant_spots:
		var plant: Sprite3D = Sprite3D.new()
		plant.texture = load("res://assets/sprites/plant.png")
		plant.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		plant.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		plant.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		plant.pixel_size = 0.03
		plant.position = cell_center(spot, 0.72) + Vector3(-0.8, 0, -0.8)
		add_child(plant)


## The desk the player has worked at all along, seen from the other side of the screen.
func _build_office_desk() -> void:
	var center: Vector3 = cell_center(Vector2i(5, 20))
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 1
	add_child(body)
	add_box(center + Vector3(0, 0.45, 0), Vector3(1.2, 0.9, 3.4), _prop_material("desk", Color.WHITE))
	_add_box_collider(body, center + Vector3(0, 0.6, 0), Vector3(1.2, 1.2, 3.4))
	_blocked.append(Rect2(center.x - 0.6, center.z - 1.7, 1.2, 3.4))
	add_box(center + Vector3(0.25, 1.25, -0.9), Vector3(0.12, 0.7, 0.95), _prop_material("", Color("#b8b2a0")))
	var screen: Sprite3D = Sprite3D.new()
	screen.name = "DeskScreen"
	screen.texture = load("res://assets/textures/terminal_bad.png")
	screen.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	screen.pixel_size = 0.026
	screen.position = center + Vector3(0.18, 1.27, -0.9)
	screen.rotation.y = -PI / 2
	add_child(screen)
	add_box(center + Vector3(-0.25, 0.92, 0.15), Vector3(0.55, 0.03, 0.75), _prop_material("", Color("#f4f0e0")))
	var colours: Array = ["#2f8f4e", "#b0302c", "#2b5fb0", "#565b66"]
	for i: int in 4:
		add_box(center + Vector3(-0.3, 1.02, 0.75 + i * 0.22), Vector3(0.16, 0.22, 0.14), _prop_material("", Color(colours[i])))
	add_box(center + Vector3(0.1, 0.94, 0.5), Vector3(0.3, 0.08, 0.3), _prop_material("", Color("#3f6f68")))
	add_box(center + Vector3(-0.2, 0.92, -0.45), Vector3(0.3, 0.02, 0.45), _prop_material("", Color("#dfe6f4")))
	var sign_text: Label3D = Label3D.new()
	sign_text.text = "VERIFICATION\nPlease show your face"
	sign_text.font_size = 48
	sign_text.pixel_size = 0.006
	sign_text.modulate = Color("#2b3a6b")
	sign_text.position = Vector3(8.0 * CELL - 0.05, 2.45, (18.4 + 0.5) * CELL)
	sign_text.rotation.y = -PI / 2
	add_child(sign_text)
	var booth_window: MeshInstance3D = add_box(Vector3(8.0 * CELL - 0.04, 1.6, (22.0 + 0.5) * CELL), Vector3(0.06, 1.3, 2.4), _prop_material("", Color("#5d7f8c")))
	booth_window.name = "BoothWindow"


# ---------------------------------------------------------------- navigation

func _inside_prop(point: Vector2, margin: float) -> bool:
	for rect: Rect2 in _blocked:
		if rect.grow(margin).has_point(point):
			return true
	return false


func _touches_prop(area: Rect2, margin: float) -> bool:
	for rect: Rect2 in _blocked:
		if rect.grow(margin).intersects(area):
			return true
	return false


## Floor split into one-metre squares, shrunk away from walls so paths keep clear.
func _build_navigation() -> void:
	var step: float = CELL / SUB
	var open: Dictionary = {}
	for cell: Vector2i in _floor:
		for i: int in SUB:
			for j: int in SUB:
				open[Vector2i(cell.x * SUB + i, cell.y * SUB + j)] = true
	var mesh: NavigationMesh = NavigationMesh.new()
	var vertices: PackedVector3Array = []
	var lookup: Dictionary = {}
	var polygons: Array[PackedInt32Array] = []
	for square: Vector2i in open:
		var walled: bool = false
		for dx: int in [-1, 0, 1]:
			for dy: int in [-1, 0, 1]:
				if not open.has(square + Vector2i(dx, dy)):
					walled = true
		# Paths keep more than Riny's radius away from furniture.
		if walled or _touches_prop(Rect2(Vector2(square) * step, Vector2(step, step)), 0.5):
			continue
		var polygon: PackedInt32Array = []
		for corner: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
			var key: Vector2i = square + corner
			if not lookup.has(key):
				lookup[key] = vertices.size()
				vertices.append(Vector3(key.x * step, 0.0, key.y * step))
			polygon.append(int(lookup[key]))
		polygons.append(polygon)
	mesh.vertices = vertices
	for polygon: PackedInt32Array in polygons:
		mesh.add_polygon(polygon)
	nav_region = NavigationRegion3D.new()
	nav_region.navigation_mesh = mesh
	add_child(nav_region)


# ---------------------------------------------------------------- mood

func set_corruption(level: float) -> void:
	_corruption = level
	for material: ShaderMaterial in _materials:
		material.set_shader_parameter("corruption", level * 0.6 if SettingsManager.flag("reduced_flashing") else level)
		material.set_shader_parameter("tint", Color.WHITE.lerp(Color(1.0, 0.62, 0.72), level))
	if environment != null:
		var fog: Color = Color(0.02, 0.02, 0.05).lerp(Color(0.14, 0.01, 0.06), level)
		environment.fog_light_color = fog
		environment.background_color = fog
		for material: ShaderMaterial in _materials:
			material.set_shader_parameter("fog_color", fog)


## Repaints walls with the intruder's monogram.
func set_riny_walls(enabled: bool) -> void:
	_riny_walls = enabled
	var index: int = 0
	for material: ShaderMaterial in _wall_materials:
		index += 1
		var original: String = material.get_meta("texture")
		var texture: String = "wall_riny" if enabled and index % 2 == 0 else original
		material.set_shader_parameter("albedo_tex", load("res://assets/textures/%s.png" % texture))


func _process(delta: float) -> void:
	_flicker_time += delta
	var calm: bool = SettingsManager.flag("reduced_flashing")
	var index: int = 0
	for material: ShaderMaterial in _materials:
		var room: String = material.get_meta("room")
		var base: float = material.get_meta("light")
		var value: float = base
		if room in ["Maintenance", "Storage", "Server Room", "WinyOS Development Lab"] or _corruption > 0.6:
			var pulse: float = sin(_flicker_time * 9.0 + room.length()) * sin(_flicker_time * 3.7 + room.length() * 2.0)
			if calm:
				value = base * (1.0 + pulse * 0.04)
			else:
				value = base * (0.55 if pulse > 0.72 else 1.0)
			if _corruption > 0.6:
				value *= 0.85 + 0.2 * sin(_flicker_time * 1.6 + room.length())
		material.set_shader_parameter("room_light", value)
		index += 1
