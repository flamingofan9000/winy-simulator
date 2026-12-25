class_name HuntView
extends CanvasLayer
## The chase, seen from inside it: a dark floor, a torch, and the Hollow One.
## A solo shift runs the rules here. In a shared session the host runs them and
## this only moves the player, draws what the host says and reports the torch.

## It got you. Solo shifts charge for the carpet; a host has already done so.
signal died
signal closed

const EYE: float = 1.6

var remote: bool = false
var sim: HuntSim = HuntSim.new()
## "intro", "playing", "dead", "escaped" or "paused".
var screen: String = "intro"
## Tests walk the player with this instead of the keys.
var autopilot: Vector2 = Vector2.ZERO

var _root: Control
var _viewport: SubViewport
var _camera: Camera3D
var _torch: SpotLight3D
var _monster: Node3D
var _head: Node3D
var _arms: Array[Node3D] = []
var _voice: AudioStreamPlayer3D
var _position: Vector2 = Vector2.ZERO
var _yaw: float = 0.0
var _wants_torch: bool = true
var _shown: Vector2 = Vector2(0, -8)
var _clock: Label
var _life: Label
var _battery: ProgressBar
var _hint: Label
var _red: ColorRect
var _face: TextureRect
var _card: PanelContainer
var _card_title: Label
var _card_text: Label
var _card_button: Button
var _beat: float = 0.0
var _send: float = 0.0
var _hurt: float = 0.0
var _scare: float = 0.0
var _last_hp: int = HuntSim.HEALTH
var _last_state: String = "wait"
var _time: float = 0.0
## What was playing before, to put back afterwards.
var _before: PackedStringArray


func _init() -> void:
	name = "Hunt"
	layer = 60


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.theme = get_tree().root.theme
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.gui_input.connect(_on_click)
	add_child(_root)
	var holder: SubViewportContainer = SubViewportContainer.new()
	holder.stretch = true
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(holder)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.audio_listener_enable_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	holder.add_child(_viewport)
	_build_world()
	_build_monster()
	_build_hud()
	_before = [AudioManager.current_music, AudioManager.current_ambience]
	AudioManager.play_music("")
	AudioManager.play_ambience("amb_hq")
	AudioManager.sfx("power_down", 0.7)
	_show_card("IT IS NOT LEAVING", "Stay alive for %d seconds.\n\nIt cannot move while your torch is on it. Hold the light on it and it will back off.\nThe torch runs out. When it screams, step SIDEWAYS.\n\nMove: WASD   Sprint: Shift   Look: mouse or arrow keys   Torch: F or right click" % int(HuntSim.SURVIVE), "Run")
	screen = "intro"


# ---------------------------------------------------------------- building

func _material(color: Color, glow: bool = false) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	if glow:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.disable_fog = true
	return material


func _box(parent: Node3D, at: Vector3, size: Vector3, color: Color, glow: bool = false) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	# Enough vertices for the torch to make a circle on big surfaces.
	mesh.subdivide_width = int(size.x * 2.0)
	mesh.subdivide_height = int(size.y * 2.0)
	mesh.subdivide_depth = int(size.z * 2.0)
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = _material(color, glow)
	instance.position = at
	parent.add_child(instance)
	return instance


