extends Control
## Day 16. The last shift, on foot: explore, survive Riny's three phases,
## then go back to the desk and verify yourself.

const PLAYER_SCENE: PackedScene = preload("res://scenes/headquarters/player.tscn")
const BOSS_SCENE: PackedScene = preload("res://scenes/bosses/riny_boss.tscn")

## Phase 2 terminals and the doors each one controls.
const LOCK_GROUPS: Dictionary = {"security": ["maint_storage", "storage_lab"], "cubicles": ["maint_exec"], "break": ["maint_lab"]}
const PHASE_TERMINALS: Dictionary = {2: ["security", "cubicles", "break"], 3: ["server", "lab", "ceo"]}

## kind, cell, note id
const PICKUPS: Array = [
	["stapler", Vector2i(13, 16), ""], ["coffee", Vector2i(6, 11), ""], ["coffee", Vector2i(20, 19), ""],
	["coffee", Vector2i(13, 9), ""], ["coffee", Vector2i(25, 22), ""], ["coffee", Vector2i(30, 15), ""],
	["coffee", Vector2i(30, 9), ""], ["coffee", Vector2i(7, 4), ""], ["coffee", Vector2i(18, 1), ""],
	["ammo", Vector2i(9, 3), ""], ["ammo", Vector2i(16, 23), ""], ["ammo", Vector2i(22, 6), ""], ["ammo", Vector2i(19, 21), ""],
	["firewall", Vector2i(3, 7), ""], ["firewall", Vector2i(25, 9), ""],
	["overclock", Vector2i(22, 11), ""], ["overclock", Vector2i(19, 23), ""],
	["antivirus", Vector2i(20, 9), ""], ["antivirus", Vector2i(3, 1), ""],
	["note", Vector2i(25, 15), "lab"], ["note", Vector2i(3, 14), "break"], ["note", Vector2i(2, 6), "security"],
	["note", Vector2i(30, 1), "ceo"], ["note", Vector2i(24, 18), "storage"], ["note", Vector2i(28, 9), "exec"],
	["note", Vector2i(1, 1), "closet"],
]

const NOTES: Dictionary = {
	"lab": "REGISTRY, PAGE 1. Employee 0001: (blank). \"Nobody ever typed Winy in. Winy was just already here. Do not fix this.\"",
	"break": "Fridge note: \"Whoever labels their lunch RINY, we know you are Winy. Whoever labels it WINY, we know you are Riny.\"",
	"security": "Guard log: \"Somebody is at the verification desk after hours. Very thorough. Approving everyone.\"",
	"ceo": "Memo from the CEO: \"Please stop asking who the CEO is. It is a sensitive time for all of us.\"",
	"storage": "Box label: RETURNED WINYS. Do not stack more than three.",
	"exec": "Calendar: \"Day 16 - do not schedule. Day 16 - do not schedule. Day 16 - do not -\"",
	"closet": "Closet 43 holds forty-three attendance sheets, all signed \"present\". Somebody was covering for you.",
}

const ANNOUNCEMENTS: Array[String] = [
	"Attention. Only one Winy may be Winy at a time.",
	"The elevator is out of identity. Please use the stairs. There are no stairs.",
	"Employee of the month is... kzzt... also Riny.",
	"Your parking space has been reassigned.",
	"Scheduled maintenance of reality begins now.",
	"Would the owner of the oversized sword please move it from the fire exit.",
]

const POPUPS: Array[String] = [
	"WinyOS\nBack up to a Winy account to continue running.",
	"WinyOS\nRiny would like to know your location.",
	"Update 11.0.43\nRestart now? (Yes) (Also yes)",
	"WinyOS\nYour identity is almost full. Buy more?",
]

var state: String = "explore"
var pace: float = 1.0
var boss_replay: bool = false
var modifiers: Dictionary = {}
var restored: Array[String] = []
var damage_multiplier: float = 1.0
var restore_seconds: float = 4.0
var checked_record: bool = false
var awaken_line: String = "...you are at your desk. You have never been able to stand up before."

var view: SubViewportContainer
var viewport: SubViewport
var world: Node3D
var map: HeadquartersMap
var player: FpsPlayer
var boss: RinyBoss
var hud: Day16Hud
var pause_menu: PauseMenu
var finale: FinaleScreen
var credits: CreditsRoll
var pickups: Array[HQPickup] = []

