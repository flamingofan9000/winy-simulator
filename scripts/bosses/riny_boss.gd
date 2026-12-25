class_name RinyBoss
extends CharacterBody3D
## Riny. A state machine over chasing, telegraphed attacks, recovery and phases.

signal telegraph(attack: String, seconds: float)
signal struck(attack: String)
signal spoke(line: String)
signal health_changed
signal phase_cleared(phase: int)
signal wants_projectiles(origin: Vector3, direction: Vector3)
signal wants_decoys
signal wants_identity_swap
signal shockwave(origin: Vector3, radius: float, seconds: float)
signal defeated

enum State { DORMANT, CHASE, WINDUP, ATTACK, RECOVER, TAUNT, STUNNED, TRANSITION, DEFEATED }

const PHASE_NAMES: Array[String] = ["RINY", "RINY PRO", "RINY ENTERPRISE EDITION"]
const PHASE_HEALTH: Array[float] = [260.0, 320.0, 380.0]
const PHASE_SPEED: Array[float] = [3.6, 4.5, 4.9]
## Base timings: [warning, recovery, damage, cooldown]
const ATTACKS: Dictionary = {
	"slash": [0.75, 1.3, 18.0, 0.6], "dash": [0.95, 1.6, 17.0, 6.0],
	"popups": [0.85, 1.0, 8.0, 7.0], "slam": [1.2, 1.9, 15.0, 9.0],
}
const DIALOGUE: Array = [
	["I AM Winy. This is a very normal Winy sword.", "Come back! I have a form for you to sign!", "Do you know how hard it is to forge a thumb?", "I only wanted the parking space.", "Your lunch was not even good. I checked."],
	["I upgraded. There are no more ads for me.", "Pro tip: run.", "This is the premium chase experience.", "I automated my dramatic entrances.", "Would you like to back yourself up? I can help."],
	["PER MY LAST EMAIL.", "Your seat has been reassigned. To me.", "Let's take this offline. All of you.", "I have synergised your escape route.", "There can only be one licensed Winy."],
]

var state: State = State.DORMANT
var phase: int = 1
var health: float = 260.0
var max_health: float = 260.0
var target: Node3D
var speed_scale: float = 1.0
var warning_scale: float = 1.0
var damage_scale: float = 1.0
var terminals_restored: int = 0
var current_attack: String = ""
var state_time: float = 0.0
var stuck_time: float = 0.0

var _cooldowns: Dictionary = {}
var _dash_direction: Vector3 = Vector3.ZERO
var _dash_hit: bool = false
var _repath: float = 0.0
var _taunt_timer: float = 9.0
var _special_timer: float = 8.0
var _last_position: Vector3
var _progress_timer: float = 0.0
var _animation: float = 0.0
var _flash: float = 0.0
var _frames: Dictionary = {}

@onready var sprite: Sprite3D = $Sprite
@onready var alert: Label3D = $Alert
@onready var agent: NavigationAgent3D = $Agent


func _ready() -> void:
	alert.visible = false
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_load_frames()
	_show("idle")


func _load_frames() -> void:
	_frames.clear()
	for pose: String in ["idle", "walk1", "walk2", "windup", "swing", "recover", "stunned", "taunt"]:
		_frames[pose] = load("res://assets/sprites/riny_%d_%s.png" % [phase, pose])


func _show(pose: String) -> void:
	sprite.texture = _frames[pose]


func set_phase(number: int) -> void:
	phase = clampi(number, 1, 3)
	max_health = PHASE_HEALTH[phase - 1]
	health = max_health
	terminals_restored = 0
	_load_frames()
	_show("idle")
	_cooldowns.clear()
	_special_timer = 7.0
	health_changed.emit()


func start_chase() -> void:
	_enter(State.CHASE)


func display_name() -> String:
	return PHASE_NAMES[phase - 1]


func _enter(new_state: State, duration: float = 0.0) -> void:
	state = new_state
	state_time = duration
	alert.visible = state == State.WINDUP
	match state:
		State.WINDUP:
			_show("windup")
		State.ATTACK:
			_show("swing")
		State.RECOVER:
			_show("recover")
		State.STUNNED:
			_show("stunned")
		State.TAUNT:
			_show("taunt")
		State.DORMANT, State.TRANSITION:
			velocity = Vector3.ZERO
			_show("idle")


