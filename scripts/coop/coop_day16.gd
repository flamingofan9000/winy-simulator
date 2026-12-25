extends "res://scripts/headquarters/day16.gd"
## Day 16 for a department. The host runs Riny, doors, terminals, pickups and
## every point of damage. Clients move their own employee and draw what they are
## told. Single-player Day 16 is the parent script and is not changed by this.

const REVIVE_SECONDS: float = 3.0
const REVIVE_HEALTH: float = 0.4
const TIME_LIMIT: float = 480.0
const SPRITES: Array[String] = ["idle", "walk", "windup", "swing", "recover", "stunned", "taunt"]
const ATTACK_NAMES: Array[String] = ["", "slash", "dash", "popups", "slam"]

## Everyone: who is on the floor right now.
var downed: Dictionary = {}
var avatars: Dictionary = {}
var bosses: Array[RinyBoss] = []
## Host: id -> the FpsPlayer that takes damage for that employee.
var actors: Dictionary = {}

var _rate: float = 20.0
var _send_timer: float = 0.0
var _ready_timer: float = 0.0
var _synced: bool = false
var _synced_state: String = ""
var _hold_terminal: String = ""
var _hold_peer: int = 0

# Host only.
var _holding: Dictionary = {}
var _reviving: Dictionary = {}
var _revive_progress: Dictionary = {}
var _pose_at: Dictionary = {}
var _attack_at: Dictionary = {}
var _you: Dictionary = {}
var _doors_sent: Dictionary = {}
var _pickups_sent: Array = []
var _fallen: Dictionary = {}
var _defeated: int = 0
var _retarget: float = 0.0
var _last_attacker: int = 0
var _serial: int = 0
var _projectiles: Dictionary = {}
var _decoys: Dictionary = {}
var _dash_hit: Array = []
var _next_popup_target: int = 0
var _pattern_timer: float = 18.0
var _pattern: Dictionary = {}
var _restructure_timer: float = 20.0
var _restructure_door: String = ""
var _meeting_timer: float = 6.0
var _clock_timer: float = 0.0
var _team_stapler: bool = false
var _wiping: bool = false

# Client only.
var _boss_goals: Array[Vector3] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	GameManager.ensure_campaign()
	boss_replay = bool(SceneManager.params.get("boss_replay", false))
	modifiers = (Net.lobby["modifiers"] as Dictionary).duplicate() if boss_replay else {}
	_rate = float(Net.lobby.get("sync_rate", 20))
	if Net.method == "tunnel":
		# WebSocket delivery is ordered and reliable, so send less and never queue up.
		_rate = minf(_rate, 12.0)
	SceneManager.place_subtitles(250.0, 452.0, 460.0)
	_build_world()
	_add_second_boss()
	_build_interface()
	_configure()
	_place_pickups()
	SettingsManager.changed.connect(apply_settings)
	AudioManager.play_ambience("amb_hq")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_put_at_desk()
	Net.message.connect(_on_message)
	Net.roster_changed.connect(_sync_roster)
	var checkpoint: Dictionary = GameManager.campaign.get("boss", {})
	if Net.is_host:
		actors[1] = player
		Net.game.boss_requests = _on_request
		Net.game.boss_poses = _on_pose
		_synced = true
	_sync_roster()
	if Net.is_host and int(checkpoint.get("phase", 0)) >= 1:
		_resume(checkpoint)
	elif bool(SceneManager.params.get("awaken", false)):
		_awaken()
	else:
		_explore()


func _exit_tree() -> void:
	if Net.message.is_connected(_on_message):
		Net.message.disconnect(_on_message)
		Net.roster_changed.disconnect(_sync_roster)
	if Net.game != null and Net.game.boss_requests == _on_request:
		Net.game.boss_requests = Callable()
		Net.game.boss_poses = Callable()


func _add_second_boss() -> void:
	bosses = [boss]
	_boss_goals = [boss.global_position]
	if not modifiers.get("double", false):
		return
	var second: RinyBoss = BOSS_SCENE.instantiate()
	world.add_child(second)
	second.target = player
	second.visible = false
	second.collision_layer = 0
	second.global_position = map.cell_center(Vector2i(10, 8))
	bosses.append(second)
	_boss_goals.append(second.global_position)


func _build_interface() -> void:
	hud = Day16Hud.new()
	add_child(hud)
	hud.minimap.map = map
	hud.minimap.player = player
	hud.minimap.boss = boss
	pause_menu = PauseMenu.new()
	add_child(pause_menu)
	pause_menu.resumed.connect(_capture)
	pause_menu.save_requested.connect(_save_requested)
	pause_menu.quit_requested.connect(leave_session)
	player.attack_started.connect(_on_attack)
	if Net.is_host:
		player.damaged.connect(_on_damaged)
		player.died.connect(_on_died)
		for i: int in bosses.size():
			var riny: RinyBoss = bosses[i]
			riny.telegraph.connect(func(attack: String, seconds: float) -> void:
				_dash_hit.clear()
				Net.broadcast("hq.telegraph", {"attack": attack, "seconds": seconds, "i": i}))
			riny.spoke.connect(func(line: String) -> void: Net.broadcast("hq.say", {"line": line, "phase": riny.phase}))
			riny.struck.connect(func(attack: String) -> void: _on_struck(i, attack))
			riny.phase_cleared.connect(func(phase: int) -> void: _on_boss_fallen(i, phase))
			riny.defeated.connect(_on_one_defeated)
			riny.wants_projectiles.connect(_spawn_projectile)
			riny.wants_decoys.connect(_spawn_decoys)
			riny.wants_identity_swap.connect(_swap_someone)
			riny.shockwave.connect(_on_shockwave)
		for id: String in map.terminals:
			(map.terminals[id] as HQTerminal).restored.connect(_on_terminal_restored)
	else:
		for riny: RinyBoss in bosses:
			riny.set_physics_process(false)


func _configure() -> void:
	super()
	for i: int in range(1, bosses.size()):
		bosses[i].warning_scale = boss.warning_scale
		bosses[i].damage_scale = boss.damage_scale
		bosses[i].speed_scale = boss.speed_scale * 0.94
		bosses[i].scale = boss.scale
	# The company upgrades only a department can buy.
	if GameManager.has_upgrade("premium_plants"):
		player.max_health += 15.0
		player.health = player.max_health
	if GameManager.has_upgrade("shared_recovery"):
		restore_seconds *= 0.9
	if GameManager.has_upgrade("extra_equipment"):
		player.ammo_recharge *= 0.75
	if GameManager.has_upgrade("multi_cameras"):
		hud.minimap.show_boss = true


func _place_pickups() -> void:
	super()
	for i: int in pickups.size():
		var pickup: HQPickup = pickups[i]
		# Only the host decides when anything comes back.
		if not Net.is_host:
			pickup.respawn = 0.0
		if modifiers.get("budget", false) and i % 2 == 1 and pickup.kind != "stapler" and pickup.kind != "note":
			pickup.respawn = 0.0
			pickup.take()


func _put_at_desk() -> void:
	super()
	var order: Array = Net.players.keys()
	order.sort()
	var at: int = maxi(0, order.find(Net.my_id))
	player.global_position += Vector3(0.0, 0.0, [0.0, 0.8, -0.8, 0.4][at % 4])


func leave_session() -> void:
	Net.leave()
	SceneManager.goto(Net.MENU_SCENE)


func _save_requested() -> void:
	if not Net.is_host:
		pause_menu.status.text = "The host keeps the shared save."
		return
	Net.game.save_now()
	pause_menu.status.text = "Shared campaign saved at the last checkpoint."


# ---------------------------------------------------------------- roster

func _sync_roster() -> void:
	for id: int in Net.players:
		if id == Net.my_id:
			continue
		if not avatars.has(id):
			var avatar: RemoteAvatar = RemoteAvatar.new()
			world.add_child(avatar)
			avatar.setup(str(Net.players[id]["name"]), Net.players[id]["choice"])
			avatar.place(player.global_position)
			avatar.set_downed(downed.has(id))
			avatars[id] = avatar
		if Net.is_host and not actors.has(id):
			_add_proxy(id)
	for id: int in avatars.keys():
		if not Net.players.has(id):
			(avatars[id] as Node).queue_free()
			avatars.erase(id)
	if not Net.is_host:
		return
	for id: int in actors.keys():
		if id != 1 and not Net.players.has(id):
			_remove_proxy(id)