var _shockwaves: Array[Dictionary] = []
var _announce_timer: float = 25.0
var _popup_timer: float = 8.0
var _identity_timer: float = 0.0
var _hint_cooldown: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if GameManager.campaign.is_empty():
		GameManager.campaign = GameManager.new_campaign(GameManager.difficulty_setting())
	GameManager.ensure_campaign()
	boss_replay = bool(SceneManager.params.get("boss_replay", false))
	modifiers = GameManager.boss_options if boss_replay else {}
	SceneManager.place_subtitles(250.0, 452.0, 460.0)
	_build_world()
	_build_interface()
	_configure()
	_place_pickups()
	SettingsManager.changed.connect(apply_settings)
	AudioManager.play_ambience("amb_hq")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	var checkpoint: Dictionary = GameManager.campaign.get("boss", {})
	if int(checkpoint.get("phase", 0)) >= 1:
		_resume(checkpoint)
	elif bool(SceneManager.params.get("awaken", false)):
		_awaken()
	else:
		_explore()


# ---------------------------------------------------------------- setup

func _build_world() -> void:
	view = SubViewportContainer.new()
	view.stretch = true
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.stretch_shrink = clampi(int(SettingsManager.value("render_shrink")), 1, 6)
	add_child(view)
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.add_child(viewport)
	world = Node3D.new()
	viewport.add_child(world)
	map = HeadquartersMap.new()
	world.add_child(map)
	map.build()
	player = PLAYER_SCENE.instantiate()
	world.add_child(player)
	_put_at_desk()
	boss = BOSS_SCENE.instantiate()
	world.add_child(boss)
	boss.target = player
	boss.visible = false
	boss.collision_layer = 0
	boss.global_position = map.cell_center(Vector2i(10, 6))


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
	pause_menu.quit_requested.connect(GameManager.to_menu)
	hud.retry_requested.connect(retry)
	hud.surrender_requested.connect(func() -> void: GameManager.show_ending("riny_takeover", "menu"))
	hud.menu_requested.connect(GameManager.to_menu)

	player.attack_started.connect(_on_attack)
	player.damaged.connect(_on_damaged)
	player.died.connect(_on_died)
	boss.telegraph.connect(_on_telegraph)
	boss.spoke.connect(func(line: String) -> void: AudioManager.announce("RINY: " + line, 1.25 - boss.phase * 0.15, 3.5))
	boss.health_changed.connect(func() -> void: hud.update_boss(boss))
	boss.phase_cleared.connect(_on_phase_cleared)
	boss.wants_projectiles.connect(_spawn_projectile)
	boss.wants_decoys.connect(_spawn_decoys)
	boss.wants_identity_swap.connect(_swap_identity)
	boss.shockwave.connect(_spawn_shockwave)
	boss.defeated.connect(_on_boss_defeated)
	for id: String in map.terminals:
		(map.terminals[id] as HQTerminal).restored.connect(_on_terminal_restored)


## Difficulty, upgrades bought during the campaign, and boss replay modifiers.
func _configure() -> void:
	var level: int = GameManager.difficulty()
	boss.warning_scale = [1.35, 1.0, 0.85][level]
	boss.damage_scale = [0.6, 1.0, 1.3][level]
	boss.speed_scale = [0.9, 1.0, 1.08][level]
	damage_multiplier = [1.4, 1.0, 0.9][level]
	restore_seconds = [3.0, 4.0, 5.0][level]
	if GameManager.has_upgrade("questions"):
		boss.warning_scale *= 1.15
	if GameManager.has_upgrade("db_recovery"):
		restore_seconds *= 0.6
	if GameManager.has_upgrade("auto_signature"):
		player.parry_window = 0.4
	if GameManager.has_upgrade("fast_scanner"):
		player.ammo_recharge = 0.8
	if GameManager.has_upgrade("furniture"):
		player.max_health = 125.0
	player.health = player.max_health
	hud.minimap.show_boss = GameManager.has_upgrade("better_cameras")
	if GameManager.has_upgrade("monitor_space"):
		hud.minimap.cell_px = 5.0
		hud.minimap.position = Vector2(786, 10)
		hud.identity.position.y = 138.0
	if modifiers.get("caffeinated", false):
		boss.speed_scale *= 1.35
	if modifiers.get("glass", false):
		player.damage_taken_scale = 2.0
		damage_multiplier *= 2.0
	if modifiers.get("bottomless", false):
		player.has_stapler = true
		player.infinite_ammo = true
		player.ammo = player.max_ammo
	if modifiers.get("tiny_riny", false):
		boss.scale = Vector3.ONE * 0.55
	hud.set_bare(bool(modifiers.get("no_hud", false)))