func flat_distance() -> float:
	var to: Vector3 = target.global_position - global_position
	return Vector2(to.x, to.z).length()


func can_see_target() -> bool:
	if not is_inside_tree():
		return false
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		global_position + Vector3(0, 1.1, 0), target.global_position + Vector3(0, 1.1, 0), 1)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _physics_process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta)
	sprite.modulate = Color(1.0, 0.45, 0.45) if _flash > 0.0 else _tint()
	if target == null or state == State.DORMANT or state == State.DEFEATED or state == State.TRANSITION:
		return
	for key: String in _cooldowns:
		_cooldowns[key] = maxf(0.0, float(_cooldowns[key]) - delta)
	state_time -= delta
	match state:
		State.CHASE:
			_chase(delta)
		State.WINDUP:
			_face_dash()
			alert.visible = fmod(state_time, 0.24) > 0.08 or SettingsManager.flag("reduced_flashing")
			if state_time <= 0.0:
				_strike()
		State.ATTACK:
			_attack_motion()
			if state_time <= 0.0:
				velocity = Vector3.ZERO
				_enter(State.RECOVER, float(ATTACKS[current_attack][1]) * (1.25 if warning_scale > 1.1 else 1.0))
		State.RECOVER, State.STUNNED, State.TAUNT:
			velocity = Vector3.ZERO
			if state_time <= 0.0:
				_enter(State.CHASE)


func _tint() -> Color:
	var to: float = 0.0
	if target != null:
		to = global_position.distance_to(target.global_position)
	var shade: float = clampf(1.15 - to / 40.0, 0.45, 1.0)
	return Color(shade, shade, shade)


func _chase(delta: float) -> void:
	var distance: float = flat_distance()
	var seen: bool = can_see_target()
	_repath -= delta
	if _repath <= 0.0:
		_repath = 0.2
		agent.target_position = target.global_position
	var next: Vector3 = agent.get_next_path_position()
	# Close and in sight: walk straight at the player.
	var goal: Vector3 = target.global_position if seen and distance < 4.0 else next
	var direction: Vector3 = goal - global_position
	direction.y = 0.0
	if distance > 2.0 and direction.length() > 0.05:
		velocity = direction.normalized() * PHASE_SPEED[phase - 1] * speed_scale
	else:
		velocity = Vector3.ZERO
	move_and_slide()
	position.y = 0.0
	_animate(delta)
	_watch_progress(delta, distance)
	_taunt_timer -= delta
	_special_timer -= delta
	if _taunt_timer <= 0.0 and distance > 8.0:
		_taunt_timer = randf_range(14.0, 24.0)
		say()
		_enter(State.TAUNT, 1.6)
		return
	var attack: String = choose_attack(distance, seen)
	if not attack.is_empty():
		begin_attack(attack)
		return
	if _special_timer <= 0.0:
		_special_timer = randf_range(11.0, 17.0)
		if phase == 2:
			wants_decoys.emit()
		elif phase == 3:
			wants_identity_swap.emit()


func _animate(delta: float) -> void:
	_animation += delta * (7.0 if velocity.length() > 0.2 else 0.0)
	if velocity.length() > 0.2:
		_show("walk1" if int(_animation) % 2 == 0 else "walk2")
	else:
		_show("idle")


## If Riny snags on furniture, repath; if that fails, he "respawns" further along.
func _watch_progress(delta: float, distance: float) -> void:
	_progress_timer += delta
	if _progress_timer < 1.0:
		return
	_progress_timer = 0.0
	if distance > 3.0 and global_position.distance_to(_last_position) < 0.6:
		stuck_time += 1.0
		_repath = 0.0
	else:
		stuck_time = 0.0
	_last_position = global_position
	if stuck_time >= 4.0:
		stuck_time = 0.0
		var path: PackedVector3Array = agent.get_current_navigation_path()
		for point: Vector3 in path:
			if point.distance_to(global_position) > 4.0 and point.distance_to(target.global_position) > 7.0:
				global_position = Vector3(point.x, 0, point.z)
				return


