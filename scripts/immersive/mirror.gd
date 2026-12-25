class_name HQMirror
extends Node3D
## A working mirror. The room reflects normally; the player's own face is an
## irregular pixelated void. Looking at it for a while starts a quiet thought.

signal thought(line: String)

const SIZE: Vector2 = Vector2(2.6, 1.5)
## Layer 2: things only the mirror can see (the player's own body).
const BODY_LAYER: int = 2
const RENDER_RANGE: float = 9.0
const LINES: Array = [[3.0, "..."], [7.0, "That's me, isn't it?"], [12.0, "I can't remember what I look like."],
	[20.0, "When did I forget?"], [30.0, "I've spent so long looking at everyone else's face."], [45.0, "Would I recognize myself?"]]
## Looking away for less than this does not start the thought again.
const FORGIVE: float = 8.0

var viewport: SubViewport
var mirror_camera: Camera3D
var body: Sprite3D
var look_time: float = 0.0
var rendering: bool = false

var _player: Node3D
var _view: Camera3D
var _frames: Array[ImageTexture] = []
var _plain: Array[ImageTexture] = []
var _away: float = 0.0
var _next: int = 0
var _animation: float = 0.0
var _last_position: Vector3 = Vector3.ZERO


## The mirror faces local -X: place it on a wall on the +X side of a room.
func setup(player: Node3D, view: Camera3D, look: Dictionary) -> void:
	_player = player
	_view = view
	viewport = SubViewport.new()
	viewport.size = Vector2i(int(SIZE.x * 150), int(SIZE.y * 150))
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	mirror_camera = Camera3D.new()
	mirror_camera.projection = Camera3D.PROJECTION_FRUSTUM
	viewport.add_child(mirror_camera)
	var surface: MeshInstance3D = MeshInstance3D.new()
	var quad: QuadMesh = QuadMesh.new()
	quad.size = SIZE
	surface.mesh = quad
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = viewport.get_texture()
	material.albedo_color = Color(0.9, 0.95, 0.97)
	# A reflection is the view from behind the glass, flipped left to right.
	material.uv1_scale = Vector3(-1, 1, 1)
	material.uv1_offset = Vector3(1, 0, 0)
	surface.material_override = material
	surface.rotation.y = -PI / 2
	add_child(surface)
	for edge: Array in [[Vector3(0, SIZE.y * 0.5 + 0.04, 0), Vector3(0.05, 0.08, SIZE.x + 0.16)], [Vector3(0, -SIZE.y * 0.5 - 0.04, 0), Vector3(0.05, 0.08, SIZE.x + 0.16)],
			[Vector3(0, 0, SIZE.x * 0.5 + 0.04), Vector3(0.05, SIZE.y, 0.08)], [Vector3(0, 0, -SIZE.x * 0.5 - 0.04), Vector3(0.05, SIZE.y, 0.08)]]:
		var frame: MeshInstance3D = MeshInstance3D.new()
		var box: BoxMesh = BoxMesh.new()
		box.size = edge[1]
		frame.mesh = box
		var chrome: StandardMaterial3D = StandardMaterial3D.new()
		chrome.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		chrome.albedo_color = Color("#9aa0a8")
		frame.material_override = chrome
		frame.position = edge[0]
		add_child(frame)
	_paint_body(look)
	body = Sprite3D.new()
	body.texture = _frames[0]
	body.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	body.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	body.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	body.pixel_size = 0.027
	body.layers = BODY_LAYER
	body.visible = false
	add_child(body)


func _paint_body(look: Dictionary) -> void:
	_frames.clear()
	_plain.clear()
	for step: int in 2:
		for variant: int in 4:
			var image: Image = PortraitPainter.paint(look, "neutral", step)
			_plain.append(ImageTexture.create_from_image(image.duplicate()))
			obscure(image, variant)
			_frames.append(ImageTexture.create_from_image(image))


## Eats the face out of a portrait in ragged pixels: no shape with straight edges.
static func obscure(image: Image, variant: int) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 4343 + variant
	var centre: Vector2 = Vector2(23.5, 20.5)
	var wobble: PackedFloat32Array = []
	for i: int in 24:
		wobble.append(rng.randf_range(0.72, 1.28))
	for y: int in range(9, 33):
		for x: int in range(9, 39):
			var offset: Vector2 = Vector2(x + 0.5, y + 0.5) - centre
			var sector: int = int((offset.angle() + PI) / TAU * 24.0) % 24
			var reach: float = Vector2(offset.x / 9.6, offset.y / 8.8).length() / wobble[sector]
			var roll: float = rng.randf()
			if reach < 0.82 or (reach < 1.12 and roll < 0.55) or (reach < 1.35 and roll < 0.12):
				var shade: float = rng.randf()
				image.set_pixel(x, y, Color(0.0, 0.0, 0.0) if shade < 0.82 else Color(0.09, 0.03, 0.12) if shade < 0.95 else Color(0.2, 0.2, 0.24))


func looking_at_mirror() -> bool:
	if _view == null or not is_inside_tree():
		return false
	var eye: Vector3 = _view.global_position
	var forward: Vector3 = -_view.global_transform.basis.z
	var plane: float = global_position.x
	if eye.x >= plane or forward.x <= 0.05 or plane - eye.x > 4.5:
		return false
	var hit: Vector3 = eye + forward * ((plane - eye.x) / forward.x)
	return absf(hit.z - global_position.z) <= SIZE.x * 0.5 and absf(hit.y - global_position.y) <= SIZE.y * 0.5 + 0.25


func _process(delta: float) -> void:
	if _view == null:
		return
	var eye: Vector3 = _view.global_position
	var near: bool = eye.distance_to(global_position) < RENDER_RANGE and eye.x < global_position.x
	var facing: bool = (-_view.global_transform.basis.z).dot(global_position - eye) > 0.0
	rendering = near and facing
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if rendering else SubViewport.UPDATE_DISABLED
	body.visible = rendering
	if rendering:
		_place_camera(eye)
		_place_body(delta)
	think(delta, looking_at_mirror())


## The reflected eye looks straight back out of the glass through its frame.
func _place_camera(eye: Vector3) -> void:
	var depth: float = global_position.x - eye.x
	var reflected: Vector3 = Vector3(global_position.x + depth, eye.y, eye.z)
	mirror_camera.global_transform = Transform3D(Basis(Vector3.UP, PI / 2), reflected)
	var to_centre: Vector3 = global_position - reflected
	# Camera right is -Z when looking towards -X.
	mirror_camera.set_frustum(SIZE.y, Vector2(-to_centre.z, to_centre.y), maxf(0.05, depth), 40.0)


func _place_body(delta: float) -> void:
	var moving: bool = _player.global_position.distance_to(_last_position) > delta * 0.5
	_last_position = _player.global_position
	_animation += delta * 7.0
	var step: int = int(_animation) % 2 if moving else 0
	body.global_position = _player.global_position + Vector3(0, 0.87, 0)
	body.texture = _frames[step * 4 + int(_animation * 0.6) % 4]


## Separate from rendering so it can be tested without a window.
func think(delta: float, looking: bool) -> void:
	if looking:
		_away = 0.0
		look_time += delta
		if _next < LINES.size() and look_time >= float(LINES[_next][0]):
			thought.emit(str(LINES[_next][1]))
			_next += 1
	else:
		_away += delta
		if _away >= FORGIVE:
			look_time = 0.0
			_next = 0
