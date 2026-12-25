class_name HQExterior
extends Node3D
## Outside the front door: the building, a small car park and a street, all of
## it walled in. Fewer cars and lit windows appear as the story goes on.

const FRONT_Z: float = 0.0
const WIDTH: float = 30.0
const STOREY: float = 3.4

var spots: Array[Dictionary] = []
var doors: Dictionary = {}
var mood: Dictionary = {}
var cars: int = 0
var lit_windows: int = 0
var floors_shown: int = 0

var _sign: Label3D
var _silhouettes: Array[Sprite3D] = []
var _materials: Dictionary = {}
var _time: float = 0.0
var _evening: bool = false


func setup(day_mood: Dictionary, evening: bool, seed_value: int) -> void:
	mood = day_mood
	_evening = evening
	name = "Floor_EXT"
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value
	var sky: Color = Color(str(mood.get("sky", "#9fd4ea")))
	if evening:
		sky = sky.lerp(Color("#3a2a58"), 0.65)
	var environment: Environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = sky
	environment.fog_enabled = true
	environment.fog_light_color = sky
	environment.fog_density = 0.008
	var world: WorldEnvironment = WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 1
	add_child(body)
	_ground(body)
	_building(body, rng)
	_street(body, rng)
	if rng.randf() < 0.3 and int(mood.get("day", 1)) > 2:
		_rain(sky)
	_spot("front_door", Vector3(0, 1.4, FRONT_Z + 0.3), "front_door", "Enter Winy Industries")
	_spot("employee_door", Vector3(12.0, 1.4, FRONT_Z + 0.3), "front_door", "Employee entrance")
	_spot("bench_l", Vector3(-9.0, 0.8, 5.0), "seat", "Sit on the bench")
	_spot("sign", Vector3(0, 1.4, 14.0), "look_up", "Look up at the building")


func _spot(id: String, at: Vector3, kind: String, label: String) -> void:
	spots.append({"id": id, "position": at, "kind": kind, "label": label, "data": {}, "radius": 3.0, "enabled": true})


func spawn() -> Vector3:
	return Vector3(2.0, 0.0, 17.0)


func room_name_at(_point: Vector3) -> String:
	return "Outside"


func _flat(color: Color) -> StandardMaterial3D:
	var key: String = color.to_html()
	if not _materials.has(key):
		var material: StandardMaterial3D = StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = color
		_materials[key] = material
	return _materials[key]


func _shade(color: String, keep: bool = false) -> Color:
	var result: Color = Color(color)
	return result.darkened(0.45) if _evening and not keep else result


func _box(at: Vector3, size: Vector3, color: Color, body: StaticBody3D = null) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = _flat(color)
	instance.position = at
	add_child(instance)
	if body != null:
		var shape: CollisionShape3D = CollisionShape3D.new()
		var box: BoxShape3D = BoxShape3D.new()
		box.size = size
		shape.shape = box
		shape.position = at
		body.add_child(shape)
	return instance


func _text(text: String, at: Vector3, size: int, pixel: float, color: Color) -> Label3D:
	var label: Label3D = Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = pixel
	label.modulate = color
	label.outline_size = 16
	label.position = at
	add_child(label)
	return label


func _ground(body: StaticBody3D) -> void:
	_box(Vector3(0, -0.15, 16), Vector3(70, 0.3, 40), _shade("#8a8f96"))
	_box(Vector3(0, 0.005, 5), Vector3(46, 0.01, 9), _shade("#b9b3a2"))
	_box(Vector3(0, 0.006, 17), Vector3(46, 0.01, 13), _shade("#4a4d55"))
	_box(Vector3(0, 0.008, 29), Vector3(70, 0.01, 7), _shade("#2a2c33"))
	for i: int in 17:
		_box(Vector3(-32 + i * 4.0, 0.02, 29), Vector3(1.8, 0.01, 0.18), _shade("#e8d060"))
	for i: int in 9:
		_box(Vector3(-16 + i * 4.0, 0.02, 20), Vector3(0.14, 0.01, 4.4), _shade("#d8d8d8"))
	# Believable edges: a hedge at each side and a railing by the road.
	for x: float in [-23.5, 23.5]:
		_box(Vector3(x, 0.7, 12), Vector3(1.0, 1.4, 27), _shade("#2f5a38"), body)
	_box(Vector3(0, 0.55, 25.6), Vector3(47, 1.1, 0.2), _shade("#555b66"), body)
	_box(Vector3(0, 1.0, FRONT_Z - 1.0), Vector3(70, 2.0, 1.0), _shade("#3a3f48"), body)