func ready_to_use(attack: String) -> bool:
	return float(_cooldowns.get(attack, 0.0)) <= 0.0


func choose_attack(distance: float, seen: bool) -> String:
	if distance < 2.9 and ready_to_use("slash"):
		if phase == 3 and ready_to_use("slam") and randf() < 0.35:
			return "slam"
		return "slash"
	if not seen or target.global_position.distance_to(global_position) > 22.0:
		return ""
	if phase >= 2 and distance > 5.0 and distance < 14.0 and ready_to_use("dash") and randf() < 0.035:
		return "dash"
	if phase >= 2 and distance > 6.0 and ready_to_use("popups") and randf() < 0.025:
		return "popups"
	if phase == 3 and distance < 6.5 and ready_to_use("slam") and randf() < 0.02:
		return "slam"
	return ""


func begin_attack(attack: String) -> void:
	current_attack = attack
	velocity = Vector3.ZERO
	_dash_direction = (target.global_position - global_position) * Vector3(1, 0, 1)
	_dash_direction = _dash_direction.normalized()
	var warning: float = float(ATTACKS[attack][0]) * warning_scale
	_enter(State.WINDUP, warning)
	AudioManager.sfx("windup", 1.0 if attack == "slash" else (1.35 if attack == "dash" else 0.7), _volume())
	alert.text = {"slash": "!", "dash": "!!>>", "popups": "[X]", "slam": "((!))"}[attack]
	telegraph.emit(attack, warning)


## The dash direction locks a moment before it fires, so it can be side-stepped.
func _face_dash() -> void:
	if current_attack == "dash" and state_time > 0.3:
		var to: Vector3 = (target.global_position - global_position) * Vector3(1, 0, 1)
		_dash_direction = to.normalized()


func _volume() -> float:
	return clampf(2.0 - global_position.distance_to(target.global_position) * 0.5, -18.0, 2.0) if target != null else 0.0


func _strike() -> void:
	_cooldowns[current_attack] = float(ATTACKS[current_attack][3])
	var active_time: float = 0.25
	struck.emit(current_attack)
	match current_attack:
		"slash":
			AudioManager.sfx("swing", 1.0, _volume())
			var to: Vector3 = (target.global_position - global_position) * Vector3(1, 0, 1)
			if to.length() < 3.4 and (to.length() < 1.2 or _dash_direction.dot(to.normalized()) > 0.45) and can_see_target():
				_hurt(float(ATTACKS["slash"][2]))
		"dash":
			AudioManager.sfx("dash", 1.0, _volume())
			_dash_hit = false
			active_time = 0.6
		"popups":
			AudioManager.sfx("popup", 1.0, _volume())
			for spread: float in [-0.28, 0.0, 0.28]:
				wants_projectiles.emit(global_position + Vector3(0, 1.2, 0), _dash_direction.rotated(Vector3.UP, spread))
		"slam":
			AudioManager.sfx("slam", 1.0, _volume())
			active_time = 0.7
			shockwave.emit(global_position, 7.0, 0.7)
	_enter(State.ATTACK, active_time)
	if current_attack == "popups" or current_attack == "slam":
		_show("taunt")


func _attack_motion() -> void:
	if current_attack != "dash":
		return
	velocity = _dash_direction * 13.0 * minf(1.2, speed_scale)
	move_and_slide()
	position.y = 0.0
	if not _dash_hit and flat_distance() < 1.6:
		_dash_hit = true
		_hurt(float(ATTACKS["dash"][2]))


func _hurt(amount: float) -> void:
	if target.has_method("take_damage"):
		var result: String = target.call("take_damage", amount * damage_scale, global_position)
		if result == "parried":
			stun(2.2)


func stun(seconds: float) -> void:
	if state == State.DEFEATED or state == State.TRANSITION or state == State.DORMANT:
		return
	velocity = Vector3.ZERO
	_enter(State.STUNNED, seconds)


