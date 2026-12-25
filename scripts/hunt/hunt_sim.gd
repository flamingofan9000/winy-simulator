class_name HuntSim
extends RefCounted
## The chase that follows when the Hollow One is not stamped RINY. Rules only, no
## nodes: a solo shift steps it locally, a shared session steps it on the host.

const HALF: float = 9.0
const SURVIVE: float = 60.0
const HEALTH: int = 3
const WALK: float = 3.4
const RUN: float = 5.2
const PILLARS: Array[Vector2] = [Vector2(-4.5, -4), Vector2(4.5, -4), Vector2(-4.5, 4), Vector2(4.5, 4), Vector2(0, -5.5), Vector2(0, 5.5)]
const PILLAR_RADIUS: float = 0.7
## Half the angle of the torch beam, and how far it reaches.
const BEAM: float = 0.42
const BEAM_RANGE: float = 13.0
const BURN: float = 1.3
const SCREAM_AT: float = 4.6
const TELEGRAPH: float = 0.75
const LUNGE_SPEED: float = 9.0
const LUNGE_TIME: float = 0.8
const REACH: float = 0.95

var time: float = 0.0
var health: int = HEALTH
var battery: float = 100.0
var state: String = "wait"
var monster: Vector2 = Vector2(0, -8)
var player: Vector2 = Vector2.ZERO
var yaw: float = 0.0
var wants_torch: bool = true
var torch: bool = true
var burn: float = 0.0
## "", "survived" or "caught".
var over: String = ""

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _timer: float = 3.0
var _safe: float = 0.0
var _blink: float = 0.0
var _drained: bool = false
var _heading: Vector2 = Vector2.ZERO


func _init(seed_value: int = 0) -> void:
	_rng.seed = seed_value if seed_value != 0 else randi()
	reset()


func reset() -> void:
	time = 0.0
	health = HEALTH
	battery = 100.0
	state = "wait"
	monster = Vector2(0, -8)
	player = Vector2.ZERO
	yaw = 0.0
	wants_torch = true
	torch = true
	burn = 0.0
	over = ""
	_timer = 3.0
	_safe = 0.0
	_blink = 3.0
	_drained = false


static func forward(angle: float) -> Vector2:
	return Vector2(-sin(angle), -cos(angle))


## The nearest place a body can stand: inside the walls and outside the pillars.
static func walkable(at: Vector2) -> Vector2:
	var out: Vector2 = at.clamp(Vector2(-HALF + 0.5, -HALF + 0.5), Vector2(HALF - 0.5, HALF - 0.5))
	for pillar: Vector2 in PILLARS:
		var away: Vector2 = out - pillar
		if away.length() < PILLAR_RADIUS + 0.35:
			out = pillar + (away.normalized() if away.length() > 0.001 else Vector2.RIGHT) * (PILLAR_RADIUS + 0.35)
	return out


static func sight_clear(from: Vector2, to: Vector2) -> bool:
	for pillar: Vector2 in PILLARS:
		if Geometry2D.get_closest_point_to_segment(pillar, from, to).distance_to(pillar) < PILLAR_RADIUS:
			return false
	return true


## Is the torch beam on it right now?
func lit() -> bool:
	if not torch or state == "wait":
		return false
	var to: Vector2 = monster - player
	if to.length() > BEAM_RANGE:
		return false
	return absf(forward(yaw).angle_to(to)) <= BEAM and sight_clear(player, monster)


func visible_monster() -> bool:
	return state != "wait"


func _hide(low: float, high: float) -> void:
	state = "wait"
	_timer = _rng.randf_range(low, high)
	burn = 0.0


## It likes to arrive behind you.
func _appear() -> void:
	var best: Vector2 = Vector2.ZERO
	for attempt: int in 12:
		var angle: float = yaw + PI + _rng.randf_range(-1.3, 1.3)
		var spot: Vector2 = walkable(player + forward(angle) * _rng.randf_range(8.0, 10.0))
		if spot.distance_to(player) > best.distance_to(player) or attempt == 0:
			best = spot
		if best.distance_to(player) >= 7.0:
			break
	if best.distance_to(player) < 6.0:
		best = walkable(-player.normalized() * HALF if player.length() > 0.1 else Vector2(0, HALF))
	monster = best
	state = "stalk"
	burn = 0.0
	_blink = 3.0


func step(delta: float) -> PackedStringArray:
	var events: PackedStringArray = []
	if over != "":
		return events
	time += delta
	_safe -= delta
	torch = wants_torch and not _drained
	if torch:
		battery = maxf(0.0, battery - 8.0 * delta)
		if battery <= 0.0:
			_drained = true
			torch = false
			events.append("dead_torch")
	else:
		battery = minf(100.0, battery + 7.0 * delta)
		if battery >= 25.0:
			_drained = false
	var distance: float = monster.distance_to(player)
	match state:
		"wait":
			_timer -= delta
			if _timer <= 0.0:
				_appear()
				events.append("appear")
		"stalk":
			if lit():
				burn += delta
				if burn >= BURN:
					state = "flee"
					_timer = 0.45
					events.append("flee")
			else:
				burn = maxf(0.0, burn - delta * 0.5)
				monster = monster.move_toward(player, (2.0 + 1.6 * time / SURVIVE) * delta)
				_blink -= delta
				# In the second half it stops walking all of the way.
				if time > SURVIVE * 0.5 and _blink <= 0.0 and monster.distance_to(player) > 6.5:
					monster = monster.lerp(player, 0.3)
					_blink = 3.0
					events.append("blink")
				if monster.distance_to(player) < SCREAM_AT:
					state = "scream"
					_timer = TELEGRAPH
					events.append("scream")
		"scream":
			_timer -= delta
			if _timer <= 0.0:
				_heading = monster.direction_to(player)
				state = "lunge"
				_timer = LUNGE_TIME
		"lunge":
			monster += _heading * LUNGE_SPEED * delta
			_timer -= delta
			distance = monster.distance_to(player)
			if distance < REACH and _safe <= 0.0:
				health -= 1
				_safe = 1.5
				events.append("hit")
				if health <= 0:
					over = "caught"
					events.append("caught")
				_hide(2.0, 3.0)
			elif _timer <= 0.0:
				_hide(1.0, 2.2)
		"flee":
			_timer -= delta
			if _timer <= 0.0:
				_hide(1.8, 3.2)
	if over == "" and time >= SURVIVE:
		over = "survived"
		events.append("survived")
	return events


## What a player is shown.
func snapshot() -> Dictionary:
	return {"mx": monster.x, "mz": monster.y, "state": state, "hp": health, "battery": battery,
		"time": time, "torch": torch, "burn": burn, "over": over}


func apply(data: Dictionary) -> void:
	monster = Vector2(float(data["mx"]), float(data["mz"]))
	state = str(data["state"])
	health = int(data["hp"])
	battery = float(data["battery"])
	time = float(data["time"])
	torch = bool(data["torch"])
	burn = float(data["burn"])
	over = str(data["over"])