func _add_proxy(id: int) -> void:
	var proxy: FpsPlayer = PLAYER_SCENE.instantiate()
	world.add_child(proxy)
	proxy.set_physics_process(false)
	proxy.silent = true
	proxy.camera.current = false
	proxy.camera.position.y = FpsPlayer.EYE
	proxy.global_position = player.global_position
	proxy.max_health = player.max_health
	proxy.health = proxy.max_health
	proxy.damage_taken_scale = player.damage_taken_scale
	proxy.infinite_ammo = player.infinite_ammo
	proxy.ammo_recharge = player.ammo_recharge
	# A little extra parry grace for the time the message spends travelling.
	proxy.parry_window = player.parry_window + minf(0.2, float(Net.players[id].get("ping", 0)) / 2000.0)
	proxy.has_stapler = player.has_stapler or _team_stapler
	proxy.ammo = proxy.max_ammo if proxy.has_stapler else 0
	proxy.active = true
	# Leaving and rejoining is not a medical plan: pick up where this seat left off.
	proxy.set_meta("seat", Net.seat_of(id))
	var left: Dictionary = Net.game.boss_run.get("left", {})
	if left.has(Net.seat_of(id)):
		var before: Array = left[Net.seat_of(id)]
		proxy.health = minf(proxy.max_health, float(before[0]))
		proxy.ammo = mini(proxy.ammo, int(before[2]))
		if bool(before[1]):
			proxy.health = 0.0
			proxy.active = false
			downed[id] = true
	proxy.damaged.connect(func(amount: float, result: String) -> void: Net.to(id, "hq.hurt", {"amount": amount, "result": result}))
	proxy.died.connect(func() -> void: _down(id))
	actors[id] = proxy
	player.camera.make_current()
	_rescale()


func _remove_proxy(id: int) -> void:
	var gone: FpsPlayer = actors[id]
	if not _wiping:
		Net.game.boss_run.get_or_add("left", {})[gone.get_meta("seat")] = [gone.health, downed.has(id), gone.ammo]
	gone.queue_free()
	actors.erase(id)
	for table: Dictionary in [_holding, _reviving, _revive_progress, _pose_at, _attack_at, _you, downed]:
		table.erase(id)
	_rescale()
	for riny: RinyBoss in bosses:
		if not _alive().is_empty():
			riny.target = actors[_alive()[0]]
	_check_wipe()


func _alive() -> Array:
	return actors.keys().filter(func(id: int) -> bool: return not downed.has(id))


func _health_factor() -> float:
	return (1.0 + 0.5 * (maxi(1, actors.size()) - 1)) * (0.7 if bosses.size() > 1 else 1.0)


func _rescale() -> void:
	for riny: RinyBoss in bosses:
		var fraction: float = riny.health / maxf(1.0, riny.max_health)
		riny.max_health = RinyBoss.PHASE_HEALTH[riny.phase - 1] * _health_factor()
		riny.health = riny.max_health * fraction


# ---------------------------------------------------------------- flow

func _explore() -> void:
	if not Net.is_host and not _synced_state in ["", "explore"]:
		player.active = not downed.has(Net.my_id)
		return
	super()


func start_intro() -> void:
	if not Net.is_host or state != "explore":
		return
	state = "intro"
	_prepare_bosses(1, map.cell_center(Vector2i(10, 9)))
	Net.broadcast("hq.phase", {"number": 1, "restored": restored})
	boss.say("THERE you are. All of you. I have been verifying myself all morning.")
	_checkpoint()
	await _wait(3.0)
	if state == "intro":
		_fight()


func _prepare_bosses(number: int, at: Vector3) -> void:
	_fallen.clear()
	_defeated = 0
	for i: int in bosses.size():
		var riny: RinyBoss = bosses[i]
		riny.visible = true
		riny.sprite.visible = true
		riny.set_phase(number)
		riny.max_health = RinyBoss.PHASE_HEALTH[number - 1] * _health_factor()
		riny.health = riny.max_health
		riny.state = RinyBoss.State.TRANSITION
		riny.terminals_restored = _restored_in(3)
		riny.global_position = at + Vector3(0.0, 0.0, -1.2 * i)
		riny.collision_layer = 8
		if not _alive().is_empty():
			riny.target = actors[_alive()[i % _alive().size()]]


func _fight() -> void:
	state = "fight"
	for riny: RinyBoss in bosses:
		riny.start_chase()


func _enter_phase(number: int) -> void:
	state = "transition"
	_apply_terminals(number)
	_prepare_bosses(number, map.spawn_point(player.global_position, 14.0, 20.0))
	Net.broadcast("hq.phase", {"number": number, "restored": restored})
	if number == 2:
		boss.say("Introducing Riny Pro. Some doors are now a premium feature.")
	elif number == 3:
		boss.say("PER MY LAST EMAIL: there is only one employee of this company now.")
	_checkpoint()
	await _wait(2.4)
	if state == "transition":
		_fight()


## Everyone's title card, music and floor plan for a new phase.
func _present_phase(number: int) -> void:
	for riny: RinyBoss in bosses:
		if not Net.is_host:
			riny.set_phase(number)
		riny.visible = true
		riny.sprite.visible = true
	hud.boss_box.visible = true
	_refresh_boss_bar()
	AudioManager.sfx("roar", 1.0 if number < 3 else 0.7)
	match number:
		1:
			AudioManager.play_music("boss1", 0.4)
			hud.title_card("RINY", 2.0)
		2:
			AudioManager.play_music("boss2", 0.4)
			map.set_corruption(0.45)
			hud.title_card("RINY PRO", 2.4)
		3:
			AudioManager.play_music("boss3", 0.2)
			map.set_corruption(1.0)
			map.set_riny_walls(true)
			hud.title_card("RINY  ENTERPRISE  EDITION", 3.2)
	_update_objective()


## Never shuts anyone in: doors near any employee stay open.
func _apply_terminals(phase: int) -> void:
	for id: String in map.terminals:
		var terminal: HQTerminal = map.terminals[id]
		var corrupted: bool = false
		for number: int in PHASE_TERMINALS:
			if number <= phase and (PHASE_TERMINALS[number] as Array).has(id) and not restored.has(id):
				corrupted = true
		terminal.set_state("bad" if corrupted else "ok")
	if phase >= 3:
		unlock_all()
		return
	if phase != 2:
		return
	for id: String in LOCK_GROUPS:
		if restored.has(id):
			continue
		for door_id: String in LOCK_GROUPS[id]:
			var door: HQDoor = map.doors[door_id]
			var blocked: bool = false
			for actor: FpsPlayer in actors.values():
				if door.global_position.distance_to(actor.global_position) < 2.4:
					blocked = true
				if map.room_name_at(actor.global_position) in ["Storage", "WinyOS Development Lab"] and door_id != "maint_exec":
					blocked = true
			if not blocked:
				door.set_locked(true)


func _checkpoint() -> void:
	if not Net.is_host:
		return
	GameManager.campaign["boss"] = {"phase": boss.phase, "restored": Array(restored),
		"stapler": _team_stapler or player.has_stapler, "ammo": player.ammo}
	GameManager.persist()
	Net.game.publish()


func _give_stapler(ammo: int) -> void:
	_team_stapler = true
	for actor: FpsPlayer in actors.values():
		actor.has_stapler = true
		actor.ammo = clampi(ammo, 0, actor.max_ammo)
	if not Net.is_host:
		player.has_stapler = true
	for pickup: HQPickup in pickups:
		if pickup.kind == "stapler":
			pickup.take()


# ---------------------------------------------------------------- the fight ending

func _on_boss_fallen(index: int, phase: int) -> void:
	_fallen[index] = true
	Net.broadcast("hq.fall", {"i": index, "phase": phase})
	if _fallen.size() < bosses.size():
		if phase < 3:
			bosses[index].visible = false
			bosses[index].collision_layer = 0
		return
	_clear_hostiles()
	if phase >= 3:
		state = "defeating"
		AudioManager.play_music("", 0.3)
		return
	state = "transition"
	bosses[index].say("Fine. FINE. I am installing an update." if phase == 1 else "Escalating this. To myself.")
	await _wait(1.8)
	if state != "transition":
		return
	for id: int in actors:
		if downed.has(id):
			_revive(id, 0)
		(actors[id] as FpsPlayer).heal(40.0)
	_enter_phase(phase + 1)


func _on_one_defeated() -> void:
	_defeated += 1
	if _defeated < bosses.size() or state != "defeating":
		return
	for id: int in downed.keys():
		_revive(id, 0)
	Net.broadcast("hq.victory", {"restored": restored})


func _refresh_boss_bar() -> void:
	hud.update_boss(boss)
	if bosses.size() > 1:
		hud.boss_bar.max_value = bosses[0].max_health + bosses[1].max_health
		hud.boss_bar.value = maxf(0.0, bosses[0].health) + maxf(0.0, bosses[1].health)
		hud.boss_name.text += "  x2"


