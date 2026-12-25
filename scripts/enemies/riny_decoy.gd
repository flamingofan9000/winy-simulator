class_name RinyDecoy
extends CharacterBody3D
## A fake Riny. Carries a "?" and pops after one good hit or one bump.

var target: FpsPlayer
var health: float = 16.0
var life: float = 16.0
var damage: float = 6.0
var speed: float = 2.8
var phase: int = 2

var _sprite: Sprite3D
var _animation: float = 0.0
var _frames: Array[Texture2D] = []


func _ready() -> void:
	collision_layer = 8
	collision_mask = 1
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var shape: CollisionShape3D = CollisionShape3D.new()
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.8
	shape.shape = capsule
	shape.position.y = 0.9
	add_child(shape)
	for pose: String in ["walk1", "walk2"]:
		_frames.append(load("res://assets/sprites/riny_%d_%s.png" % [phase, pose]))
	_sprite = Sprite3D.new()
	_sprite.texture = _frames[0]
	_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_sprite.pixel_size = 0.029
	_sprite.position.y = 1.15
	_sprite.modulate = Color(0.72, 0.9, 1.0)
	add_child(_sprite)
	var mark: Label3D = Label3D.new()
	mark.text = "?"
	mark.font_size = 72
	mark.outline_size = 16
	mark.pixel_size = 0.01
	mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	mark.position.y = 2.55
	add_child(mark)


func _physics_process(delta: float) -> void:
	life -= delta
	if life <= 0.0 or target == null:
		queue_free()
		return
	var to: Vector3 = (target.global_position - global_position) * Vector3(1, 0, 1)
	if to.length() < 1.1:
		target.take_damage(damage, global_position)
		AudioManager.sfx("popup", 1.5)
		queue_free()
		return
	velocity = to.normalized() * speed
	move_and_slide()
	position.y = 0.0
	_animation += delta * 6.0
	_sprite.texture = _frames[int(_animation) % 2]


func take_damage(amount: float) -> float:
	health -= amount
	if health <= 0.0:
		AudioManager.sfx("glitch", 1.4)
		collision_layer = 0
		queue_free()
	return amount