func say(line: String = "") -> void:
	if line.is_empty():
		var lines: Array = DIALOGUE[phase - 1]
		line = lines[randi() % lines.size()]
	spoke.emit(line)


## Removes a slice of health (a restored terminal), never the last point.
func strip(fraction: float) -> void:
	health = maxf(1.0, health - max_health * fraction)
	health_changed.emit()


## Fraction of damage that gets through the Enterprise digital protection.
func protection_factor() -> float:
	if phase != 3:
		return 1.0
	return [0.12, 0.3, 0.5, 1.0][clampi(terminals_restored, 0, 3)]


func take_damage(amount: float) -> float:
	if state == State.DEFEATED or state == State.TRANSITION or state == State.DORMANT:
		return 0.0
	var dealt: float = amount * protection_factor()
	if state == State.STUNNED:
		dealt *= 1.3
	var floor_health: float = 0.0
	if phase == 3 and terminals_restored < 3:
		floor_health = max_health * 0.4
	dealt = minf(dealt, maxf(0.0, health - floor_health))
	health -= dealt
	_flash = 0.12 if not SettingsManager.flag("reduced_flashing") else 0.0
	AudioManager.sfx("hit", 1.0 if dealt > 0.0 else 2.0)
	health_changed.emit()
	if health <= 0.0:
		_fall()
	return dealt


func _fall() -> void:
	if phase < 3:
		_enter(State.TRANSITION)
		_show("stunned")
		phase_cleared.emit(phase)
	else:
		_enter(State.DEFEATED)
		_show("stunned")
		collision_layer = 0
		phase_cleared.emit(phase)
		dissolve()


## Riny breaks into corrupted pixels.
func dissolve(duration: float = 3.2) -> void:
	AudioManager.sfx("defeat")
	var image: Image = (_frames["stunned"] as Texture2D).get_image()
	image.decompress()
	image.convert(Image.FORMAT_RGBA8)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 43
	for step: int in 16:
		for i: int in 40:
			var x: int = rng.randi_range(0, image.get_width() - 5)
			var y: int = rng.randi_range(0, image.get_height() - 5)
			var fill: Color = Color(0, 0, 0, 0)
			if rng.randf() < 0.25 and image.get_pixel(x + 2, y + 2).a > 0.0:
				fill = Color(rng.randf(), 0.9, rng.randf(), 1.0)
			image.fill_rect(Rect2i(x, y, 4, 4), fill)
		var row: int = rng.randi_range(0, image.get_height() - 5)
		var strip: Image = image.get_region(Rect2i(0, row, image.get_width(), 4))
		image.fill_rect(Rect2i(0, row, image.get_width(), 4), Color(0, 0, 0, 0))
		image.blit_rect(strip, Rect2i(Vector2i.ZERO, strip.get_size()), Vector2i(rng.randi_range(-7, 7), row))
		sprite.texture = ImageTexture.create_from_image(image)
		_spawn_pixels(rng)
		await get_tree().create_timer(duration / 16.0, false).timeout
	sprite.visible = false
	defeated.emit()


func _spawn_pixels(rng: RandomNumberGenerator) -> void:
	for i: int in 5:
		var cube: MeshInstance3D = MeshInstance3D.new()
		var mesh: BoxMesh = BoxMesh.new()
		mesh.size = Vector3.ONE * 0.09
		var material: StandardMaterial3D = StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.albedo_color = [Color("#ff2b4d"), Color("#35e0c8"), Color("#ffcf33"), Color("#ffffff")][rng.randi_range(0, 3)]
		mesh.material = material
		cube.mesh = mesh
		cube.position = Vector3(rng.randf_range(-0.8, 0.8), rng.randf_range(0.2, 2.2), rng.randf_range(-0.4, 0.4))
		add_child(cube)
		var tween: Tween = cube.create_tween()
		tween.tween_property(cube, "position", cube.position + Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(0.8, 2.4), rng.randf_range(-1.0, 1.0)), 1.1)
		tween.parallel().tween_property(cube, "scale", Vector3.ONE * 0.1, 1.1)
		tween.tween_callback(cube.queue_free)