func _build_world() -> void:
	var world: Node3D = Node3D.new()
	_viewport.add_child(world)
	var environment: Environment = Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color.BLACK
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.32, 0.3, 0.42)
	environment.ambient_light_energy = 0.16
	environment.fog_enabled = true
	environment.fog_light_color = Color.BLACK
	environment.fog_density = 0.075
	var holder: WorldEnvironment = WorldEnvironment.new()
	holder.environment = environment
	world.add_child(holder)
	var side: float = HuntSim.HALF * 2.0
	_box(world, Vector3(0, -0.15, 0), Vector3(side, 0.3, side), Color("#4a3f38"))
	_box(world, Vector3(0, 4.15, 0), Vector3(side, 0.3, side), Color("#2b2b30"))
	for way: float in [-1.0, 1.0]:
		_box(world, Vector3(way * (HuntSim.HALF + 0.15), 2, 0), Vector3(0.3, 4, side), Color("#6b7168"))
		_box(world, Vector3(0, 2, way * (HuntSim.HALF + 0.15)), Vector3(side, 4, 0.3), Color("#6b7168"))
	for pillar: Vector2 in HuntSim.PILLARS:
		_box(world, Vector3(pillar.x, 2, pillar.y), Vector3(1.0, 4, 1.0), Color("#7d776a"))
		# An overturned desk at the foot of each, and paper everywhere.
		_box(world, Vector3(pillar.x + 0.7, 0.35, pillar.y + 0.4), Vector3(0.7, 0.7, 0.12), Color("#8a5f38"))
	var scatter: RandomNumberGenerator = RandomNumberGenerator.new()
	scatter.seed = 57494
	for i: int in 70:
		var sheet: MeshInstance3D = _box(world, Vector3(scatter.randf_range(-8.5, 8.5), 0.01, scatter.randf_range(-8.5, 8.5)), Vector3(0.22, 0.008, 0.3), Color("#cfc9b4"))
		sheet.rotation.y = scatter.randf() * TAU
	for corner: Vector2 in [Vector2(-7.5, -7.5), Vector2(7.5, 7.5), Vector2(7.5, -7.5), Vector2(-7.5, 7.5)]:
		var lamp: OmniLight3D = OmniLight3D.new()
		lamp.position = Vector3(corner.x, 3.6, corner.y)
		lamp.light_color = Color("#c4121c")
		lamp.light_energy = 0.9
		lamp.omni_range = 6.0
		world.add_child(lamp)
		_box(world, Vector3(corner.x, 3.95, corner.y), Vector3(0.3, 0.1, 0.3), Color("#ff2b30"), true)
	_camera = Camera3D.new()
	_camera.fov = 72.0
	_camera.position = Vector3(0, EYE, 0)
	world.add_child(_camera)
	_camera.make_current()
	_torch = SpotLight3D.new()
	_torch.spot_angle = rad_to_deg(HuntSim.BEAM)
	_torch.spot_range = HuntSim.BEAM_RANGE + 2.0
	_torch.spot_angle_attenuation = 0.6
	_torch.spot_attenuation = 0.6
	_torch.light_energy = 5.0
	_torch.light_color = Color("#fff1cf")
	_torch.position = Vector3(0.2, -0.2, 0)
	_camera.add_child(_torch)


## Twice as tall as a person should be, mostly arms, wearing a face.
func _build_monster() -> void:
	_monster = Node3D.new()
	_viewport.add_child(_monster)
	var suit: Color = Color("#35457a")
	var flesh: Color = Color("#b7b9a6")
	for way: float in [-1.0, 1.0]:
		_box(_monster, Vector3(way * 0.17, 0.65, 0), Vector3(0.14, 1.3, 0.14), Color("#20263f"))
		var arm: Node3D = Node3D.new()
		arm.position = Vector3(way * 0.34, 2.15, 0)
		_monster.add_child(arm)
		_box(arm, Vector3(way * 0.06, -0.45, 0), Vector3(0.12, 0.95, 0.12), suit)
		_box(arm, Vector3(way * 0.1, -1.25, 0.04), Vector3(0.09, 0.75, 0.09), flesh)
		for finger: int in 3:
			var claw: MeshInstance3D = _box(arm, Vector3(way * 0.1 + (finger - 1) * 0.06, -1.78, 0.08), Vector3(0.025, 0.36, 0.025), flesh)
			claw.rotation.z = (finger - 1) * 0.22
		_arms.append(arm)
	_box(_monster, Vector3(0, 1.75, 0), Vector3(0.52, 0.95, 0.26), suit)
	_box(_monster, Vector3(0, 1.85, 0.14), Vector3(0.16, 0.7, 0.02), Color("#d8d8cc"))
	_box(_monster, Vector3(0, 1.78, 0.16), Vector3(0.08, 0.66, 0.02), Color("#2f8f4e"))
	_box(_monster, Vector3(0, 2.34, 0), Vector3(0.11, 0.28, 0.11), flesh)
	_head = Node3D.new()
	_head.position = Vector3(0, 2.75, 0.03)
	_monster.add_child(_head)
	var face: Sprite3D = Sprite3D.new()
	face.texture = ImageTexture.create_from_image(face_image())
	face.pixel_size = 0.0105
	face.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	face.shaded = true
	face.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_head.add_child(face)
	# Two points that show in the dark, long before the rest of it does.
	for way: float in [-1.0, 1.0]:
		_box(_head, Vector3(way * 0.125, 0.075, 0.02), Vector3(0.028, 0.028, 0.01), Color.WHITE, true)
	_voice = AudioStreamPlayer3D.new()
	_voice.bus = "SFX"
	_voice.unit_size = 5.0
	_voice.position.y = 2.6
	_monster.add_child(_voice)
	_monster.visible = false