func _place_pickups() -> void:
	var level: int = GameManager.difficulty()
	var list: Array = PICKUPS.duplicate()
	if GameManager.has_upgrade("decorations"):
		list.append(["coffee", Vector2i(12, 23), ""])
	for row: Array in list:
		var kind: String = row[0]
		var respawn: float = 0.0
		if kind == "coffee":
			respawn = [25.0, 40.0, 60.0][level]
		elif kind == "ammo":
			respawn = 30.0
		elif kind == "firewall" or kind == "overclock":
			respawn = 45.0
		var pickup: HQPickup = HQPickup.new()
		pickup.setup(kind, respawn, row[2])
		pickup.through_walls = GameManager.has_upgrade("document_analysis")
		pickup.position = map.cell_center(row[1])
		world.add_child(pickup)
		pickups.append(pickup)


func apply_settings() -> void:
	view.stretch_shrink = clampi(int(SettingsManager.value("render_shrink")), 1, 6)
	player.camera.fov = SettingsManager.number("fov")


func _put_at_desk() -> void:
	player.global_position = map.cell_center(Vector2i(4, 20))
	player.rotation = Vector3(0, -PI / 2, 0)
	player.camera.rotation = Vector3.ZERO


func _capture() -> void:
	if state != "dead" and state != "finale":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _wait(seconds: float) -> void:
	await get_tree().create_timer(maxf(0.02, seconds * pace), false).timeout


# ---------------------------------------------------------------- flow

func _awaken() -> void:
	state = "awaken"
	player.active = false
	AudioManager.play_music("", 0.2)
	var lids: Array[ColorRect] = []
	for i: int in 2:
		var lid: ColorRect = ColorRect.new()
		lid.color = Color.BLACK
		lid.mouse_filter = Control.MOUSE_FILTER_IGNORE
		UIKit.place(lid, Rect2(0, i * 270, 960, 270))
		add_child(lid)
		lids.append(lid)
	move_child(pause_menu, -1)
	player.camera.rotation.x = -1.0
	await _wait(1.2)
	var open: Tween = create_tween().set_parallel(true)
	open.tween_property(lids[0], "position:y", -270.0, 2.6 * pace).set_trans(Tween.TRANS_SINE)
	open.tween_property(lids[1], "position:y", 540.0, 2.6 * pace).set_trans(Tween.TRANS_SINE)
	open.tween_property(player.camera, "rotation:x", 0.0, 3.0 * pace).set_delay(0.6 * pace)
	await _wait(1.6)
	hud.message(awaken_line, 4.0)
	await _wait(2.4)
	for lid: ColorRect in lids:
		lid.queue_free()
	AudioManager.announce("Good morning. This is your sixteenth day. There is no sixteenth day.", 0.75, 5.0)
	hud.title_card("DAY 16", 2.0)
	_explore()


func _explore() -> void:
	state = "explore"
	player.active = true
	AudioManager.play_music("office_uneasy", 2.0)
	hud.objective.text = "Leave your office."
	hud.message("WASD to move, mouse to look, E for doors, left click to stamp, right click to block.", 7.0)


## Riny steps out at the far end of the main hall.
func start_intro() -> void:
	if state != "explore":
		return
	state = "intro"
	boss.set_phase(1)
	_show_boss(map.cell_center(Vector2i(10, 9)))
	AudioManager.play_music("boss1", 0.4)
	AudioManager.sfx("roar")
	hud.title_card("RINY", 2.2)
	hud.update_boss(boss)
	hud.boss_box.visible = true
	hud.objective.text = "RINY has a sword. Stamp him. Block or back away when he winds up."
	boss.say("THERE you are. I have been verifying myself all morning.")
	_checkpoint()
	await _wait(3.0)
	if state == "intro":
		state = "fight"
		boss.start_chase()


func _show_boss(at: Vector3) -> void:
	boss.global_position = at
	boss.visible = true
	boss.collision_layer = 8


