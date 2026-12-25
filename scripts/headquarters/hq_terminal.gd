class_name HQTerminal
extends Node3D
## A WinyOS terminal that Riny can corrupt and the player can restore.

signal restored(terminal: HQTerminal)

var id: String = ""
var room: String = ""
var state: String = "ok"
var progress: float = 0.0

var _screen: Sprite3D
var _label: Label3D


func setup(terminal_id: String, room_name: String) -> void:
	id = terminal_id
	room = room_name
	name = "Terminal_" + terminal_id
	var stand: MeshInstance3D = MeshInstance3D.new()
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(1.0, 0.9, 0.7)
	stand.mesh = box
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture = load("res://assets/textures/desk.png")
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	stand.material_override = material
	stand.position.y = 0.45
	add_child(stand)
	_screen = Sprite3D.new()
	_screen.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_screen.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_screen.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_screen.pixel_size = 0.028
	_screen.position.y = 1.35
	add_child(_screen)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.pixel_size = 0.006
	_label.font_size = 40
	_label.outline_size = 10
	_label.position.y = 2.1
	add_child(_label)
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 1
	var shape: CollisionShape3D = CollisionShape3D.new()
	var collision: BoxShape3D = BoxShape3D.new()
	collision.size = Vector3(1.0, 1.6, 0.7)
	shape.shape = collision
	shape.position.y = 0.8
	body.add_child(shape)
	add_child(body)
	set_state("ok")


func set_state(new_state: String) -> void:
	state = new_state
	progress = 0.0
	_screen.texture = load("res://assets/textures/terminal_%s.png" % ("bad" if state == "bad" else ("ok" if state == "ok" else "off")))
	_label.text = "" if state == "ok" else ("CORRUPTED" if state == "bad" else "")
	_label.modulate = Color("#ff6a6a")


## Call while the player holds Interact. Returns true when the terminal comes back.
func work(delta: float, seconds: float) -> bool:
	if state != "bad":
		return false
	progress = minf(1.0, progress + delta / seconds)
	_label.text = "RESTORING %d%%" % int(progress * 100.0)
	_label.modulate = Color("#ffe27a")
	if progress >= 1.0:
		set_state("ok")
		_label.text = "RESTORED"
		_label.modulate = Color("#8fffb0")
		AudioManager.sfx("power_up")
		restored.emit(self)
		return true
	return false
