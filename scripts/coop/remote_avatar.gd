class_name RemoteAvatar
extends Node3D
## A colleague as seen in the headquarters: a pixel billboard with a name badge.

var goal: Vector3 = Vector3.ZERO
var downed: bool = false
var moving: bool = false
var blocking: bool = false

var _sprite: Sprite3D
var _label: Label3D
var _stamp: MeshInstance3D
var _frames: Array[ImageTexture] = []
var _name: String = ""
var _animation: float = 0.0
var _swing: float = 0.0


func setup(display_name: String, choice: Dictionary) -> void:
	_name = display_name
	var look: Dictionary = Cosmetics.look(choice)
	for step: int in 2:
		_frames.append(ImageTexture.create_from_image(PortraitPainter.paint(look, "neutral", step)))
	_sprite = Sprite3D.new()
	_sprite.texture = _frames[0]
	_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_sprite.pixel_size = 0.027
	_sprite.position.y = 0.87
	add_child(_sprite)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.pixel_size = 0.005
	_label.font_size = 40
	_label.outline_size = 10
	_label.position.y = 2.05
	_label.text = _name
	add_child(_label)
	_stamp = MeshInstance3D.new()
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(0.28, 0.36, 0.28)
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("#b0302c")
	box.material = material
	_stamp.mesh = box
	_stamp.visible = false
	add_child(_stamp)


func place(at: Vector3) -> void:
	goal = at
	position = at


func set_downed(value: bool) -> void:
	downed = value
	_label.text = "%s\nDOWN - hold E" % _name if value else _name
	_label.modulate = Color("#ff8080") if value else Color.WHITE
	_sprite.scale = Vector3(1.0, 0.45, 1.0) if value else Vector3.ONE
	_sprite.position.y = 0.4 if value else 0.87


func swing(facing: Vector3) -> void:
	_swing = 0.22
	_stamp.visible = true
	_stamp.position = facing * 0.7 + Vector3(0, 1.3, 0)


func _process(delta: float) -> void:
	var before: Vector3 = position
	if position.distance_to(goal) > 5.0:
		position = goal
	else:
		position = position.lerp(goal, 1.0 - exp(-14.0 * delta))
	moving = before.distance_to(position) > delta * 0.6
	_animation += delta * (7.0 if moving else 0.0)
	_sprite.texture = _frames[int(_animation) % 2 if moving else 0]
	_sprite.modulate = Color(0.6, 0.6, 0.65) if downed else (Color(0.7, 0.85, 1.0) if blocking else Color.WHITE)
	if _swing > 0.0:
		_swing -= delta
		_stamp.position.y -= delta * 3.0
		if _swing <= 0.0:
			_stamp.visible = false