func _resume(checkpoint: Dictionary) -> void:
	restored.clear()
	for id: Variant in checkpoint.get("restored", []):
		restored.append(str(id))
	if bool(checkpoint.get("stapler", false)):
		_give_stapler(int(checkpoint.get("ammo", player.max_ammo)))
	player.active = true
	hud.message("Checkpoint restored.", 3.0)
	_enter_phase(clampi(int(checkpoint.get("phase", 1)), 1, 3))


func _enter_phase(number: int) -> void:
	state = "transition"
	boss.set_phase(number)
	boss.state = RinyBoss.State.TRANSITION
	_apply_terminals(number)
	boss.terminals_restored = _restored_in(3)
	_show_boss(map.spawn_point(player.global_position, 14.0, 20.0))
	hud.boss_box.visible = true
	hud.update_boss(boss)
	AudioManager.sfx("roar", 1.0 if number < 3 else 0.7)
	match number:
		1:
			AudioManager.play_music("boss1", 0.4)
			hud.title_card("RINY", 2.0)
		2:
			AudioManager.play_music("boss2", 0.4)
			map.set_corruption(0.45)
			hud.title_card("RINY PRO", 2.4)
			boss.say("Introducing Riny Pro. Some doors are now a premium feature.")
		3:
			AudioManager.play_music("boss3", 0.2)
			map.set_corruption(1.0)
			map.set_riny_walls(true)
			hud.title_card("RINY  ENTERPRISE  EDITION", 3.2)
			boss.say("PER MY LAST EMAIL: there is only one employee of this company now.")
	_update_objective()
	_checkpoint()
	await _wait(2.4)
	if state == "transition":
		state = "fight"
		boss.start_chase()


func _restored_in(phase: int) -> int:
	var count: int = 0
	for id: String in PHASE_TERMINALS[phase]:
		if restored.has(id):
			count += 1
	return count


## Corrupts this phase's terminals and locks or unlocks doors to match.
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
	elif phase == 2:
		var room: String = map.room_name_at(player.global_position)
		for id: String in LOCK_GROUPS:
			if restored.has(id):
				continue
			for door_id: String in LOCK_GROUPS[id]:
				var door: HQDoor = map.doors[door_id]
				# Never shut the player in.
				if room in ["Storage", "WinyOS Development Lab"] and door_id != "maint_exec":
					continue
				if door.global_position.distance_to(player.global_position) < 2.4:
					continue
				door.set_locked(true)


func unlock_all() -> void:
	for id: String in map.doors:
		var door: HQDoor = map.doors[id]
		door.shortcut = false
		if door.locked:
			door.set_locked(false)


func _update_objective() -> void:
	match boss.phase:
		1:
			hud.objective.text = "Defeat RINY. Find better office supplies."
		2:
			hud.objective.text = "RINY PRO locked doors. Restore terminals (%d/3) to reopen them and weaken him." % _restored_in(2)
		3:
			hud.objective.text = "Restore the Server, Lab and CEO terminals (%d/3), then finish him." % _restored_in(3)


func _on_phase_cleared(phase: int) -> void:
	_clear_hostiles()
	if phase >= 3:
		state = "defeating"
		AudioManager.play_music("", 0.3)
		AudioManager.announce("RINY: I was... registered... as... everyone...", 0.6, 4.0)
		hud.objective.text = ""
		return
	state = "transition"
	AudioManager.sfx("glitch")
	boss.say("Fine. FINE. I am installing an update." if phase == 1 else "Escalating this. To myself.")
	await _wait(1.8)
	player.heal(40.0)
	_enter_phase(phase + 1)


func _on_boss_defeated() -> void:
	state = "victory"
	boss.visible = false
	boss.collision_layer = 0
	hud.boss_box.visible = false
	_clear_hostiles()
	unlock_all()
	map.set_riny_walls(false)
	map.set_corruption(0.0)
	AudioManager.stop_all()
	AudioManager.sfx("power_down")
	var left: int = 6 - restored.size()
	hud.objective.text = "Return to your desk." + ("" if left == 0 else " (%d terminals are still corrupted.)" % left)
	hud.message("Silence.", 4.0)