## The head on its own, for the chase and for the moment it reaches you.
static func face_image() -> Image:
	var img: Image = Image.create_empty(64, 80, false, Image.FORMAT_RGBA8)
	var skin: Color = Color("#b7b9a6")
	var black: Color = Color(0.02, 0.0, 0.01)
	var tooth: Color = Color(0.93, 0.9, 0.74)
	for y: int in 80:
		for x: int in 64:
			var dx: float = (x - 31.5) / 27.0
			var dy: float = (y - 42.0) / 36.0
			if dx * dx + dy * dy <= 1.0:
				img.set_pixel(x, y, skin.darkened(clampf((dx * dx + dy * dy - 0.45) * 0.7, 0.0, 0.5)))
	img.fill_rect(Rect2i(8, 6, 48, 14), Color("#3a2618"))
	img.fill_rect(Rect2i(12, 2, 24, 8), Color("#3a2618"))
	img.fill_rect(Rect2i(6, 16, 6, 18), Color("#3a2618"))
	img.fill_rect(Rect2i(52, 16, 6, 18), Color("#3a2618"))
	for centre: int in [20, 44]:
		for y: int in range(23, 46):
			for x: int in range(centre - 10, centre + 11):
				var dx: float = (x - centre) / 9.0
				var dy: float = (y - 33.0) / 11.0
				if dx * dx + dy * dy <= 1.0:
					img.set_pixel(x, y, black)
		img.fill_rect(Rect2i(centre - 1, 32, 2, 2), Color.WHITE)
		img.fill_rect(Rect2i(centre - 2, 43, 2, 10), Color(0.25, 0.01, 0.04))
	for x: int in range(5, 59):
		var lift: int = int(absf(x - 31.5) * absf(x - 31.5) / 90.0)
		var top: int = 57 - lift
		var bottom: int = mini(74 - lift / 2, 79)
		img.fill_rect(Rect2i(x, top, 1, bottom - top), black)
		var fang: int = 6 if x % 5 < 2 else 3
		if x % 3 != 2:
			img.fill_rect(Rect2i(x, top, 1, fang), tooth)
			img.fill_rect(Rect2i(x, bottom - fang + 1, 1, fang - 1), tooth)
	return img


func _build_hud() -> void:
	_red = ColorRect.new()
	_red.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_red.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_red.color = Color(0.45, 0.0, 0.03, 0.0)
	_root.add_child(_red)
	var dot: ColorRect = ColorRect.new()
	dot.color = Color(1, 1, 1, 0.5)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.place(dot, Rect2(478, 268, 4, 4))
	_root.add_child(dot)
	_clock = UIKit.label("", 22, Color.WHITE)
	_clock.name = "Clock"
	_clock.position = Vector2(390, 10)
	_root.add_child(_clock)
	_life = UIKit.label("", 16, Color("#ff6a6a"))
	_life.position = Vector2(18, 470)
	_root.add_child(_life)
	_root.add_child(_at(UIKit.label("TORCH", 12, Color.WHITE), Vector2(18, 500)))
	_battery = ProgressBar.new()
	_battery.show_percentage = false
	UIKit.place(_battery, Rect2(80, 503, 180, 12))
	_root.add_child(_battery)
	_hint = UIKit.label("", 14, Color(1, 0.95, 0.7))
	_hint.position = Vector2(300, 508)
	_root.add_child(_hint)
	_face = TextureRect.new()
	_face.texture = ImageTexture.create_from_image(face_image())
	_face.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.visible = false
	UIKit.place(_face, Rect2(0, 0, 960, 540))
	_face.pivot_offset = Vector2(480, 270)
	_root.add_child(_face)
	_card = UIKit.panel(Color(0.04, 0.02, 0.03, 0.96), Color("#8c1d2c"), 16)
	_card.name = "HuntCard"
	UIKit.place(_card, Rect2(230, 120, 500, 280))
	_root.add_child(_card)
	var column: VBoxContainer = UIKit.vbox(12)
	_card.add_child(column)
	_card_title = UIKit.label("", 24, Color("#ff5a5a"))
	_card_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_card_title)
	_card_text = UIKit.label("", 13, Color.WHITE, true)
	_card_text.custom_minimum_size.x = 460
	_card_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_card_text)
	_card_button = UIKit.button("", _on_button, Vector2(180, 34), 14)
	_card_button.name = "HuntButton"
	_card_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(_card_button)


func _at(control: Control, where: Vector2) -> Control:
	control.position = where
	return control


# ---------------------------------------------------------------- screens

