class_name FpsPlayer
extends CharacterBody3D
## First-person movement, health, the stamp and stapler attacks, and blocking.

signal attack_started(weapon: String)
signal damaged(amount: float, result: String)
signal died

const WALK: float = 4.3
const SPRINT: float = 6.9
const PITCH_LIMIT: float = 1.35
const EYE: float = 1.55

var active: bool = false
var max_health: float = 100.0
var health: float = 100.0
var stamina: float = 100.0
var has_stapler: bool = false
var max_ammo: int = 24
var ammo: int = 0
var infinite_ammo: bool = false
var ammo_recharge: float = 1.4
var damage_taken_scale: float = 1.0
var parry_window: float = 0.25
var shield_time: float = 0.0
var overclock_time: float = 0.0
var blocking: bool = false
var block_age: float = 0.0
var cooldown: float = 0.0
var eye_height: float = EYE
var footsteps: float = 0.0
var sprinting: bool = false
## Multiplayer stand-ins for colleagues take hits without making local noises.
var silent: bool = false
## Test drivers steer with this instead of the keyboard.
var autopilot: Vector3 = Vector3.ZERO

var _recharge: float = 0.0
var _bob: float = 0.0

@onready var camera: Camera3D = $Camera


func _ready() -> void:
	camera.fov = SettingsManager.number("fov")
	camera.position.y = eye_height


func apply_look(relative: Vector2) -> void:
	var sensitivity: float = 0.0024 * SettingsManager.number("mouse_sensitivity")
	rotation.y -= relative.x * sensitivity
	camera.rotation.x = clampf(camera.rotation.x - relative.y * sensitivity, -PITCH_LIMIT, PITCH_LIMIT)


func face(point: Vector3) -> void:
	var to: Vector3 = point - global_position
	rotation.y = atan2(-to.x, -to.z)
	camera.rotation.x = 0.0


func forward() -> Vector3:
	return -global_transform.basis.z


func _physics_process(delta: float) -> void:
	cooldown = maxf(0.0, cooldown - delta)
	shield_time = maxf(0.0, shield_time - delta)
	overclock_time = maxf(0.0, overclock_time - delta)
	if blocking:
		block_age += delta
	if has_stapler and ammo < max_ammo:
		_recharge += delta
		if _recharge >= ammo_recharge:
			_recharge = 0.0
			ammo += 1
	var move: Vector2 = Vector2.ZERO
	if active:
		move = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		set_blocking(Input.is_action_pressed("block"))
		if Input.is_action_just_pressed("attack"):
			attack()
	var direction: Vector3 = (global_transform.basis * Vector3(move.x, 0, move.y))
	direction.y = 0.0
	if autopilot != Vector3.ZERO:
		direction = autopilot
		move = Vector2(0, -1)
	sprinting = active and Input.is_action_pressed("sprint") and move.length() > 0.1 and stamina > 1.0 and not blocking
	var speed: float = SPRINT if sprinting else WALK
	if sprinting and overclock_time <= 0.0:
		stamina = maxf(0.0, stamina - 22.0 * delta)
	else:
		stamina = minf(100.0, stamina + 16.0 * delta)
	if overclock_time > 0.0:
		speed *= 1.4
	if blocking:
		speed *= 0.55
	var target: Vector3 = direction.normalized() * speed
	velocity.x = move_toward(velocity.x, target.x, 45.0 * delta)
	velocity.z = move_toward(velocity.z, target.z, 45.0 * delta)
	velocity.y = 0.0
	move_and_slide()
	position.y = 0.0
	var moving: float = Vector2(velocity.x, velocity.z).length()
	if moving > 0.5:
		_bob += delta * moving * 2.0
		footsteps += delta * moving
		if footsteps > 2.3:
			footsteps = 0.0
			AudioManager.sfx("step", randf_range(0.85, 1.15), -6.0)
	var bob: float = 0.0 if SettingsManager.flag("reduced_shake") or not SettingsManager.flag("head_bob") else sin(_bob) * 0.035
	camera.position.y = lerpf(camera.position.y, eye_height + bob, minf(1.0, delta * 12.0))


func set_blocking(value: bool) -> void:
	if value and not blocking:
		block_age = 0.0
	blocking = value


## Stamp up close; the stapler reaches further once found.
func attack() -> void:
	if cooldown > 0.0 or blocking:
		return
	cooldown = 0.42
	attack_started.emit("any")


## Result is "hit", "blocked", "parried" or "ignored".
func take_damage(amount: float, source: Vector3) -> String:
	if health <= 0.0:
		return "ignored"
	var result: String = "hit"
	var scaled: float = amount * damage_taken_scale
	var to_source: Vector3 = source - global_position
	to_source.y = 0.0
	var in_front: bool = to_source.length() < 0.3 or forward().dot(to_source.normalized()) > 0.2
	if blocking and in_front:
		if block_age <= parry_window:
			result = "parried"
			scaled = 0.0
			_hit_sound("parry")
		else:
			result = "blocked"
			scaled *= 0.2
			stamina = maxf(0.0, stamina - 12.0)
			_hit_sound("block")
	if shield_time > 0.0:
		scaled *= 0.25
	health = maxf(0.0, health - scaled)
	if result == "hit" and scaled > 0.0:
		_hit_sound("hurt")
	damaged.emit(scaled, result)
	if health <= 0.0:
		active = false
		died.emit()
	return result


func _hit_sound(name: String) -> void:
	if not silent:
		AudioManager.sfx(name)


func heal(amount: float) -> void:
	health = minf(max_health, health + amount)