func start_finale() -> void:
	if state != "victory":
		return
	state = "finale"
	player.active = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	SceneManager.clear_subtitle()
	finale = FinaleScreen.new()
	finale.pace = pace
	finale.can_check = GameManager.DISCOVERIES.keys().all(func(id: String) -> bool: return GameManager.has_discovery(id))
	add_child(finale)
	move_child(pause_menu, -1)
	finale.finished.connect(_roll_credits)


func _roll_credits(checked: bool) -> void:
	checked_record = checked
	AudioManager.play_music("credits", 1.0)
	credits = CreditsRoll.new()
	add_child(credits)
	credits.finished.connect(conclude)


func conclude() -> void:
	if boss_replay:
		GameManager.profile()["boss_wins"] = int(GameManager.profile().get("boss_wins", 0)) + 1
		SaveManager.save_game()
		GameManager.to_menu()
		return
	GameManager.complete_boss()
	AudioManager.stop_all()
	GameManager.show_ending(Endings.evaluate_victory(GameManager.campaign, restored.size(), checked_record), "menu")


func _on_died() -> void:
	state = "dead"
	boss.state = RinyBoss.State.DORMANT
	_clear_hostiles()
	AudioManager.play_music("", 0.3)
	AudioManager.sfx("power_down")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.show_death(not boss_replay and not GameManager.replay)


func retry() -> void:
	SceneManager.goto(GameManager.DAY16_SCENE, {"awaken": false, "boss_replay": boss_replay})


func _checkpoint() -> void:
	GameManager.campaign["boss"] = {
		"phase": boss.phase, "restored": Array(restored),
		"stapler": player.has_stapler, "ammo": player.ammo,
	}
	GameManager.persist()


func _save_requested() -> void:
	if GameManager.replay:
		pause_menu.status.text = "Replays are not saved."
		return
	GameManager.persist()
	pause_menu.status.text = "Saved. You will resume from the last checkpoint."


# ---------------------------------------------------------------- frame

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and player.active:
		player.apply_look((event as InputEventMouseMotion).relative)


func _unhandled_input(event: InputEvent) -> void:
	if state == "dead" or state == "finale":
		return
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		pause_menu.open()
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_capture()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and pause_menu != null and state == "fight":
		pause_menu.open()


func _physics_process(delta: float) -> void:
	if state == "dead" or state == "finale":
		return
	hud.update_player(player)
	_hint_cooldown -= delta
	if state == "explore" and map.world_to_cell(player.global_position).x >= 8:
		start_intro()
	_open_doors_for_boss()
	_collect_pickups()
	_interact(delta)
	_update_shockwaves(delta)
	_update_mood(delta)


func _open_doors_for_boss() -> void:
	if not boss.visible:
		return
	for id: String in map.doors:
		var door: HQDoor = map.doors[id]
		if not door.is_open and not door.locked and door.global_position.distance_to(boss.global_position) < 2.4:
			door.shortcut = false
			door.open()


func _update_mood(delta: float) -> void:
	_announce_timer -= delta
	if _announce_timer <= 0.0 and state in ["explore", "fight"]:
		_announce_timer = randf_range(30.0, 55.0)
		AudioManager.announce(ANNOUNCEMENTS[randi() % ANNOUNCEMENTS.size()], randf_range(0.6, 0.9), 4.5)
	var intensity: float = 0.0
	if state == "fight" and boss.phase >= 2:
		intensity = 0.25 if boss.phase == 2 else 0.5
		_popup_timer -= delta
		if _popup_timer <= 0.0:
			_popup_timer = randf_range(9.0, 16.0)
			if not GameManager.has_upgrade("premium_license"):
				hud.fake_popup(POPUPS[randi() % POPUPS.size()])
	hud.glitch.intensity = intensity
	if _identity_timer > 0.0:
		_identity_timer -= delta
		if _identity_timer <= 0.0:
			_restore_identity()


# ---------------------------------------------------------------- interaction

func _near(point: Vector3, reach: float) -> bool:
	var to: Vector3 = point - player.global_position
	return Vector2(to.x, to.z).length() < reach


func _looking_at(point: Vector3) -> bool:
	var to: Vector3 = (point - player.global_position) * Vector3(1, 0, 1)
	return to.length() < 0.8 or player.forward().dot(to.normalized()) > 0.35


func corrupted_terminal_in_reach() -> HQTerminal:
	for id: String in map.terminals:
		var terminal: HQTerminal = map.terminals[id]
		if terminal.state == "bad" and _near(terminal.global_position, 2.4) and _looking_at(terminal.global_position):
			return terminal
	return null