func _show_card(title: String, text: String, button: String) -> void:
	_card_title.text = title
	_card_text.text = text
	_card_button.text = button
	_card_button.visible = not button.is_empty()
	_card.visible = true
	_card.reset_size()
	if _card_button.visible:
		_card_button.grab_focus.call_deferred()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _on_button() -> void:
	match screen:
		"intro", "dead":
			_start()
		"paused":
			screen = "playing"
			_card.visible = false
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _start() -> void:
	if screen == "dead" or screen == "intro":
		sim.reset()
		_position = Vector2.ZERO
		_yaw = 0.0
		_shown = Vector2(0, -8)
		_wants_torch = true
		_last_hp = HuntSim.HEALTH
		_last_state = "wait"
	screen = "playing"
	_card.visible = false
	_face.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if remote:
		Net.send("hunt.ready", {})


func _caught() -> void:
	screen = "dead"
	_scare = 1.1
	_face.visible = true
	_face.scale = Vector2.ONE
	AudioManager.sfx("roar", 1.7, 4.0)
	AudioManager.sfx("glitch", 0.6, 2.0)
	died.emit()
	_show_card("IT GOT YOU", "The company has charged $25 to clean the carpet.\nIt is still here. It will wait while you get up.", "Get up")
	_card.visible = false


func _escaped() -> void:
	screen = "escaped"
	_monster.visible = false
	AudioManager.sfx("power_up", 0.8)
	_show_card("IT LEFT", "The lights are coming back.\nHazard pay: $75. Do not discuss this with Management.", "")
	await get_tree().create_timer(3.0).timeout
	closed.emit()


## The host's account of the chase (shared sessions only).
func apply_state(data: Dictionary) -> void:
	if screen == "dead" or screen == "intro" or screen == "escaped":
		return
	sim.apply(data)
	_react()


## Turns a change in the rules into something seen and heard.
func _react() -> void:
	if sim.state != _last_state:
		match sim.state:
			"stalk":
				_say("windup", 0.45, 2.0)
			"scream":
				_say("roar", 1.35, 6.0)
			"flee":
				_say("glitch", 1.4, 0.0)
		_last_state = sim.state
	if sim.health < _last_hp:
		_hurt = 1.0
		AudioManager.sfx("hurt", 0.8)
		AudioManager.sfx("slam", 0.7)
	_last_hp = sim.health
	if screen == "playing":
		if sim.over == "caught":
			_caught()
		elif sim.over == "survived":
			_escaped()


func _say(sound: String, pitch: float, volume: float) -> void:
	_voice.stream = AudioManager.stream("res://assets/audio/%s.wav" % sound, false)
	_voice.pitch_scale = pitch
	_voice.volume_db = volume
	if _voice.is_inside_tree():
		_voice.play()


# ---------------------------------------------------------------- input

func _on_click(event: InputEvent) -> void:
	if screen != "playing" or not (event is InputEventMouseButton) or not event.pressed:
		return
	if event.button_index == MOUSE_BUTTON_RIGHT:
		_toggle_torch()
	elif Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _toggle_torch() -> void:
	_wants_torch = not _wants_torch
	AudioManager.sfx("click", 0.6)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and screen == "playing" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw = wrapf(_yaw - event.relative.x * 0.0024 * SettingsManager.number("mouse_sensitivity"), -PI, PI)
		# Nothing else may look around with this mouse.
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause"):
		# The desk's own pause menu would sit underneath all this.
		if screen == "playing":
			screen = "paused"
			_show_card("PAUSED", "It is waiting too." if not remote else "It is NOT waiting. The session keeps going.", "Resume")
			if remote:
				screen = "playing"
				_card.visible = false
		elif screen == "paused":
			_on_button()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F and screen == "playing":
		_toggle_torch()
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- time

func _process(delta: float) -> void:
	_time += delta
	if screen == "playing":
		_move(delta)
		if remote:
			_report(delta)
		else:
			sim.player = _position
			sim.yaw = _yaw
			sim.wants_torch = _wants_torch
			sim.step(delta)
			_react()
	_draw_world(delta)
	_draw_hud(delta)


func _move(delta: float) -> void:
	var turn: float = Input.get_axis("ui_left", "ui_right")
	_yaw = wrapf(_yaw - turn * 3.0 * delta, -PI, PI)
	var wish: Vector2 = autopilot
	if wish == Vector2.ZERO:
		var keys: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		var forward: Vector2 = HuntSim.forward(_yaw)
		wish = forward * -keys.y + Vector2(-forward.y, forward.x) * keys.x
	var speed: float = HuntSim.RUN if Input.is_action_pressed("sprint") else HuntSim.WALK
	_position = HuntSim.walkable(_position + wish.limit_length(1.0) * speed * delta)