func _building(body: StaticBody3D, rng: RandomNumberGenerator) -> void:
	var six: bool = bool(mood.get("sixth_floor", false))
	floors_shown = 7 if six else 6
	var height: float = floors_shown * STOREY
	_box(Vector3(0, height * 0.5, FRONT_Z - 0.55), Vector3(WIDTH, height, 1.0), _shade("#c9bfa4"), body)
	lit_windows = 0
	var lit: float = float(mood.get("lit", 0.9))
	var total: int = 0
	for row: int in floors_shown:
		var y: float = row * STOREY + 1.9
		_box(Vector3(0, row * STOREY, FRONT_Z - 0.02), Vector3(WIDTH + 0.2, 0.18, 0.12), _shade("#8a8372"))
		for column: int in 9:
			var x: float = -12.0 + column * 3.0
			if row == 0 and absi(column - 4) < 2:
				continue
			var on: bool = rng.randf() < lit
			total += 1
			if row == 6:
				on = column == 4 or column == 5
			if on:
				lit_windows += 1
			_box(Vector3(x, y, FRONT_Z - 0.03), Vector3(2.0, 1.7, 0.1), _shade("#2b3a6b"))
			_box(Vector3(x, y, FRONT_Z + 0.04), Vector3(1.8, 1.5, 0.04), Color("#ffe9a0") if on else _shade("#31465a"))
	# Somebody is standing at a few of the far windows.
	for i: int in int(mood.get("silhouettes", 0)):
		var figure: Sprite3D = Sprite3D.new()
		figure.texture = PortraitPainter.texture(Catalog.character("riny" if i % 2 == 0 else "winy").look)
		figure.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		figure.pixel_size = 0.022
		figure.modulate = Color(0.05, 0.05, 0.08, 0.92)
		var row: int = 6 if six and i == 0 else rng.randi_range(2, 5)
		var column: int = 4 if row == 6 else rng.randi_range(0, 8)
		figure.position = Vector3(-12.0 + column * 3.0, row * STOREY + 1.75, FRONT_Z + 0.09)
		add_child(figure)
		_silhouettes.append(figure)
	# Entrance.
	_box(Vector3(0, 1.5, FRONT_Z - 0.01), Vector3(5.4, 3.0, 0.1), _shade("#2b3a6b"))
	_box(Vector3(-1.3, 1.4, FRONT_Z + 0.05), Vector3(2.4, 2.7, 0.06), Color("#8fb7c4"))
	_box(Vector3(1.3, 1.4, FRONT_Z + 0.05), Vector3(2.4, 2.7, 0.06), Color("#8fb7c4"))
	_box(Vector3(12.0, 1.2, FRONT_Z + 0.02), Vector3(1.6, 2.4, 0.08), _shade("#7a5230"))
	_text("STAFF", Vector3(12.0, 2.65, FRONT_Z + 0.1), 40, 0.008, Color.WHITE)
	_box(Vector3(0, 3.35, FRONT_Z + 0.5), Vector3(7.0, 0.2, 1.2), _shade("#2f8f4e"))
	_sign = _text(str(mood.get("sign", "WINY INDUSTRIES")), Vector3(0, 4.3, FRONT_Z + 0.3), 128, 0.011, Color("#2f8f4e"))
	# Rooftop equipment.
	for i: int in 4:
		_box(Vector3(-10 + i * 6.5, height + 0.6, FRONT_Z - 0.6), Vector3(2.2, 1.2, 0.9), _shade("#6a7078"))
	_box(Vector3(8, height + 2.4, FRONT_Z - 0.6), Vector3(0.12, 3.6, 0.12), _shade("#3a3f48"))
	_box(Vector3(8, height + 4.2, FRONT_Z - 0.6), Vector3(0.3, 0.3, 0.3), Color("#ff4a4a"))
	# Neighbours that are only there to be neighbours.
	for side: Array in [[-24.0, 13.0, "#8a7f9a"], [-35.0, 19.0, "#7d8794"], [23.0, 11.0, "#9a8a7a"], [34.0, 22.0, "#6a7a8a"]]:
		_box(Vector3(side[0], side[1] * 0.5, FRONT_Z - 2.0), Vector3(9.0, side[1], 1.0), _shade(side[2]))
		for row: int in int(float(side[1]) / 3.0):
			for column: int in 3:
				_box(Vector3(float(side[0]) - 2.6 + column * 2.6, row * 3.0 + 1.8, FRONT_Z - 1.45), Vector3(1.2, 1.2, 0.04), Color("#ffe9a0") if rng.randf() < lit * 0.5 else _shade("#31465a"))