func _interact(delta: float) -> void:
	hud.prompt.text = ""
	if not player.active:
		return
	var key: String = SettingsManager.binding_label("interact")
	var terminal: HQTerminal = corrupted_terminal_in_reach()
	if terminal != null:
		hud.prompt.text = "Hold %s to restore the %s terminal" % [key, terminal.room]
		if Input.is_action_pressed("interact"):
			terminal.work(delta, restore_seconds)
		return
	var desk: Vector3 = map.cell_center(Vector2i(5, 20))
	if state == "victory" and _near(desk, 3.3) and _looking_at(desk):
		hud.prompt.text = "%s: Sit down and log in" % key
		if Input.is_action_just_pressed("interact"):
			start_finale()
		return
	for id: String in map.doors:
		var door: HQDoor = map.doors[id]
		if _near(door.global_position, 2.7) and _looking_at(door.global_position):
			if door.hidden_door and not door.is_open:
				hud.prompt.text = "%s: This wall sounds hollow" % key
			else:
				hud.prompt.text = "%s: %s door" % [key, "Close" if door.is_open else "Open"]
			if Input.is_action_just_pressed("interact"):
				var reply: String = door.interact(player.global_position)
				if not reply.is_empty():
					hud.message(reply, 3.0)
			return


func _collect_pickups() -> void:
	for pickup: HQPickup in pickups:
		if not pickup.available or not _near(pickup.global_position, 1.15):
			continue
		match pickup.kind:
			"coffee":
				if player.health >= player.max_health:
					continue
				player.heal(35.0)
				AudioManager.sfx("pickup")
				hud.message("Coffee. +35 health.", 2.0)
			"stapler":
				_give_stapler(player.max_ammo)
				AudioManager.sfx("power_up")
				hud.message("ENERGY STAPLER. Attacks at range when nothing is close enough to stamp.", 5.0)
			"ammo":
				if not player.has_stapler or player.ammo >= player.max_ammo:
					continue
				player.ammo = mini(player.max_ammo, player.ammo + 12)
				AudioManager.sfx("pickup")
				hud.message("Staple cartridge.", 2.0)
			"firewall":
				player.shield_time = 8.0
				AudioManager.sfx("power_up")
				hud.message("FIREWALL. Most damage is blocked for 8 seconds.", 3.0)
			"overclock":
				player.overclock_time = 8.0
				AudioManager.sfx("power_up")
				hud.message("OVERCLOCK. Faster, and no stamina cost, for 8 seconds.", 3.0)
			"antivirus":
				if boss.state == RinyBoss.State.DORMANT or not boss.visible:
					continue
				AudioManager.sfx("power_up", 1.3)
				boss.stun(3.5)
				boss.take_damage(30.0 * damage_multiplier)
				hud.message("ANTIVIRUS. Riny is being scanned and cannot move.", 3.5)
			"note":
				AudioManager.sfx("paper")
				hud.message(NOTES[pickup.note_id], 9.0)
				if pickup.note_id == "lab" and GameManager.add_discovery("lab_registry"):
					AudioManager.sfx("correct")
		pickup.take()


func _give_stapler(ammo: int) -> void:
	player.has_stapler = true
	player.ammo = clampi(ammo, 0, player.max_ammo)
	for pickup: HQPickup in pickups:
		if pickup.kind == "stapler":
			pickup.take()


func _on_terminal_restored(terminal: HQTerminal) -> void:
	if not restored.has(terminal.id):
		restored.append(terminal.id)
	if LOCK_GROUPS.has(terminal.id):
		for door_id: String in LOCK_GROUPS[terminal.id]:
			(map.doors[door_id] as HQDoor).set_locked(false)
	if state == "victory":
		var left: int = 6 - restored.size()
		hud.objective.text = "Return to your desk." + ("" if left == 0 else " (%d terminals are still corrupted.)" % left)
		hud.message("Terminal restored. Headquarters feels a little more real.", 4.0)
		return
	if boss.phase == 2 and LOCK_GROUPS.has(terminal.id):
		boss.strip(0.1)
		hud.message("Terminal restored. Doors reopened, and Riny Pro lost a feature.", 4.0)
	elif boss.phase == 3 and (PHASE_TERMINALS[3] as Array).has(terminal.id):
		boss.terminals_restored = _restored_in(3)
		hud.update_boss(boss)
		hud.message("Enterprise protection weakened." if boss.terminals_restored < 3 else "Enterprise license revoked. FINISH HIM, politely.", 4.0)
		boss.say("Stop that! Those are MY records now." if boss.terminals_restored < 3 else "My license! I never even read it!")
	else:
		hud.message("Terminal restored.", 3.0)
	_update_objective()
	if GameManager.difficulty() == 0 or boss.phase == 3:
		_checkpoint()