func _report(delta: float) -> void:
	_send -= delta
	if _send > 0.0:
		return
	_send = 0.1
	Net.send("hunt.input", {"x": int(_position.x * 1000.0), "z": int(_position.y * 1000.0), "yaw": int(_yaw * 1000.0), "torch": _wants_torch})


func _draw_world(delta: float) -> void:
	var calm: bool = SettingsManager.flag("reduced_flashing")
	var shake: float = 0.0 if SettingsManager.flag("reduced_shake") else _hurt * 0.08 + (0.015 if sim.state == "lunge" else 0.0)
	_camera.position = Vector3(_position.x + randf_range(-shake, shake), EYE + randf_range(-shake, shake), _position.y)
	_camera.rotation = Vector3(0, _yaw, 0)
	var on: bool = _wants_torch and (sim.torch if screen == "playing" else true)
	_torch.visible = on
	# It stutters as the battery goes.
	_torch.light_energy = 5.0 if sim.battery > 25.0 or calm else 5.0 * (0.35 if fmod(_time * 11.0, 3.0) < 0.6 else 1.0)
	_monster.visible = sim.state != "wait" and screen != "escaped"
	if not _monster.visible:
		_shown = sim.monster
		return
	_shown = sim.monster if _shown.distance_to(sim.monster) > 3.0 else _shown.lerp(sim.monster, minf(1.0, delta * 14.0))
	_monster.position = Vector3(_shown.x, 0, _shown.y)
	var toward: Vector2 = _position - _shown
	_monster.rotation.y = atan2(toward.x, toward.y)
	var frozen: bool = sim.burn > 0.0 and sim.state == "stalk"
	var lunging: bool = sim.state == "lunge"
	_monster.rotation.x = 0.32 if lunging else 0.0
	var walk: float = 0.0 if frozen else sin(_time * 7.0)
	for i: int in _arms.size():
		var way: float = -1.0 if i == 0 else 1.0
		_arms[i].rotation.x = -1.9 if lunging or sim.state == "scream" else walk * way * 0.4
		_arms[i].rotation.z = way * (0.5 if sim.state == "scream" else 0.06)
	# The head does not sit still, even when the rest of it does.
	_head.rotation.z = sin(_time * 1.3) * 0.25 + (randf_range(-0.5, 0.5) if randf() < (0.02 if frozen else 0.05) else 0.0)
	_head.scale = Vector3.ONE * (1.25 if sim.state == "scream" else 1.0)
	# Up close it folds down to put the face in yours.
	var bend: float = clampf((3.6 - toward.length()) / 1.8, 0.0, 1.0)
	_head.position = Vector3(0, 2.75 - bend * 0.95, 0.03 + bend * 0.45)


func _draw_hud(delta: float) -> void:
	var left: int = maxi(0, int(ceil(HuntSim.SURVIVE - sim.time)))
	_clock.text = "SURVIVE  %d:%02d" % [left / 60, left % 60]
	_life.text = "LIFE  " + "#  ".repeat(maxi(0, sim.health))
	_battery.value = sim.battery
	var near: float = 0.0 if sim.state == "wait" else clampf(1.0 - sim.monster.distance_to(_position) / 11.0, 0.0, 1.0)
	_hurt = maxf(0.0, _hurt - delta * 1.2)
	var calm: bool = SettingsManager.flag("reduced_flashing")
	_red.color.a = near * 0.2 + _hurt * (0.25 if calm else 0.5)
	if screen == "playing":
		_beat -= delta
		if _beat <= 0.0:
			_beat = lerpf(1.25, 0.32, near)
			AudioManager.sfx("heartbeat", 1.0 + near * 0.35, lerpf(-9.0, 4.0, near))
	if sim.state == "scream":
		_hint.text = "STEP SIDEWAYS"
	elif not sim.torch and _wants_torch:
		_hint.text = "The torch is flat. Give it a moment."
	elif sim.battery < 30.0:
		_hint.text = "F: switch the torch off to save it"
	else:
		_hint.text = ""
	if _scare > 0.0:
		_scare -= delta
		_face.scale = Vector2.ONE * lerpf(1.0, 2.6, clampf(1.1 - _scare, 0.0, 1.0))
		_face.position = Vector2.ZERO if calm else Vector2(randf_range(-9, 9), randf_range(-9, 9))
		if _scare <= 0.0:
			_face.visible = false
			_card.visible = true
			_card_button.grab_focus.call_deferred()


func _exit_tree() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not _before.is_empty():
		AudioManager.play_music(_before[0])
		AudioManager.play_ambience(_before[1])
