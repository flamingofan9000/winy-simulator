class_name HQDoor
extends Node3D
## A sliding door. Can be locked, one-way until first opened, or broken.

const LAYER_DOORS: int = 2

var id: String = ""
var is_open: bool = false
var locked: bool = false
## For shortcuts: only openable from this side until it has been opened once.
var opens_from: Vector3 = Vector3.ZERO
var shortcut: bool = false
var malfunctioning: bool = false
var hidden_door: bool = false

var _slab: MeshInstance3D
var _collider: CollisionShape3D
var _material: StandardMaterial3D
var _closed_texture: Texture2D
var _timer: float = 0.0
var _twitch: float = 0.0


func setup(door_id: String, along_x: bool, texture: Texture2D, hidden: bool = false) -> void:
	id = door_id
	name = "Door_" + door_id
	hidden_door = hidden
	_closed_texture = texture
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.albedo_texture = texture
	_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_material.uv1_scale = Vector3(3, 2, 1)
	# `along_x` means the passage runs along X, so the slab is thin in X.
	var size: Vector3 = Vector3(0.3, 3.2, 3.0) if along_x else Vector3(3.0, 3.2, 0.3)
	var box: BoxMesh = BoxMesh.new()
	box.size = size
	_slab = MeshInstance3D.new()
	_slab.mesh = box
	_slab.material_override = _material
	_slab.position.y = 1.6
	add_child(_slab)
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = LAYER_DOORS
	body.collision_mask = 0
	_collider = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size
	_collider.shape = shape
	_collider.position.y = 1.6
	body.add_child(_collider)
	add_child(body)


func set_locked(value: bool) -> void:
	locked = value
	if hidden_door:
		return
	_material.albedo_texture = load("res://assets/textures/door_locked.png") if value else _closed_texture
	if value:
		close()


## Returns a message for the HUD, empty on success.
func interact(from: Vector3) -> String:
	if locked:
		AudioManager.sfx("door_locked")
		return "Locked by Riny. A terminal controls this door."
	if shortcut and opens_from != Vector3.ZERO and (from - global_position).dot(opens_from) < 0.0:
		AudioManager.sfx("door_locked")
		return "Bolted from the other side."
	shortcut = false
	if is_open:
		close()
	else:
		open()
	return ""


func open() -> void:
	if is_open or locked:
		return
	is_open = true
	_timer = 6.0
	_collider.set_deferred("disabled", true)
	AudioManager.sfx("door", 1.0, -6.0)


func close() -> void:
	if not is_open:
		return
	is_open = false
	_collider.set_deferred("disabled", false)


func _process(delta: float) -> void:
	var target: float = 4.6 if is_open else 1.6
	if malfunctioning and not is_open:
		_twitch -= delta
		if _twitch < 0.0:
			_twitch = randf_range(0.2, 2.4)
		target = 1.6 + (0.5 if _twitch < 0.18 else 0.0)
	_slab.position.y = move_toward(_slab.position.y, target, delta * 7.0)