func _on_terminal_restored(terminal: HQTerminal) -> void:
	if not restored.has(terminal.id):
		restored.append(terminal.id)
	if LOCK_GROUPS.has(terminal.id):
		for door_id: String in LOCK_GROUPS[terminal.id]:
			(map.doors[door_id] as HQDoor).set_locked(false)
	var text: String = "Terminal restored."
	if state != "victory":
		for riny: RinyBoss in bosses:
			if riny.phase == 2 and LOCK_GROUPS.has(terminal.id):
				riny.strip(0.1)
				text = "Terminal restored. Doors reopened, and Riny Pro lost a feature."
			elif riny.phase == 3 and (PHASE_TERMINALS[3] as Array).has(terminal.id):
				riny.terminals_restored = _restored_in(3)
				riny.health_changed.emit()
				text = "Enterprise protection weakened for everyone." if riny.terminals_restored < 3 else "Enterprise license revoked. FINISH HIM, politely."
	else:
		text = "Terminal restored. Headquarters feels a little more real."
	for id: int in _holding.keys():
		if _holding[id] == terminal.id:
			_stat(id, "terminals", 1)
			_holding.erase(id)
	Net.broadcast("hq.term", {"id": terminal.id, "restored": restored, "text": text})
	if state != "victory" and (GameManager.difficulty() == 0 or boss.phase == 3):
		_checkpoint()


# ---------------------------------------------------------------- downed and revived

## The host's own employee. Colleagues' proxies report through their own signal.
func _on_died() -> void:
	_down(Net.my_id)


func _down(id: int) -> void:
	if downed.has(id) or not actors.has(id):
		return
	downed[id] = true
	var actor: FpsPlayer = actors[id]
	actor.health = 0.0
	actor.active = false
	_holding.erase(id)
	_reviving.erase(id)
	_stat(id, "downs", 1)
	Net.broadcast("hq.down", {"id": id, "down": true})
	if GameManager.has_upgrade("backup_terminals"):
		var used: Array = Net.game.boss_run.get_or_add("self_revived", [])
		if not used.has(Net.seat_of(id)):
			used.append(Net.seat_of(id))
			get_tree().create_timer(4.0 * pace).timeout.connect(func() -> void: _revive(id, 0))
			Net.to(id, "hq.msg", {"text": "Emergency backup terminal engaged. Restoring you from yesterday...", "seconds": 4.0})
	_check_wipe()


func _revive(id: int, helper: int) -> void:
	if not downed.has(id) or not actors.has(id) or _wiping:
		return
	downed.erase(id)
	_revive_progress.erase(id)
	var actor: FpsPlayer = actors[id]
	actor.health = actor.max_health * REVIVE_HEALTH
	actor.active = true
	if helper != 0:
		_stat(helper, "revives", 1)
	Net.broadcast("hq.down", {"id": id, "down": false})


func _check_wipe() -> void:
	if _wiping or actors.is_empty() or not _alive().is_empty():
		return
	_restart("PERFORMANCE REVIEW FAILED", "Everyone is down. Returning to the last checkpoint...")


## Reload the headquarters for everyone from the checkpoint.
func _restart(title: String, text: String) -> void:
	_wiping = true
	Net.game.boss_run.erase("left")
	state = "dead"
	for riny: RinyBoss in bosses:
		riny.state = RinyBoss.State.DORMANT
	_clear_hostiles()
	Net.broadcast("hq.wipe", {"title": title, "text": text})
	await get_tree().create_timer(3.5 * pace).timeout
	if Net.is_host and is_inside_tree():
		Net.game.publish()
		Net.go("day16", {"boss_replay": boss_replay, "awaken": false})


func _stat(id: int, key: String, amount: float) -> void:
	var stats: Dictionary = Net.game.boss_run.get_or_add("stats", {})
	var row: Dictionary = stats.get_or_add(Net.seat_of(id), {"name": Net.game.name_of(id), "damage": 0.0, "revives": 0.0, "terminals": 0.0, "downs": 0.0})
	row[key] += amount


# ---------------------------------------------------------------- requests from players

func _on_request(id: int, kind: String, body: Dictionary) -> void:
	if not actors.has(id):
		if kind == "boss.ready" and Net.players.has(id):
			_add_proxy(id)
		else:
			return
	var actor: FpsPlayer = actors[id]
	match kind:
		"boss.ready":
			_send_state(id)
		"boss.attack":
			_attack(id)
		"boss.door":
			var door_id: String = str(body["id"])
			if map.doors.has(door_id) and not downed.has(id):
				var door: HQDoor = map.doors[door_id]
				if door.global_position.distance_to(actor.global_position) < 3.4:
					var reply: String = door.interact(actor.global_position)
					if not reply.is_empty():
						Net.to(id, "hq.msg", {"text": reply, "seconds": 3.0})
		"boss.term":
			var terminal_id: String = str(body["id"])
			if bool(body["holding"]) and map.terminals.has(terminal_id) and not downed.has(id):
				_holding[id] = terminal_id
			elif _holding.get(id, "") == terminal_id:
				_holding.erase(id)
		"boss.revive":
			var other: int = int(body["peer"])
			if bool(body["holding"]) and downed.has(other) and other != id and not downed.has(id):
				_reviving[id] = other
			elif _reviving.get(id, 0) == other:
				_reviving.erase(id)
		"boss.desk":
			var desk: Vector3 = map.cell_center(Vector2i(5, 20))
			if state == "victory" and actor.global_position.distance_to(desk) < 4.0:
				Net.broadcast("hq.finale", {})
		"boss.finale_done":
			# Only counts once the finale is running and the clues were really found.
			if state == "finale" and finale != null and finale.can_check:
				checked_record = checked_record or bool(body["checked"])


## A client reports where it stands; the host limits how fast that can change.
func _on_pose(id: int, pose: PackedFloat32Array) -> void:
	if not actors.has(id) or id == 1:
		return
	var actor: FpsPlayer = actors[id]
	var now: int = Time.get_ticks_msec()
	var elapsed: float = clampf((now - int(_pose_at.get(id, now - 100))) / 1000.0, 0.01, 0.5)
	_pose_at[id] = now
	actor.rotation.y = pose[2]
	actor.camera.rotation.x = clampf(pose[3], -FpsPlayer.PITCH_LIMIT, FpsPlayer.PITCH_LIMIT)
	if downed.has(id):
		return
	actor.set_blocking(pose[4] > 0.5)
	var wanted: Vector3 = Vector3(pose[0], 0.0, pose[1])
	var reach: float = FpsPlayer.SPRINT * 1.4 * 1.4 * elapsed + 0.6
	var next: Vector3 = actor.global_position.move_toward(wanted, reach)
	if not map.is_floor(map.world_to_cell(next)):
		return
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		actor.global_position + Vector3(0, 1.0, 0), next + Vector3(0, 1.0, 0), HQDoor.LAYER_DOORS)
	if viewport.find_world_3d().direct_space_state.intersect_ray(query).is_empty():
		actor.global_position = next


func _send_state(id: int) -> void:
	var doors: Dictionary = {}
	for door_id: String in map.doors:
		doors[door_id] = [(map.doors[door_id] as HQDoor).is_open, (map.doors[door_id] as HQDoor).locked]
	var terminals: Dictionary = {}
	for terminal_id: String in map.terminals:
		terminals[terminal_id] = (map.terminals[terminal_id] as HQTerminal).state
	var actor: FpsPlayer = actors[id]
	Net.to(id, "hq.state", {"state": state, "phase": boss.phase, "restored": restored, "doors": doors,
		"terminals": terminals, "pickups": pickups.map(func(pickup: HQPickup) -> bool: return pickup.available),
		"downed": downed.keys(), "boss_visible": boss.visible, "x": actor.global_position.x, "z": actor.global_position.z})
	_you.erase(id)


# ---------------------------------------------------------------- the host's combat

func _targets_for_host() -> Array[Node3D]:
	var list: Array[Node3D] = []
	for riny: RinyBoss in bosses:
		if riny.visible and riny.collision_layer != 0:
			list.append(riny)
	for decoy: Variant in _decoys.values():
		if is_instance_valid(decoy) and not decoy.is_queued_for_deletion():
			list.append(decoy)
	return list


func _attack(id: int) -> void:
	var now: int = Time.get_ticks_msec()
	if downed.has(id) or now - int(_attack_at.get(id, 0)) < 360 or not state in ["explore", "intro", "fight", "transition", "victory"]:
		return
	_attack_at[id] = now
	var actor: FpsPlayer = actors[id]
	var kind: String = "stamp"
	var close: Node3D = _melee_target_for(actor)
	if close != null:
		_hit(close, 18.0, id)
	elif not _swat_popup_for(actor) and actor.has_stapler and (actor.ammo > 0 or actor.infinite_ammo):
		kind = "stapler"
		if not actor.infinite_ammo:
			actor.ammo -= 1
		var far: Node3D = _staple_target_for(actor)
		if far != null:
			_hit(far, 12.0, id)
	if id != Net.my_id or avatars.has(id):
		Net.broadcast("hq.swing", {"id": id, "kind": kind})
	else:
		Net.broadcast("hq.swing", {"id": id, "kind": kind}, 1)