func _street(body: StaticBody3D, rng: RandomNumberGenerator) -> void:
	cars = int(mood.get("cars", 9))
	var colors: Array = ["#b0302c", "#2b5fb0", "#2f8f4e", "#d9c24a", "#e8e8e8", "#6c3fa0", "#2a2a2e", "#d9822b"]
	var places: Array = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]
	for i: int in mini(cars, 10):
		var place: int = places.pop_at(rng.randi_range(0, places.size() - 1))
		var x: float = -14.0 + (place % 8) * 4.0
		var z: float = 20.0 if place < 8 else 13.0
		var color: Color = _shade(str(colors[rng.randi_range(0, colors.size() - 1)]))
		_box(Vector3(x, 0.65, z), Vector3(1.9, 0.7, 3.8), color, body)
		_box(Vector3(x, 1.3, z - 0.2), Vector3(1.7, 0.6, 2.0), color.darkened(0.15))
		_box(Vector3(x, 1.32, z + 0.82), Vector3(1.6, 0.45, 0.04), Color("#8fb7c4"))
		for wx: float in [-0.95, 0.95]:
			for wz: float in [-1.2, 1.2]:
				_box(Vector3(x + wx, 0.3, z + wz), Vector3(0.22, 0.6, 0.6), Color("#14161c"))
	for x: float in [-18.0, -6.0, 6.0, 18.0]:
		_box(Vector3(x, 2.2, 10.2), Vector3(0.16, 4.4, 0.16), _shade("#3a3f48"), body)
		_box(Vector3(x, 4.5, 10.2), Vector3(0.7, 0.3, 0.4), Color("#ffe9a0") if _evening else Color("#d8d4c4"))
		if _evening:
			_box(Vector3(x, 0.03, 10.2), Vector3(3.2, 0.01, 3.2), Color("#6a6248"))
	for x: float in [-9.0, 9.0]:
		_box(Vector3(x, 0.45, 5.0), Vector3(2.0, 0.12, 0.6), _shade("#a9784a"), body)
		_box(Vector3(x, 0.9, 5.3), Vector3(2.0, 0.6, 0.1), _shade("#a9784a"))
		_box(Vector3(x, 0.2, 5.0), Vector3(1.6, 0.4, 0.2), _shade("#3a3f48"))
	for x: float in [-20.0, -14.0, -5.0, 5.0, 16.0, 20.0]:
		var plant: Sprite3D = Sprite3D.new()
		plant.texture = load("res://assets/sprites/plant.png")
		plant.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		plant.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		plant.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		plant.pixel_size = 0.06
		plant.position = Vector3(x, 1.4, 2.0)
		plant.modulate = Color(0.55, 0.55, 0.65) if _evening else Color.WHITE
		add_child(plant)


func _rain(sky: Color) -> void:
	var rain: CPUParticles3D = CPUParticles3D.new()
	rain.amount = 500
	rain.lifetime = 0.9
	rain.preprocess = 1.0
	var drop: BoxMesh = BoxMesh.new()
	drop.size = Vector3(0.015, 0.35, 0.015)
	drop.material = _flat(sky.lightened(0.35))
	rain.mesh = drop
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(22, 0.2, 13)
	rain.direction = Vector3.DOWN
	rain.spread = 2.0
	rain.initial_velocity_min = 13.0
	rain.initial_velocity_max = 16.0
	rain.position = Vector3(0, 12, 13)
	add_child(rain)


func _process(delta: float) -> void:
	_time += delta
	if str(mood.get("sign", "")) == "WINY IND  TRIES" and not SettingsManager.flag("reduced_flashing"):
		_sign.text = "WINY INDUSTRIES" if fmod(_time, 6.0) > 5.6 else "WINY IND  TRIES"
	for i: int in _silhouettes.size():
		_silhouettes[i].visible = fmod(_time + i * 3.7, 17.0) < 11.0
