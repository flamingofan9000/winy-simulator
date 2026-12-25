class_name PopupProjectile
extends Node3D
## A pop-up ad thrown by Riny. Block it, stamp it, or step aside.

var target: FpsPlayer
var direction: Vector3 = Vector3.FORWARD
var speed: float = 7.0
var damage: float = 8.0
var life: float = 4.0


func _ready() -> void:
	var sprite: Sprite3D = Sprite3D.new()
	sprite.texture = load("res://assets/sprites/popup.png")
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.pixel_size = 0.022
	add_child(sprite)


func _physics_process(delta: float) -> void:
	life -= delta
	var next: Vector3 = global_position + direction * speed * delta
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(global_position, next, 3)
	if life <= 0.0 or not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		queue_free()
		return
	global_position = next
	if target != null and Vector2(target.global_position.x - next.x, target.global_position.z - next.z).length() < 0.6:
		target.take_damage(damage, next - direction)
		queue_free()