func _melee_target_for(actor: FpsPlayer) -> Node3D:
	for target: Node3D in _targets_for_host():
		var to: Vector3 = (target.global_position - actor.global_position) * Vector3(1, 0, 1)
		if to.length() < 3.1 and (to.length() < 0.9 or actor.forward().dot(to.normalized()) > 0.55):
			if _clear_line(actor.global_position + Vector3(0, 1.0, 0), target.global_position + Vector3(0, 1.0, 0)):
				return target
	return null


func _swat_popup_for(actor: FpsPlayer) -> bool:
	for projectile: Variant in _projectiles.values():
		if not is_instance_valid(projectile) or projectile.is_queued_for_deletion():
			continue
		var to: Vector3 = ((projectile as PopupProjectile).global_position - actor.global_position) * Vector3(1, 0, 1)
		if to.length() < 2.8 and actor.forward().dot(to.normalized()) > 0.6:
			(projectile as Node).queue_free()
			return true
	return false


func _staple_target_for(actor: FpsPlayer) -> Node3D:
	var eye: Vector3 = actor.camera.global_position
	var aim: Vector3 = -actor.camera.global_transform.basis.z
	var best: Node3D = null
	var best_angle: float = 0.12
	for target: Node3D in _targets_for_host():
		var centre: Vector3 = target.global_position + Vector3(0, 1.15 * target.scale.y, 0)
		var to: Vector3 = centre - eye
		if to.length() > 28.0:
			continue
		var angle: float = aim.angle_to(to.normalized()) - atan2(0.55, to.length())
		if angle < best_angle and _clear_line(eye, centre):
			best_angle = angle
			best = target
	return best


func _hit(target: Node3D, amount: float, id: int) -> void:
	if target is RinyBoss:
		var riny: RinyBoss = target
		var dealt: float = riny.take_damage(amount * damage_multiplier)
		_stat(id, "damage", dealt)
		_last_attacker = id
		if dealt < amount * 0.6 and riny.phase == 3 and riny.terminals_restored < 3 and _hint_cooldown <= 0.0:
			_hint_cooldown = 7.0
			Net.broadcast("hq.msg", {"text": "Enterprise protection absorbs it. Restore the terminals!", "seconds": 3.0})
	elif target is RinyDecoy:
		(target as RinyDecoy).take_damage(amount * damage_multiplier)


## Slashes sweep everyone standing close, not only whoever Riny was looking at.
func _on_struck(index: int, attack: String) -> void:
	if attack != "slash":
		return
	var riny: RinyBoss = bosses[index]
	for id: int in _alive():
		var actor: FpsPlayer = actors[id]
		if actor != riny.target and actor.global_position.distance_to(riny.global_position) < 2.8:
			actor.take_damage(float(RinyBoss.ATTACKS["slash"][2]) * riny.damage_scale, riny.global_position)


func _dash_sweep() -> void:
	for riny: RinyBoss in bosses:
		if riny.state != RinyBoss.State.ATTACK or riny.current_attack != "dash":
			continue
		for id: int in _alive():
			var actor: FpsPlayer = actors[id]
			if actor != riny.target and not _dash_hit.has(id) and actor.global_position.distance_to(riny.global_position) < 1.6:
				_dash_hit.append(id)
				actor.take_damage(float(RinyBoss.ATTACKS["dash"][2]) * riny.damage_scale, riny.global_position)


## Riny changes his mind about whom to chase, favouring whoever just hit him.
func _choose_targets(delta: float) -> void:
	var alive: Array = _alive()
	if alive.is_empty():
		return
	_retarget -= delta
	var due: bool = _retarget <= 0.0
	if due:
		_retarget = randf_range(5.0, 8.0)
	for i: int in bosses.size():
		var riny: RinyBoss = bosses[i]
		var current: int = 0
		for id: int in alive:
			if actors[id] == riny.target:
				current = id
		# Never switch halfway through an attack.
		if riny.state == RinyBoss.State.WINDUP or riny.state == RinyBoss.State.ATTACK:
			continue
		if current != 0 and not due:
			continue
		var choice: int = alive[randi() % alive.size()]
		if alive.has(_last_attacker) and randf() < 0.5:
			choice = _last_attacker
		if i == 1 and alive.size() > 1 and actors[choice] == bosses[0].target:
			choice = alive[(alive.find(choice) + 1) % alive.size()]
		riny.target = actors[choice]


func _spawn_projectile(origin: Vector3, direction: Vector3) -> void:
	var alive: Array = _alive()
	if alive.is_empty():
		return
	_next_popup_target += 1
	var id: int = alive[_next_popup_target % alive.size()]
	var actor: FpsPlayer = actors[id]
	var toward: Vector3 = (actor.global_position - origin) * Vector3(1, 0, 1)
	var aim: Vector3 = toward.normalized() if toward.length() > 0.5 else direction.normalized()
	_serial += 1
	var key: int = _serial
	var projectile: PopupProjectile = _popup(origin, aim.rotated(Vector3.UP, randf_range(-0.12, 0.12)), actor)
	projectile.damage = 8.0 * boss.damage_scale
	_projectiles[key] = projectile
	projectile.tree_exiting.connect(func() -> void:
		_projectiles.erase(key)
		if Net.is_host:
			Net.broadcast("hq.gone", {"key": key}, 1))
	Net.broadcast("hq.popup_shot", {"key": key, "x": origin.x, "y": origin.y, "z": origin.z,
		"dx": projectile.direction.x, "dz": projectile.direction.z}, 1)


func _popup(origin: Vector3, direction: Vector3, target: FpsPlayer) -> PopupProjectile:
	var projectile: PopupProjectile = PopupProjectile.new()
	projectile.target = target
	projectile.direction = direction.normalized()
	world.add_child(projectile)
	projectile.global_position = origin
	return projectile


## One fake Riny for each employee, so nobody is sure which is which.
func _spawn_decoys() -> void:
	var alive: Array = _alive()
	if _decoys.size() >= alive.size() + 1:
		return
	for i: int in maxi(2, alive.size()):
		var decoy: RinyDecoy = RinyDecoy.new()
		decoy.target = actors[alive[i % alive.size()]]
		decoy.phase = boss.phase
		decoy.damage = 6.0 * boss.damage_scale
		world.add_child(decoy)
		var side: float = 1.3 * (i + 1) * (-1.0 if i % 2 == 0 else 1.0) * 0.6
		var spot: Vector3 = boss.global_position + boss.global_transform.basis.x * side
		if not _clear_line(boss.global_position + Vector3(0, 1, 0), spot + Vector3(0, 1, 0)):
			spot = boss.global_position
		decoy.global_position = spot
		_serial += 1
		var key: int = _serial
		_decoys[key] = decoy
		decoy.tree_exiting.connect(func() -> void: _decoys.erase(key))
	Net.broadcast("hq.msg", {"text": "Decoys. The fake ones carry a question mark.", "seconds": 3.0})
	Net.broadcast("hq.sfx", {"name": "glitch"})


func _swap_someone() -> void:
	var alive: Array = _alive()
	if alive.is_empty():
		return
	var id: int = alive[randi() % alive.size()]
	Net.to(id, "hq.identity", {})


func _on_shockwave(origin: Vector3, radius: float, seconds: float) -> void:
	Net.broadcast("hq.shock", {"x": origin.x, "z": origin.z, "radius": radius, "seconds": seconds})


func _update_shockwaves(delta: float) -> void:
	for wave: Dictionary in _shockwaves.duplicate():
		wave["time"] = float(wave["time"]) + delta
		var reach: float = float(wave["radius"]) * minf(1.0, float(wave["time"]) / float(wave["seconds"]))
		var ring: MeshInstance3D = wave["ring"]
		ring.scale = Vector3(maxf(0.1, reach), 1.0, maxf(0.1, reach))
		var origin: Vector3 = wave["origin"]
		if Net.is_host:
			var hit: Array = wave.get_or_add("ids", [])
			for id: int in _alive():
				var actor: FpsPlayer = actors[id]
				var distance: float = Vector2(actor.global_position.x - origin.x, actor.global_position.z - origin.z).length()
				if not hit.has(id) and distance <= reach and reach - distance < 1.2:
					hit.append(id)
					if _clear_line(origin + Vector3(0, 1, 0), actor.global_position + Vector3(0, 1, 0)):
						actor.take_damage(15.0 * boss.damage_scale, origin)
		if float(wave["time"]) >= float(wave["seconds"]):
			ring.queue_free()
			_shockwaves.erase(wave)