# ---------------------------------------------------------------- combat

func _targets() -> Array[Node3D]:
	var list: Array[Node3D] = []
	if boss.visible and boss.collision_layer != 0:
		list.append(boss)
	for node: Node in world.get_children():
		if node is RinyDecoy and not node.is_queued_for_deletion():
			list.append(node)
	return list


func _clear_line(from: Vector3, to: Vector3) -> bool:
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to, 3)
	return viewport.find_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _melee_target() -> Node3D:
	for target: Node3D in _targets():
		var to: Vector3 = (target.global_position - player.global_position) * Vector3(1, 0, 1)
		if to.length() < 3.1 and (to.length() < 0.9 or player.forward().dot(to.normalized()) > 0.55):
			if _clear_line(player.global_position + Vector3(0, 1.0, 0), target.global_position + Vector3(0, 1.0, 0)):
				return target
	return null


## Stamps any pop-up right in front of the player.
func _swat_popup() -> bool:
	for node: Node in world.get_children():
		if node is PopupProjectile and not node.is_queued_for_deletion():
			var to: Vector3 = ((node as PopupProjectile).global_position - player.global_position) * Vector3(1, 0, 1)
			if to.length() < 2.8 and player.forward().dot(to.normalized()) > 0.6:
				node.queue_free()
				return true
	return false


## Stapler aim, with a little forgiveness for flat sprites.
func _staple_target() -> Node3D:
	var eye: Vector3 = player.camera.global_position
	var aim: Vector3 = -player.camera.global_transform.basis.z
	var best: Node3D = null
	var best_angle: float = 0.12
	for target: Node3D in _targets():
		var centre: Vector3 = target.global_position + Vector3(0, 1.15 * target.scale.y, 0)
		var to: Vector3 = centre - eye
		if to.length() > 28.0:
			continue
		var angle: float = aim.angle_to(to.normalized()) - atan2(0.55, to.length())
		if angle < best_angle and _clear_line(eye, centre):
			best_angle = angle
			best = target
	return best


func _on_attack(_weapon: String) -> void:
	var close: Node3D = _melee_target()
	if close != null:
		hud.swing("stamp")
		AudioManager.sfx("swing")
		_damage(close, 18.0)
		return
	if _swat_popup():
		hud.swing("stamp")
		AudioManager.sfx("stamp")
		return
	if player.has_stapler and (player.ammo > 0 or player.infinite_ammo):
		hud.swing("stapler")
		AudioManager.sfx("shot")
		if not player.infinite_ammo:
			player.ammo -= 1
		var far: Node3D = _staple_target()
		if far != null:
			_damage(far, 12.0)
		return
	hud.swing("stamp")
	AudioManager.sfx("swing", 0.9)


func _damage(target: Node3D, amount: float) -> void:
	if target == boss:
		var dealt: float = boss.take_damage(amount * damage_multiplier)
		if dealt < amount * 0.6 and boss.phase == 3 and boss.terminals_restored < 3 and _hint_cooldown <= 0.0:
			_hint_cooldown = 7.0
			hud.message("Enterprise protection absorbs it. Restore the terminals!", 3.0)
	elif target is RinyDecoy:
		(target as RinyDecoy).take_damage(amount * damage_multiplier)


func _on_damaged(amount: float, result: String) -> void:
	if result == "hit" and amount > 0.0:
		hud.hurt_flash()
	elif result == "parried":
		hud.warn("PARRY!", 0.8)
	elif result == "blocked":
		hud.warn("BLOCKED", 0.6)


func _on_telegraph(attack: String, seconds: float) -> void:
	var words: Dictionary = {
		"slash": "SWORD - block or back off!", "dash": "CHARGE - step aside!",
		"popups": "POP-UPS - block or dodge!", "slam": "SLAM - get clear or block!",
	}
	if boss.can_see_target() and boss.flat_distance() < 16.0:
		hud.warn(words[attack], seconds)