func _clear_hostiles() -> void:
	super()
	_decoys.clear()
	_projectiles.clear()
	_pattern = {}
	if Net.is_host:
		Net.broadcast("hq.clear", {}, 1)


## Cooperative attacks: spread out for a meeting, huddle for a review.
func _patterns(delta: float) -> void:
	if state != "fight" or boss.phase < 2 or _alive().size() < 2:
		_pattern = {}
		return
	if not _pattern.is_empty():
		_pattern["left"] = float(_pattern["left"]) - delta
		if float(_pattern["left"]) > 0.0:
			return
		var alive: Array = _alive()
		for id: int in alive:
			var actor: FpsPlayer = actors[id]
			var nearest: float = 1000.0
			for other: int in alive:
				if other != id:
					nearest = minf(nearest, actor.global_position.distance_to((actors[other] as FpsPlayer).global_position))
			var caught: bool = nearest < 4.0 if _pattern["kind"] == "meeting" else nearest > 6.0
			if caught:
				actor.take_damage((14.0 if _pattern["kind"] == "meeting" else 20.0) * boss.damage_scale, actor.global_position)
		Net.broadcast("hq.sfx", {"name": "slam"})
		_pattern = {}
		return
	_pattern_timer -= delta
	if _pattern_timer <= 0.0:
		_pattern_timer = randf_range(18.0, 26.0)
		var kind: String = "review" if boss.phase == 3 and randf() < 0.5 else "meeting"
		_pattern = {"kind": kind, "left": 3.0}
		Net.broadcast("hq.warn", {"seconds": 3.0, "text": "MANDATORY MEETING - spread out!" if kind == "meeting" else "PERFORMANCE REVIEW - regroup with a colleague!"})


func _modifier_tick(delta: float) -> void:
	if not state in ["fight", "transition"]:
		return
	if modifiers.get("restructuring", false):
		_restructure_timer -= delta
		if _restructure_timer <= 0.0:
			_restructure()
	if modifiers.get("meetings", false) and state == "fight":
		_meeting_timer -= delta
		if _meeting_timer <= 0.0:
			_meeting_timer = randf_range(5.0, 8.0)
			for spread: float in [-0.3, 0.3]:
				_spawn_projectile(boss.global_position + Vector3(0, 1.2, 0), boss.global_transform.basis.z.rotated(Vector3.UP, spread))
			Net.broadcast("hq.popup", {"index": randi() % POPUPS.size()})


## Walls change and one door shuts for a while. It always reopens.
func _restructure() -> void:
	if _restructure_door.is_empty():
		_restructure_timer = 9.0
		var choices: Array = []
		for id: String in map.doors:
			var door: HQDoor = map.doors[id]
			var near: bool = actors.values().any(func(actor: FpsPlayer) -> bool: return door.global_position.distance_to(actor.global_position) < 5.0)
			if not door.locked and not door.hidden_door and not near:
				choices.append(id)
		if choices.is_empty():
			return
		_restructure_door = choices[randi() % choices.size()]
		(map.doors[_restructure_door] as HQDoor).set_locked(true)
		Net.broadcast("hq.walls", {"on": true})
		Net.broadcast("hq.msg", {"text": "Corporate Restructuring. A department has moved.", "seconds": 3.0})
	else:
		_restructure_timer = 20.0
		(map.doors[_restructure_door] as HQDoor).set_locked(false)
		_restructure_door = ""
		Net.broadcast("hq.walls", {"on": boss.phase >= 3})


# ---------------------------------------------------------------- the frame

func _physics_process(delta: float) -> void:
	if state == "finale":
		return
	hud.update_player(player)
	_hint_cooldown -= delta
	if state != "dead":
		_interact(delta)
		_update_shockwaves(delta)
		_update_mood(delta)
	_send_timer -= delta
	if Net.is_host:
		if state != "dead":
			_host_frame(delta)
		if _send_timer <= 0.0:
			_send_timer = 1.0 / _rate
			_sync()
	else:
		_client_frame(delta)


func _host_frame(delta: float) -> void:
	for id: int in actors:
		if id == 1:
			continue
		var proxy: FpsPlayer = actors[id]
		proxy.cooldown = maxf(0.0, proxy.cooldown - delta)
		proxy.shield_time = maxf(0.0, proxy.shield_time - delta)
		proxy.overclock_time = maxf(0.0, proxy.overclock_time - delta)
		if proxy.blocking:
			proxy.block_age += delta
		if proxy.has_stapler and proxy.ammo < proxy.max_ammo:
			var charge: float = float(proxy.get_meta("charge", 0.0)) + delta
			if charge >= proxy.ammo_recharge:
				charge = 0.0
				proxy.ammo += 1
			proxy.set_meta("charge", charge)
	if state == "explore":
		for actor: FpsPlayer in actors.values():
			if map.world_to_cell(actor.global_position).x >= 8:
				start_intro()
				break
	for riny: RinyBoss in bosses:
		if riny.visible:
			for id: String in map.doors:
				var door: HQDoor = map.doors[id]
				if not door.is_open and not door.locked and door.global_position.distance_to(riny.global_position) < 2.4:
					door.shortcut = false
					door.open()
	if state == "fight":
		_choose_targets(delta)
		_dash_sweep()
	_collect_pickups()
	_work_terminals(delta)
	_work_revives(delta)
	_patterns(delta)
	_modifier_tick(delta)
	if state in ["intro", "fight", "transition", "defeating"]:
		Net.game.boss_run["elapsed"] = float(Net.game.boss_run.get("elapsed", 0.0)) + delta
		if modifiers.get("timed", false):
			var left: float = TIME_LIMIT - float(Net.game.boss_run["elapsed"])
			_clock_timer -= delta
			if _clock_timer <= 0.0:
				_clock_timer = 1.0
				Net.broadcast("hq.clock", {"left": maxf(0.0, left)})
			if left <= 0.0 and not _wiping:
				GameManager.campaign["boss"] = {}
				Net.game.boss_run["elapsed"] = 0.0
				_restart("TIME IS UP", "Someone else is Employee of the Minute. Starting over...")


func _work_terminals(delta: float) -> void:
	var holders: Dictionary = {}
	for id: int in _holding.keys():
		var terminal: HQTerminal = map.terminals.get(_holding[id])
		var actor: FpsPlayer = actors.get(id)
		if terminal == null or actor == null or downed.has(id) or terminal.state != "bad" or actor.global_position.distance_to(terminal.global_position) > 3.2:
			_holding.erase(id)
			continue
		(holders.get_or_add(terminal.id, []) as Array).append(id)
	var needed: int = 2 if modifiers.get("teamwork", false) and _alive().size() >= 2 else 1
	for terminal_id: String in holders:
		var count: int = (holders[terminal_id] as Array).size()
		if count >= needed:
			(map.terminals[terminal_id] as HQTerminal).work(delta * (1.0 + 0.5 * (count - needed)), restore_seconds)


func _work_revives(delta: float) -> void:
	var helped: Dictionary = {}
	for helper: int in _reviving.keys():
		var other: int = _reviving[helper]
		if not downed.has(other) or downed.has(helper) or not actors.has(other) or (actors[helper] as FpsPlayer).global_position.distance_to((actors[other] as FpsPlayer).global_position) > 2.8:
			_reviving.erase(helper)
			continue
		helped[other] = helper
	for other: int in helped:
		var speed: float = 1.5 if GameManager.has_upgrade("evidence_relay") else 1.0
		_revive_progress[other] = float(_revive_progress.get(other, 0.0)) + delta * speed
		Net.to(helped[other], "hq.msg", {"text": "Reviving... %d%%" % int(100.0 * float(_revive_progress[other]) / REVIVE_SECONDS), "seconds": 0.3})
		if float(_revive_progress[other]) >= REVIVE_SECONDS:
			_reviving.erase(helped[other])
			_revive(other, helped[other])


func _collect_pickups() -> void:
	if not Net.is_host:
		return
	for pickup: HQPickup in pickups:
		if not pickup.available:
			continue
		for id: int in _alive():
			var actor: FpsPlayer = actors[id]
			var to: Vector3 = pickup.global_position - actor.global_position
			if Vector2(to.x, to.z).length() >= 1.15:
				continue
			if not _apply_pickup(pickup, actor, id):
				continue
			pickup.take()
			break


func _apply_pickup(pickup: HQPickup, actor: FpsPlayer, id: int) -> bool:
	var text: String = ""
	var sound: String = "pickup"
	match pickup.kind:
		"coffee":
			if actor.health >= actor.max_health:
				return false
			actor.heal(35.0)
			text = "Coffee. +35 health."
		"stapler":
			_give_stapler(actor.max_ammo)
			Net.broadcast("hq.msg", {"text": "ENERGY STAPLERS for the whole department.", "seconds": 5.0})
			sound = "power_up"
		"ammo":
			if not actor.has_stapler or actor.ammo >= actor.max_ammo:
				return false
			actor.ammo = mini(actor.max_ammo, actor.ammo + 12)
			text = "Staple cartridge."
		"firewall":
			actor.shield_time = 8.0
			sound = "power_up"
			text = "FIREWALL. Most damage is blocked for 8 seconds."
		"overclock":
			actor.overclock_time = 8.0
			sound = "power_up"
			text = "OVERCLOCK. Faster, and no stamina cost, for 8 seconds."
		"antivirus":
			if boss.state == RinyBoss.State.DORMANT or not boss.visible:
				return false
			sound = "power_up"
			for riny: RinyBoss in bosses:
				riny.stun(3.5)
				riny.take_damage(30.0 * damage_multiplier)
			Net.broadcast("hq.msg", {"text": "ANTIVIRUS. Riny is being scanned and cannot move.", "seconds": 3.5})
		"note":
			sound = "paper"
			Net.broadcast("hq.msg", {"text": NOTES[pickup.note_id], "seconds": 9.0})
			if pickup.note_id == "lab":
				GameManager.add_discovery("lab_registry")
				Net.game.publish()
	Net.to(id, "hq.sfx", {"name": sound})
	if not text.is_empty():
		Net.to(id, "hq.msg", {"text": text, "seconds": 2.5})
	return true


## Reliable changes go out as they happen; positions go out as snapshots.
func _sync() -> void:
	for id: int in actors:
		if id == 1:
			continue
		var actor: FpsPlayer = actors[id]
		var key: Array = [ceili(actor.health), int(actor.max_health), actor.has_stapler, actor.ammo,
			actor.shield_time > 0.0, actor.overclock_time > 0.0]
		if _you.get(id) != key:
			_you[id] = key
			Net.to(id, "hq.you", {"health": actor.health, "max": actor.max_health, "stapler": actor.has_stapler,
				"ammo": actor.ammo, "shield": actor.shield_time, "overclock": actor.overclock_time})
	for door_id: String in map.doors:
		var door: HQDoor = map.doors[door_id]
		var now: Array = [door.is_open, door.locked]
		if _doors_sent.get(door_id) != now:
			_doors_sent[door_id] = now
			Net.broadcast("hq.door", {"id": door_id, "open": door.is_open, "locked": door.locked}, 1)
	var available: Array = pickups.map(func(pickup: HQPickup) -> bool: return pickup.available)
	if available != _pickups_sent:
		_pickups_sent = available
		Net.broadcast("hq.pickups", {"available": available}, 1)
	var people: Dictionary = {}
	for id: int in actors:
		var actor: FpsPlayer = actors[id]
		people[id] = [actor.global_position.x, actor.global_position.z, actor.rotation.y, actor.blocking]
		if avatars.has(id):
			(avatars[id] as RemoteAvatar).goal = actor.global_position
			(avatars[id] as RemoteAvatar).blocking = actor.blocking
	var rinys: Array = []
	for riny: RinyBoss in bosses:
		rinys.append([riny.global_position.x, riny.global_position.z, _pose_code(riny), maxi(0, ATTACK_NAMES.find(riny.current_attack)),
			riny.health, riny.max_health, riny.terminals_restored, riny.visible])
	var progress: Dictionary = {}
	for terminal_id: String in map.terminals:
		var terminal: HQTerminal = map.terminals[terminal_id]
		if terminal.state == "bad" and terminal.progress > 0.0:
			progress[terminal_id] = terminal.progress
	var fakes: Array = []
	for key: int in _decoys:
		if is_instance_valid(_decoys[key]):
			fakes.append([key, (_decoys[key] as Node3D).global_position.x, (_decoys[key] as Node3D).global_position.z])
	Net.send_snapshot({"p": people, "b": rinys, "t": progress, "d": fakes})
	_refresh_boss_bar()


func _pose_code(riny: RinyBoss) -> int:
	match riny.state:
		RinyBoss.State.CHASE:
			return 1 if riny.velocity.length() > 0.2 else 0
		RinyBoss.State.WINDUP:
			return 2
		RinyBoss.State.ATTACK:
			return 6 if riny.current_attack in ["popups", "slam"] else 3
		RinyBoss.State.RECOVER:
			return 4
		RinyBoss.State.STUNNED:
			return 5
		RinyBoss.State.TAUNT:
			return 6
	return 0


# ---------------------------------------------------------------- the client's frame

func _client_frame(delta: float) -> void:
	if not _synced:
		_ready_timer -= delta
		if _ready_timer <= 0.0:
			_ready_timer = 1.0
			Net.send("scene.ready", {"screen": "day16"})
	if _send_timer <= 0.0 and _synced:
		_send_timer = 1.0 / _rate
		Net.send_pose(PackedFloat32Array([player.global_position.x, player.global_position.z, player.rotation.y,
			player.camera.rotation.x, 1.0 if player.blocking else 0.0]))
	for i: int in bosses.size():
		var riny: RinyBoss = bosses[i]
		riny.global_position = riny.global_position.lerp(_boss_goals[i], 1.0 - exp(-14.0 * delta))
		riny.sprite.modulate = riny._tint()


func _apply_snapshot(snapshot: Dictionary) -> void:
	for id: Variant in snapshot["p"]:
		if int(id) != Net.my_id and avatars.has(int(id)):
			var row: Array = snapshot["p"][id]
			(avatars[int(id)] as RemoteAvatar).goal = Vector3(row[0], 0.0, row[1])
			(avatars[int(id)] as RemoteAvatar).blocking = bool(row[3])
	var rinys: Array = snapshot["b"]
	for i: int in mini(rinys.size(), bosses.size()):
		var row: Array = rinys[i]
		var riny: RinyBoss = bosses[i]
		var at: Vector3 = Vector3(row[0], 0.0, row[1])
		if riny.global_position.distance_to(at) > 6.0:
			riny.global_position = at
		_boss_goals[i] = at
		var pose: String = SPRITES[int(row[2])]
		if pose == "walk":
			pose = "walk1" if int(Time.get_ticks_msec() / 140.0) % 2 == 0 else "walk2"
		if riny.sprite.visible and state != "defeating":
			riny._show(pose)
		riny.alert.visible = int(row[2]) == 2
		riny.alert.text = {"": "!", "slash": "!", "dash": "!!>>", "popups": "[X]", "slam": "((!))"}[ATTACK_NAMES[int(row[3])]]
		riny.health = float(row[4])
		riny.max_health = float(row[5])
		riny.terminals_restored = int(row[6])
		riny.visible = bool(row[7])
	if hud.boss_box.visible:
		_refresh_boss_bar()
	for terminal_id: String in snapshot["t"]:
		var terminal: HQTerminal = map.terminals.get(terminal_id)
		if terminal != null and terminal.state == "bad":
			terminal._label.text = "RESTORING %d%%" % int(float(snapshot["t"][terminal_id]) * 100.0)
	var seen: Array = []
	for row: Array in snapshot["d"]:
		var key: int = int(row[0])
		seen.append(key)
		if not is_instance_valid(_decoys.get(key)):
			var decoy: RinyDecoy = RinyDecoy.new()
			decoy.phase = boss.phase
			decoy.set_physics_process(false)
			world.add_child(decoy)
			decoy.set_physics_process(false)
			decoy.collision_layer = 0
			_decoys[key] = decoy
		(_decoys[key] as Node3D).global_position = Vector3(row[1], 0.0, row[2])
	for key: int in _decoys.keys():
		if not seen.has(key):
			if is_instance_valid(_decoys[key]):
				_decoys[key].queue_free()
			_decoys.erase(key)


func _apply_door(id: String, open: bool, locked: bool) -> void:
	var door: HQDoor = map.doors.get(id)
	if door == null:
		return
	door.shortcut = false
	if door.locked != locked:
		door.set_locked(locked)
	if open and not door.is_open:
		door.open()
	elif not open and door.is_open:
		door.close()


func _apply_state(data: Dictionary) -> void:
	_synced = true
	_synced_state = str(data["state"])
	restored.assign(data["restored"])
	if _synced_state != "explore":
		state = _synced_state
		player.global_position = Vector3(data["x"], 0.0, data["z"])
	if bool(data["boss_visible"]) and _synced_state in ["intro", "fight", "transition"]:
		_present_phase(int(data["phase"]))
	for id: String in data["doors"]:
		_apply_door(id, data["doors"][id][0], data["doors"][id][1])
	for id: String in data["terminals"]:
		(map.terminals[id] as HQTerminal).set_state(str(data["terminals"][id]))
	_apply_pickups(data["pickups"])
	downed.clear()
	for id: Variant in data["downed"]:
		_apply_down(int(id), true)