func _spawn_projectile(origin: Vector3, direction: Vector3) -> void:
	var projectile: PopupProjectile = PopupProjectile.new()
	projectile.target = player
	projectile.direction = direction.normalized()
	projectile.damage = 8.0 * boss.damage_scale
	world.add_child(projectile)
	projectile.global_position = origin


func _spawn_decoys() -> void:
	var live: int = _targets().size() - 1
	if live >= 2:
		return
	for side: int in [-1, 1]:
		var decoy: RinyDecoy = RinyDecoy.new()
		decoy.target = player
		decoy.phase = boss.phase
		decoy.damage = 6.0 * boss.damage_scale
		world.add_child(decoy)
		var spot: Vector3 = boss.global_position + boss.global_transform.basis.x * side * 1.2
		if not _clear_line(boss.global_position + Vector3(0, 1, 0), spot + Vector3(0, 1, 0)):
			spot = boss.global_position
		decoy.global_position = spot
	AudioManager.sfx("glitch", 1.2)
	hud.message("Decoys. The fake ones carry a question mark.", 3.0)


func _spawn_shockwave(origin: Vector3, radius: float, seconds: float) -> void:
	var ring: MeshInstance3D = MeshInstance3D.new()
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.0
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("#ff3355")
	torus.material = material
	ring.mesh = torus
	world.add_child(ring)
	ring.global_position = origin + Vector3(0, 0.3, 0)
	ring.scale = Vector3.ONE * 0.1
	_shockwaves.append({"origin": origin, "radius": radius, "seconds": seconds, "time": 0.0, "ring": ring, "hit": false})


func _update_shockwaves(delta: float) -> void:
	for wave: Dictionary in _shockwaves.duplicate():
		wave["time"] = float(wave["time"]) + delta
		var reach: float = float(wave["radius"]) * minf(1.0, float(wave["time"]) / float(wave["seconds"]))
		var ring: MeshInstance3D = wave["ring"]
		ring.scale = Vector3(maxf(0.1, reach), 1.0, maxf(0.1, reach))
		var origin: Vector3 = wave["origin"]
		var distance: float = Vector2(player.global_position.x - origin.x, player.global_position.z - origin.z).length()
		if not wave["hit"] and distance <= reach and reach - distance < 1.2:
			wave["hit"] = true
			if _clear_line(origin + Vector3(0, 1, 0), player.global_position + Vector3(0, 1, 0)):
				player.take_damage(15.0 * boss.damage_scale, origin)
		if float(wave["time"]) >= float(wave["seconds"]):
			ring.queue_free()
			_shockwaves.erase(wave)


func _clear_hostiles() -> void:
	for node: Node in world.get_children():
		if node is PopupProjectile or node is RinyDecoy:
			node.queue_free()
	for wave: Dictionary in _shockwaves:
		(wave["ring"] as Node).queue_free()
	_shockwaves.clear()
	_restore_identity()


## Enterprise Riny rewrites the employee badge on the HUD for a few seconds.
func _swap_identity() -> void:
	var names: Array[String] = ["TINY", "BINY", "RINY", "UNREGISTERED EMPLOYEE"]
	var chosen: String = names[randi() % names.size()]
	_restore_identity()
	_identity_timer = 6.0
	hud.identity.text = "IDENTITY: " + chosen
	hud.identity.modulate = Color(1.0, 0.55, 0.6)
	AudioManager.sfx("glitch")
	match chosen:
		"TINY":
			player.eye_height = 1.05
			hud.message("You have been re-registered as Tiny. You feel shorter.", 3.0)
		"BINY":
			hud.message("You are Biny now. Your office supplies are upside down.", 3.0)
			hud.weapon.flip_v = true
		"RINY":
			hud.message("The database says you are Riny. Do not believe the database.", 3.0)
		_:
			hud.message("You are not registered. The floor plan refuses to load.", 3.0)
			hud.minimap.visible = false


func _restore_identity() -> void:
	_identity_timer = 0.0
	player.eye_height = FpsPlayer.EYE
	hud.identity.text = "IDENTITY: WINY"
	hud.identity.modulate = Color.WHITE
	hud.weapon.flip_v = false
	hud.minimap.visible = true