func _apply_pickups(available: Array) -> void:
	for i: int in mini(available.size(), pickups.size()):
		pickups[i].available = bool(available[i])
		pickups[i].visible = bool(available[i])


func _apply_down(id: int, value: bool) -> void:
	if not Net.is_host:
		if value:
			downed[id] = true
		else:
			downed.erase(id)
	if avatars.has(id):
		(avatars[id] as RemoteAvatar).set_downed(value)
	if id != Net.my_id:
		if value:
			hud.message("%s is down. Hold %s beside them." % [Net.players.get(id, {}).get("name", "A colleague"), SettingsManager.binding_label("interact")], 5.0)
		return
	player.eye_height = 0.45 if value else FpsPlayer.EYE
	player.active = not value and state != "awaken"
	if value:
		player.set_blocking(false)
		hud.title_card("YOU ARE DOWN", 2.0)
		hud.message("A colleague can revive you.", 6.0)
	else:
		hud.message("Back on your feet.", 2.0)


# ---------------------------------------------------------------- messages

func _on_message(kind: String, data: Dictionary) -> void:
	match kind:
		"snap":
			if not Net.is_host:
				_apply_snapshot(data)
		"hq.state":
			if not Net.is_host:
				_apply_state(data)
		"hq.phase":
			_synced_state = "fight"
			if not Net.is_host:
				state = "transition"
				restored.assign(data["restored"])
				for id: String in map.terminals:
					var bad: bool = false
					for number: int in PHASE_TERMINALS:
						if number <= int(data["number"]) and (PHASE_TERMINALS[number] as Array).has(id) and not restored.has(id):
							bad = true
					(map.terminals[id] as HQTerminal).set_state("bad" if bad else "ok")
			_present_phase(int(data["number"]))
			if not Net.is_host:
				player.active = not downed.has(Net.my_id)
				state = "fight"
		"hq.telegraph":
			var riny: RinyBoss = bosses[mini(int(data["i"]), bosses.size() - 1)]
			if player.global_position.distance_to(riny.global_position) < 16.0:
				var words: Dictionary = {"slash": "SWORD - block or back off!", "dash": "CHARGE - step aside!",
					"popups": "POP-UPS - block or dodge!", "slam": "SLAM - get clear or block!"}
				hud.warn(words[str(data["attack"])], float(data["seconds"]))
			if not Net.is_host:
				AudioManager.sfx("windup")
		"hq.say":
			AudioManager.announce("RINY: " + str(data["line"]), 1.25 - int(data["phase"]) * 0.15, 3.5)
		"hq.msg":
			hud.message(str(data["text"]), float(data["seconds"]))
		"hq.warn":
			AudioManager.sfx("alarm")
			hud.warn(str(data["text"]), float(data["seconds"]))
		"hq.sfx":
			AudioManager.sfx(str(data["name"]))
		"hq.popup":
			if not GameManager.has_upgrade("premium_license"):
				hud.fake_popup(POPUPS[int(data["index"]) % POPUPS.size()])
		"hq.identity":
			_swap_identity()
		"hq.swing":
			var id: int = int(data["id"])
			if avatars.has(id):
				var avatar: RemoteAvatar = avatars[id]
				avatar.swing(Vector3(0, 0, -1) if not Net.is_host else (actors[id] as FpsPlayer).forward())
				if avatar.position.distance_to(player.position) < 12.0:
					AudioManager.sfx("shot" if str(data["kind"]) == "stapler" else "swing", 1.0, -8.0)
		"hq.hurt":
			_on_damaged(float(data["amount"]), str(data["result"]))
			if not Net.is_host:
				AudioManager.sfx({"parried": "parry", "blocked": "block"}.get(data["result"], "hurt"))
		"hq.you":
			if not Net.is_host:
				player.max_health = float(data["max"])
				player.health = float(data["health"])
				player.has_stapler = bool(data["stapler"])
				player.ammo = int(data["ammo"])
				player.shield_time = float(data["shield"])
				player.overclock_time = float(data["overclock"])
		"hq.down":
			_apply_down(int(data["id"]), bool(data["down"]))
		"hq.door":
			if not Net.is_host:
				_apply_door(str(data["id"]), bool(data["open"]), bool(data["locked"]))
		"hq.pickups":
			if not Net.is_host:
				_apply_pickups(data["available"])
		"hq.term":
			restored.assign(data["restored"])
			if not Net.is_host:
				(map.terminals[str(data["id"])] as HQTerminal).set_state("ok")
			hud.message(str(data["text"]), 4.0)
			_refresh_boss_bar()
			if state == "victory":
				_victory_objective()
			else:
				_update_objective()
		"hq.popup_shot":
			if not Net.is_host:
				var shot: PopupProjectile = _popup(Vector3(data["x"], data["y"], data["z"]), Vector3(data["dx"], 0, data["dz"]), null)
				_projectiles[int(data["key"])] = shot
		"hq.gone":
			var key: int = int(data["key"])
			if is_instance_valid(_projectiles.get(key)):
				_projectiles[key].queue_free()
			_projectiles.erase(key)
		"hq.shock":
			_spawn_shockwave(Vector3(data["x"], 0, data["z"]), float(data["radius"]), float(data["seconds"]))
		"hq.clear":
			super._clear_hostiles()
			_decoys.clear()
			_projectiles.clear()
		"hq.walls":
			map.set_riny_walls(bool(data["on"]))
		"hq.fall":
			if not Net.is_host:
				var riny: RinyBoss = bosses[mini(int(data["i"]), bosses.size() - 1)]
				if int(data["phase"]) >= 3:
					state = "defeating"
					AudioManager.play_music("", 0.3)
					riny.dissolve()
				else:
					AudioManager.sfx("glitch")
		"hq.clock":
			hud.objective.text = hud.objective.text.get_slice("  [", 0) + "  [%d:%02d]" % [int(data["left"]) / 60, int(data["left"]) % 60]
		"hq.victory":
			restored.assign(data["restored"])
			_synced_state = "victory"
			_on_boss_defeated()
			for riny: RinyBoss in bosses:
				riny.visible = false
				riny.collision_layer = 0
		"hq.wipe":
			state = "dead"
			player.active = false
			AudioManager.play_music("", 0.3)
			AudioManager.sfx("power_down")
			hud.title_card(str(data["title"]), 3.0)
			hud.message(str(data["text"]), 4.0)
		"hq.finale":
			start_finale()
		"hq.credits":
			_play_credits(bool(data["checked"]))
		"hq.summary":
			_show_summary(data)


func _victory_objective() -> void:
	var left: int = 6 - restored.size()
	hud.objective.text = "Return to your desk." + ("" if left == 0 else " (%d terminals are still corrupted.)" % left)


# ---------------------------------------------------------------- interaction

func _on_attack(_weapon: String) -> void:
	var near: bool = bosses.any(func(riny: RinyBoss) -> bool: return riny.visible and riny.global_position.distance_to(player.global_position) < 3.4)
	var kind: String = "stapler" if not near and player.has_stapler and (player.ammo > 0 or player.infinite_ammo) else "stamp"
	hud.swing(kind)
	AudioManager.sfx("shot" if kind == "stapler" else "swing")
	Net.send("boss.attack", {})


func _downed_in_reach() -> int:
	for id: int in downed:
		if id != Net.my_id and avatars.has(id) and _near((avatars[id] as RemoteAvatar).position, 2.4):
			return id
	return 0


func _interact(_delta: float) -> void:
	hud.prompt.text = ""
	var terminal_id: String = ""
	var peer: int = 0
	if player.active:
		var key: String = SettingsManager.binding_label("interact")
		var mate: int = _downed_in_reach()
		var terminal: HQTerminal = corrupted_terminal_in_reach()
		var desk: Vector3 = map.cell_center(Vector2i(5, 20))
		if mate != 0:
			hud.prompt.text = "Hold %s to revive %s" % [key, Net.players.get(mate, {}).get("name", "your colleague")]
			if Input.is_action_pressed("interact"):
				peer = mate
		elif terminal != null:
			var note: String = " (needs two people)" if modifiers.get("teamwork", false) and Net.players.size() > 1 else ""
			hud.prompt.text = "Hold %s to restore the %s terminal%s" % [key, terminal.room, note]
			if Input.is_action_pressed("interact"):
				terminal_id = terminal.id
		elif state == "victory" and _near(desk, 3.3) and _looking_at(desk):
			hud.prompt.text = "%s: Sit down and log in (brings everyone)" % key
			if Input.is_action_just_pressed("interact"):
				Net.send("boss.desk", {})
		else:
			for id: String in map.doors:
				var door: HQDoor = map.doors[id]
				if _near(door.global_position, 2.7) and _looking_at(door.global_position):
					hud.prompt.text = "%s: This wall sounds hollow" % key if door.hidden_door and not door.is_open else "%s: %s door" % [key, "Close" if door.is_open else "Open"]
					if Input.is_action_just_pressed("interact"):
						Net.send("boss.door", {"id": id})
					break
	if terminal_id != _hold_terminal:
		if not _hold_terminal.is_empty():
			Net.send("boss.term", {"id": _hold_terminal, "holding": false})
		if not terminal_id.is_empty():
			Net.send("boss.term", {"id": terminal_id, "holding": true})
		_hold_terminal = terminal_id
	if peer != _hold_peer:
		if _hold_peer != 0:
			Net.send("boss.revive", {"peer": _hold_peer, "holding": false})
		if peer != 0:
			Net.send("boss.revive", {"peer": peer, "holding": true})
		_hold_peer = peer


# ---------------------------------------------------------------- the ending

func _roll_credits(checked: bool) -> void:
	if Net.is_host:
		checked_record = checked_record or checked
		Net.broadcast("hq.credits", {"checked": checked_record})
		return
	Net.send("boss.finale_done", {"checked": checked})
	hud.message("Waiting for the host to finish logging in...", 30.0)


func _play_credits(checked: bool) -> void:
	if credits != null:
		return
	state = "finale"
	player.active = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if finale != null:
		finale.queue_free()
		finale = null
	super._roll_credits(checked)


func conclude() -> void:
	if not Net.is_host:
		return
	var names: Array = []
	for row: Array in CoopData.BOSS_MODIFIERS:
		if modifiers.get(row[0], false):
			names.append(row[1])
	var record: Dictionary = {"time": float(Net.game.boss_run.get("elapsed", 0.0)), "difficulty": GameManager.difficulty(),
		"modifiers": names, "players": (Net.game.boss_run.get("stats", {}) as Dictionary).values(),
		"terminals": restored.size(), "replay": boss_replay}
	Net.game.record_boss(record)
	if boss_replay:
		Net.broadcast("hq.summary", record)
		return
	GameManager.complete_boss()
	AudioManager.stop_all()
	Net.game.show_ending(Endings.evaluate_victory(GameManager.campaign, restored.size(), checked_record))


func _show_summary(record: Dictionary) -> void:
	if credits != null:
		credits.queue_free()
		credits = null
	state = "finale"
	var panel: PanelContainer = UIKit.panel(UIKit.PAPER, UIKit.INK, 14)
	panel.name = "BossSummary"
	UIKit.place(panel, Rect2(180, 60, 600, 400))
	add_child(panel)
	var column: VBoxContainer = UIKit.vbox(8)
	panel.add_child(column)
	column.add_child(UIKit.label("BOSS REPLAY COMPLETE", 18, UIKit.BLUE))
	var seconds: int = int(record["time"])
	column.add_child(UIKit.label("Time %d:%02d    %s    Terminals %d/6" % [seconds / 60, seconds % 60,
		SettingsManager.DIFFICULTY_NAMES[int(record["difficulty"])], int(record["terminals"])], 14))
	var list: String = ", ".join(PackedStringArray(record["modifiers"]))
	column.add_child(UIKit.label("Modifiers: %s" % (list if not list.is_empty() else "none"), 12, UIKit.TEAL, true))
	for row: Dictionary in record["players"]:
		column.add_child(UIKit.label("%s:  %d damage,  %d revives,  %d terminals,  down %d times" % [
			row["name"], int(row["damage"]), int(row["revives"]), int(row["terminals"]), int(row["downs"])], 12))
	var back: Button = UIKit.button("Return everyone to the lobby" if Net.is_host else "Waiting for the host",
		func() -> void: Net.game.return_to_lobby(), Vector2(260, 34))
	back.name = "ToLobby"
	back.disabled = not Net.is_host
	column.add_child(back)
	var leave: Button = UIKit.button("Leave Session", leave_session, Vector2(180, 30))
	leave.name = "LeaveSession"
	column.add_child(leave)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


# ---------------------------------------------------------------- automated play

## Used by tests/mp_bot.gd. Drives the same movement, attack and interaction
## paths a person uses; the host validates every step as usual.
func bot_step() -> void:
	pace = 0.05
	# Steps are placed directly, so furniture must not shove the body back.
	player.collision_mask = 0
	Input.action_release("interact")
	if finale != null:
		var button: Button = finale.find_child("ClockOut", true, false) as Button
		if button != null and not button.disabled and not _bot_clocked_out:
			_bot_clocked_out = true
			button.pressed.emit()
		return
	if credits != null:
		if Net.is_host:
			credits.finish()
		return
	if not player.active or downed.has(Net.my_id):
		return
	for id: int in downed:
		if avatars.has(id):
			if _bot_go((avatars[id] as RemoteAvatar).position, 1.8):
				Input.action_press("interact")
			return
	# Everyone takes them in the same order, so two-person terminals get two people.
	var bad: HQTerminal = null
	for id: String in map.terminals:
		var terminal: HQTerminal = map.terminals[id]
		if terminal.state == "bad" and not _bot_path(terminal.global_position).is_empty():
			bad = terminal
			break
	# The host keeps Riny busy and the others mend terminals.
	if bad != null and (not Net.is_host or boss.phase == 3 and boss.terminals_restored < 3 or modifiers.get("teamwork", false)):
		if _bot_go(bad.global_position, 1.9):
			Input.action_press("interact")
		return
	if state == "explore":
		_bot_go(map.cell_center(Vector2i(10, 17)), 0.5)
	elif state in ["fight", "intro", "transition"]:
		var target: RinyBoss = null
		for riny: RinyBoss in bosses:
			if riny.visible and riny.health > 0.0 and (target == null or _flat(riny.global_position) < _flat(target.global_position)):
				target = riny
		if target != null and _bot_go(target.global_position, 2.2):
			player.attack()
	elif state == "victory" and Net.is_host:
		var desk: Vector3 = map.cell_center(Vector2i(5, 20))
		if _bot_go(desk, 2.6):
			Input.action_press("interact")


var _bot_clocked_out: bool = false


func _flat(point: Vector3) -> float:
	return Vector2(point.x - player.global_position.x, point.z - player.global_position.z).length()


func _bot_face(point: Vector3) -> void:
	var to: Vector3 = point - player.global_position
	if Vector2(to.x, to.z).length() > 0.05:
		player.rotation.y = atan2(-to.x, -to.z)


## Cells from here to there, avoiding locked doors. Empty when there is no way.
func _bot_path(to: Vector3) -> Array:
	var start: Vector2i = map.world_to_cell(player.global_position)
	var goal: Vector2i = map.world_to_cell(to)
	var locked: Array = []
	for id: String in map.doors:
		if (map.doors[id] as HQDoor).locked:
			locked.append(map.world_to_cell((map.doors[id] as HQDoor).global_position))
	var from: Dictionary = {start: start}
	var queue: Array = [start]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		if cell == goal:
			var path: Array = []
			while cell != start:
				path.push_front(cell)
				cell = from[cell]
			path.push_front(start)
			return path
		for step: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + step
			if not from.has(next) and map.is_floor(next) and not locked.has(next):
				from[next] = cell
				queue.append(next)
	return []


## One step toward a point. True once close enough and facing it.
func _bot_go(to: Vector3, reach: float) -> bool:
	if _flat(to) <= reach and _clear_line(player.global_position + Vector3(0, 1, 0), to + Vector3(0, 1, 0)):
		_bot_face(to)
		return true
	var path: Array = _bot_path(to)
	if path.is_empty():
		return false
	var waypoint: Vector3 = to if path.size() < 2 else map.cell_center(path[1])
	if path.size() >= 2:
		# Only step back to the cell centre when off to one side, or doorframes get in the way.
		var along: Vector2 = Vector2(path[1] - path[0])
		var off: Vector3 = player.global_position - map.cell_center(path[0])
		if absf(Vector2(off.x, off.z).cross(along)) > 0.6:
			waypoint = map.cell_center(path[0])
	_bot_face(waypoint)
	for id: String in map.doors:
		var door: HQDoor = map.doors[id]
		if not door.is_open and not door.locked and _flat(door.global_position) < 2.7:
			Net.send("boss.door", {"id": id})
			return false
	player.global_position = player.global_position.move_toward(Vector3(waypoint.x, player.global_position.y, waypoint.z), 0.55)
	return false
