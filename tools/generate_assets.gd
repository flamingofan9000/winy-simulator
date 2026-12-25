extends SceneTree
## Creates every texture, sprite, icon, sound and music loop in res://assets.
## All of it is synthesised here; nothing is downloaded or licensed.
## Run: godot --headless --path . -s res://tools/generate_assets.gd

const Painter = preload("res://scripts/art/portrait_painter.gd")
const RATE: int = 22050

var rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _initialize() -> void:
	rng.seed = 4343
	_textures()
	_props()
	_boss_sprites()
	_pickups()
	_icons()
	_sounds()
	_music()
	print("ASSETS_OK")
	quit()


# ---------------------------------------------------------------- drawing

func _new(w: int, h: int, color: Color = Color(0, 0, 0, 0)) -> Image:
	var img: Image = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	img.fill(color)
	return img


func _r(img: Image, x: int, y: int, w: int, h: int, color: Color) -> void:
	img.fill_rect(Rect2i(x, y, w, h).intersection(Rect2i(Vector2i.ZERO, img.get_size())), color)


func _noise(img: Image, amount: float) -> void:
	for y: int in img.get_height():
		for x: int in img.get_width():
			var c: Color = img.get_pixel(x, y)
			if c.a > 0.0:
				var n: float = rng.randf_range(-amount, amount)
				img.set_pixel(x, y, Color(clampf(c.r + n, 0, 1), clampf(c.g + n, 0, 1), clampf(c.b + n, 0, 1), c.a))


func _line(img: Image, from: Vector2, to: Vector2, width: int, color: Color) -> void:
	var steps: int = int(from.distance_to(to)) + 1
	for i: int in steps + 1:
		var p: Vector2 = from.lerp(to, float(i) / float(steps))
		_r(img, int(p.x) - width / 2, int(p.y) - width / 2, width, width, color)


func _disc(img: Image, center: Vector2i, radius: int, color: Color) -> void:
	for y: int in range(-radius, radius + 1):
		var half: int = int(sqrt(float(radius * radius - y * y)))
		_r(img, center.x - half, center.y + y, half * 2 + 1, 1, color)


func _png(img: Image, path: String) -> void:
	var error: Error = img.save_png(path)
	if error != OK:
		push_error("Could not write %s" % path)


func _tex(img: Image, name: String) -> void:
	_png(img, "res://assets/textures/%s.png" % name)


func _spr(img: Image, name: String) -> void:
	_png(img, "res://assets/sprites/%s.png" % name)


# ---------------------------------------------------------------- world textures

func _wall(base: Color, trim: Color) -> Image:
	var img: Image = _new(64, 64, base)
	_noise(img, 0.025)
	_r(img, 0, 40, 64, 4, trim)
	_r(img, 0, 58, 64, 6, trim.darkened(0.45))
	_r(img, 0, 0, 64, 3, base.darkened(0.3))
	_r(img, 0, 0, 1, 58, base.darkened(0.18))
	_r(img, 32, 3, 1, 37, base.darkened(0.12))
	return img


func _letter_w(img: Image, x: int, y: int, color: Color) -> void:
	_line(img, Vector2(x, y), Vector2(x + 4, y + 12), 3, color)
	_line(img, Vector2(x + 4, y + 12), Vector2(x + 8, y + 4), 3, color)
	_line(img, Vector2(x + 8, y + 4), Vector2(x + 12, y + 12), 3, color)
	_line(img, Vector2(x + 12, y + 12), Vector2(x + 16, y), 3, color)


func _textures() -> void:
	var office: Image = _wall(Color("#cfc3a1"), Color("#2b6f7d"))
	_tex(office, "wall_office")
	var logo_wall: Image = office.duplicate() as Image
	_r(logo_wall, 14, 8, 36, 26, Color("#f4f0e0"))
	_r(logo_wall, 14, 8, 36, 3, Color("#2b3a6b"))
	_letter_w(logo_wall, 24, 16, Color("#2b3a6b"))
	_tex(logo_wall, "wall_logo")
	var cubicle: Image = _wall(Color("#8793a6"), Color("#5a6478"))
	_noise(cubicle, 0.05)
	_tex(cubicle, "wall_cubicle")
	var server: Image = _new(64, 64, Color("#20242c"))
	for row: int in 7:
		_r(server, 3, 4 + row * 9, 58, 6, Color("#333a46"))
		for led: int in 9:
			var color: Color = [Color("#39d46a"), Color("#1b5c33"), Color("#e8b53a"), Color("#2a2f38")][rng.randi_range(0, 3)]
			_r(server, 6 + led * 6, 6 + row * 9, 2, 2, color)
	_tex(server, "wall_server")
	var maint: Image = _new(64, 64, Color("#6f6b64"))
	_noise(maint, 0.07)
	_r(maint, 0, 12, 64, 7, Color("#8a5a32"))
	_r(maint, 0, 13, 64, 2, Color("#c08456"))
	_r(maint, 0, 46, 64, 4, Color("#4a6a58"))
	for x: int in [8, 40]:
		_r(maint, x, 10, 4, 11, Color("#54341c"))
	_tex(maint, "wall_maint")
	var exec: Image = _new(64, 64, Color("#6e4527"))
	for x: int in range(0, 64, 16):
		_r(exec, x, 0, 2, 64, Color("#3c2412"))
		_r(exec, x + 5, 0, 1, 64, Color("#84563a"))
		_r(exec, x + 10, 0, 1, 64, Color("#5a3820"))
	_noise(exec, 0.03)
	_r(exec, 0, 34, 64, 3, Color("#c9a227"))
	_tex(exec, "wall_exec")
	_tex(_wall(Color("#33476e"), Color("#c9a227")), "wall_security")
	var lab: Image = _new(64, 64, Color("#d8dcd6"))
	for i: int in range(0, 64, 16):
		_r(lab, i, 0, 1, 64, Color("#9aa29c"))
		_r(lab, 0, i, 64, 1, Color("#9aa29c"))
	_line(lab, Vector2(5, 10), Vector2(24, 30), 1, Color("#545a58"))
	_line(lab, Vector2(24, 30), Vector2(20, 52), 1, Color("#545a58"))
	_noise(lab, 0.035)
	_tex(lab, "wall_lab")
	var riny: Image = _new(64, 64, Color("#3a0d14"))
	_noise(riny, 0.05)
	for row: int in 4:
		for column: int in 3:
			var x: int = column * 22 + (row % 2) * 10
			var y: int = row * 16 + 3
			var ink: Color = Color("#c8303a") if (row + column) % 3 != 0 else Color("#ff8a5c")
			_r(riny, x, y, 3, 11, ink)
			_r(riny, x, y, 8, 3, ink)
			_r(riny, x + 6, y, 3, 6, ink)
			_r(riny, x, y + 5, 8, 2, ink)
			_line(riny, Vector2(x + 3, y + 6), Vector2(x + 8, y + 10), 2, ink)
	for i: int in 14:
		_r(riny, rng.randi_range(0, 50), rng.randi_range(0, 62), rng.randi_range(6, 18), 2, Color("#35e0c8"))
	_tex(riny, "wall_riny")

	var carpet: Image = _new(64, 64, Color("#3f5a6b"))
	_noise(carpet, 0.08)
	_tex(carpet, "floor_carpet")
	var tile: Image = _new(64, 64, Color("#b9b4a4"))
	for y: int in 2:
		for x: int in 2:
			if (x + y) % 2 == 0:
				_r(tile, x * 32, y * 32, 32, 32, Color("#8f8b7e"))
	_noise(tile, 0.03)
	_tex(tile, "floor_tile")
	var metal: Image = _new(64, 64, Color("#4b515a"))
	for y: int in range(4, 64, 12):
		for x: int in range(4 + (y % 24) / 2, 64, 14):
			_r(metal, x, y, 8, 2, Color("#737b86"))
			_r(metal, x, y + 2, 8, 1, Color("#2c3036"))
	_tex(metal, "floor_metal")
	var concrete: Image = _new(64, 64, Color("#5c5a55"))
	_noise(concrete, 0.09)
	_tex(concrete, "floor_concrete")
	var wood: Image = _new(64, 64, Color("#7a4f2d"))
	for y: int in range(0, 64, 8):
		_r(wood, 0, y, 64, 1, Color("#4d2f18"))
		_r(wood, (y * 5) % 64, y, 1, 8, Color("#4d2f18"))
	_noise(wood, 0.03)
	_tex(wood, "floor_wood")
	var ceiling: Image = _new(64, 64, Color("#b8b6ad"))
	_noise(ceiling, 0.04)
	for i: int in [0, 32]:
		_r(ceiling, i, 0, 2, 64, Color("#77756e"))
		_r(ceiling, 0, i, 64, 2, Color("#77756e"))
	_tex(ceiling, "ceiling")
	var lamp: Image = ceiling.duplicate() as Image
	_r(lamp, 6, 8, 22, 14, Color("#fffbe0"))
	_r(lamp, 8, 10, 18, 10, Color("#ffffff"))
	_tex(lamp, "ceiling_lamp")

	for variant: String in ["door", "door_locked"]:
		var door: Image = _new(64, 64, Color("#8c6a45"))
		_noise(door, 0.03)
		_r(door, 0, 0, 64, 3, Color("#3c2c1a"))
		_r(door, 0, 0, 3, 64, Color("#3c2c1a"))
		_r(door, 61, 0, 3, 64, Color("#3c2c1a"))
		_r(door, 10, 8, 44, 18, Color("#9fc6d6"))
		_r(door, 12, 10, 14, 3, Color("#d8eef5"))
		_r(door, 46, 36, 8, 6, Color("#d7c257"))
		if variant == "door_locked":
			for i: int in range(-64, 64, 16):
				_line(door, Vector2(i, 63), Vector2(i + 30, 33), 6, Color("#d03038"))
		_tex(door, variant)


func _props() -> void:
	var desk: Image = _new(32, 32, Color("#a9825a"))
	_noise(desk, 0.04)
	_r(desk, 0, 0, 32, 3, Color("#caa375"))
	_r(desk, 4, 10, 24, 1, Color("#6d5036"))
	_r(desk, 4, 20, 24, 1, Color("#6d5036"))
	_r(desk, 13, 13, 6, 2, Color("#d7c257"))
	_tex(desk, "desk")
	for state: String in ["ok", "bad", "off"]:
		var screen: Image = _new(32, 32, Color("#bcb8a8"))
		var glass: Color = {"ok": Color("#0d3b52"), "bad": Color("#4a0d14"), "off": Color("#14161a")}[state]
		_r(screen, 3, 3, 26, 21, glass)
		if state == "ok":
			_letter_w(screen, 8, 7, Color("#6fe3ff"))
		elif state == "bad":
			_line(screen, Vector2(9, 8), Vector2(23, 20), 3, Color("#ff4d4d"))
			_line(screen, Vector2(23, 8), Vector2(9, 20), 3, Color("#ff4d4d"))
		_r(screen, 12, 26, 8, 3, Color("#77746a"))
		_tex(screen, "terminal_" + state)
	var rack: Image = _new(32, 64, Color("#262b33"))
	for y: int in range(4, 60, 8):
		_r(rack, 3, y, 26, 5, Color("#3b434f"))
		_r(rack, 5, y + 1, 2, 2, Color("#39d46a") if rng.randf() > 0.3 else Color("#e83a3a"))
		_r(rack, 12, y + 2, 14, 1, Color("#171a1f"))
	_tex(rack, "rack")
	var vending: Image = _new(32, 64, Color("#b8323a"))
	_r(vending, 3, 4, 20, 40, Color("#bfe3ee"))
	for y: int in range(8, 42, 8):
		for x: int in range(5, 20, 6):
			_r(vending, x, y, 4, 5, [Color("#f2c14e"), Color("#4e9f5b"), Color("#7b5ea7")][rng.randi_range(0, 2)])
	_r(vending, 25, 10, 4, 14, Color("#222222"))
	_r(vending, 5, 50, 18, 8, Color("#222222"))
	_tex(vending, "vending")
	var crate: Image = _new(32, 32, Color("#b08b55"))
	_noise(crate, 0.05)
	_r(crate, 0, 0, 32, 2, Color("#6f5430"))
	_r(crate, 0, 30, 32, 2, Color("#6f5430"))
	_line(crate, Vector2(2, 2), Vector2(29, 29), 3, Color("#8a6c3f"))
	_r(crate, 13, 0, 6, 32, Color("#d9c79c"))
	_tex(crate, "crate")
	var plant: Image = _new(32, 48)
	for leaf: int in 22:
		_disc(plant, Vector2i(rng.randi_range(7, 24), rng.randi_range(6, 28)), rng.randi_range(3, 6), Color("#2f7d42").lightened(rng.randf_range(0.0, 0.25)))
	_r(plant, 9, 32, 14, 3, Color("#b5653a"))
	_r(plant, 11, 35, 10, 12, Color("#9c5230"))
	_spr(plant, "plant")


# ---------------------------------------------------------------- characters

func _sword(img: Image, hilt: Vector2, tip: Vector2, glow: Color) -> void:
	var direction: Vector2 = (tip - hilt).normalized()
	var across: Vector2 = Vector2(-direction.y, direction.x)
	_line(img, hilt, tip, 9, Color("#14101a"))
	_line(img, hilt + direction * 3.0, tip, 6, Color("#cdd6e2"))
	_line(img, hilt + direction * 3.0, tip - direction * 3.0, 2, glow)
	_line(img, hilt + across * 8.0, hilt - across * 8.0, 4, Color("#e0b02c"))
	_line(img, hilt, hilt - direction * 8.0, 4, Color("#6b3b1e"))


func _boss_frame(look: Dictionary, pose: String, phase: int) -> Image:
	var expression: String = "neutral"
	var step: int = 0
	match pose:
		"walk1":
			step = 1
		"windup":
			expression = "angry"
		"swing":
			expression = "talk"
		"taunt":
			expression = "happy"
		"stunned":
			expression = "sweat"
	var body: Image = Painter.paint(look, expression, step)
	if pose == "walk2":
		body.flip_x()
	var img: Image = _new(80, 80)
	var glow: Color = [Color("#8fd8ff"), Color("#ffd24a"), Color("#ff3b6b")][phase - 1]
	if phase == 3:
		for i: int in 34:
			_r(img, 24 - i / 3, 40 + i, 32 + (i * 2) / 3, 1, Color("#3b1450"))
	var bob: int = 1 if pose == "walk1" else 0
	if pose == "windup":
		_sword(img, Vector2(58, 34), Vector2(20, 4), glow)
	elif pose == "idle" or pose == "walk1" or pose == "walk2" or pose == "taunt":
		_sword(img, Vector2(58, 52), Vector2(74, 8 + bob * 3), glow)
	img.blend_rect(body, Rect2i(0, 0, 48, 64), Vector2i(16, 16 + bob))
	if pose == "swing":
		for i: int in 26:
			var angle: float = -1.9 + float(i) * 0.11
			_r(img, int(40 + cos(angle) * 37), int(50 + sin(angle) * 26), 3, 3, Color(glow, 0.85))
		_sword(img, Vector2(30, 58), Vector2(2, 72), glow)
	elif pose == "recover":
		_sword(img, Vector2(58, 56), Vector2(76, 77), glow)
	elif pose == "stunned":
		_sword(img, Vector2(62, 70), Vector2(30, 77), glow)
		for star: Vector2i in [Vector2i(22, 10), Vector2i(40, 5), Vector2i(58, 11)]:
			_r(img, star.x, star.y - 2, 2, 6, Color("#ffe44a"))
			_r(img, star.x - 2, star.y, 6, 2, Color("#ffe44a"))
	if phase == 3:
		_r(img, 30, 12, 20, 5, Color("#ffcf33"))
		for x: int in [30, 39, 47]:
			_r(img, x, 7, 3, 6, Color("#ffcf33"))
		for x: int in [34, 44]:
			_r(img, x, 34, 4, 3, Color("#ff2b4d"))
	return img


func _boss_sprites() -> void:
	var looks: Array[Dictionary] = [
		{"mole": "r", "hair_style": "tuft_r", "tie": "#b0302c", "eyes": "sly", "jacket": "#2b3a6b"},
		{"mole": "r", "hair_style": "tuft_r", "tie": "#ffd24a", "eyes": "sly", "jacket": "#8c1d2c", "glasses": true, "accessory": "gold_pin"},
		{"mole": "r", "hair_style": "tuft_r", "tie": "#35e0c8", "tie_pattern": "check", "eyes": "sly", "jacket": "#17121f", "skin": "#e8b6c8", "hair": "#4a1020", "accessory": "headset"},
	]
	for phase: int in 3:
		for pose: String in ["idle", "walk1", "walk2", "windup", "swing", "recover", "stunned", "taunt"]:
			_spr(_boss_frame(looks[phase], pose, phase + 1), "riny_%d_%s" % [phase + 1, pose])
	_spr(Painter.paint({"mole": "l"}), "winy_portrait")


# ---------------------------------------------------------------- pickups, icons

func _pickups() -> void:
	var coffee: Image = _new(24, 24)
	_r(coffee, 5, 9, 12, 13, Color("#f4f4f4"))
	_r(coffee, 17, 11, 4, 7, Color("#f4f4f4"))
	_r(coffee, 17, 13, 2, 3, Color(0, 0, 0, 0))
	_r(coffee, 6, 9, 10, 3, Color("#6b3f1d"))
	_r(coffee, 8, 14, 6, 4, Color("#c73a3a"))
	for x: int in [8, 13]:
		_line(coffee, Vector2(x, 7), Vector2(x + 2, 1), 1, Color("#d8e8f0"))
	_spr(coffee, "pickup_coffee")
	var stapler: Image = _new(24, 24)
	_r(stapler, 3, 15, 19, 4, Color("#2a2f38"))
	_line(stapler, Vector2(4, 13), Vector2(20, 7), 5, Color("#2d7bd8"))
	_line(stapler, Vector2(5, 11), Vector2(19, 6), 1, Color("#8fd8ff"))
	_r(stapler, 19, 5, 4, 4, Color("#8fffe0"))
	_spr(stapler, "pickup_stapler")
	var shield: Image = _new(24, 24)
	for y: int in 18:
		var half: int = 9 if y < 9 else maxi(1, 9 - (y - 8))
		_r(shield, 12 - half, 3 + y, half * 2, 1, Color("#e8622a"))
	_r(shield, 10, 6, 4, 11, Color("#ffd24a"))
	_r(shield, 7, 9, 10, 4, Color("#ffd24a"))
	_spr(shield, "pickup_firewall")
	var clock: Image = _new(24, 24)
	_disc(clock, Vector2i(12, 12), 10, Color("#39d46a"))
	_disc(clock, Vector2i(12, 12), 7, Color("#e8fff0"))
	_line(clock, Vector2(12, 12), Vector2(12, 6), 2, Color("#14301f"))
	_line(clock, Vector2(12, 12), Vector2(17, 14), 2, Color("#14301f"))
	_spr(clock, "pickup_overclock")
	var bomb: Image = _new(24, 24)
	_disc(bomb, Vector2i(12, 14), 8, Color("#7b3fe4"))
	_r(bomb, 10, 3, 4, 4, Color("#c9a227"))
	_r(bomb, 9, 13, 6, 2, Color.WHITE)
	_r(bomb, 11, 11, 2, 6, Color.WHITE)
	_spr(bomb, "pickup_antivirus")
	var note: Image = _new(24, 24)
	_r(note, 5, 3, 14, 18, Color("#fdf3b0"))
	for y: int in range(7, 19, 3):
		_r(note, 7, y, 10, 1, Color("#6b6438"))
	_spr(note, "pickup_note")
	var popup: Image = _new(32, 24)
	_r(popup, 0, 0, 32, 24, Color("#14101a"))
	_r(popup, 2, 2, 28, 20, Color("#d8d8d8"))
	_r(popup, 2, 2, 28, 5, Color("#b0302c"))
	_r(popup, 25, 3, 4, 3, Color.WHITE)
	_r(popup, 6, 10, 20, 2, Color("#14101a"))
	_r(popup, 9, 16, 14, 4, Color("#2b3a6b"))
	_spr(popup, "popup")
	var stamp: Image = _new(96, 96)
	_r(stamp, 34, 8, 28, 30, Color("#7a4a26"))
	_disc(stamp, Vector2i(48, 10), 16, Color("#8f5a30"))
	_r(stamp, 22, 38, 52, 14, Color("#33363d"))
	_r(stamp, 22, 52, 52, 5, Color("#2f8f4e"))
	_r(stamp, 28, 57, 40, 39, Color("#f2c29a"))
	_r(stamp, 20, 78, 56, 18, Color("#2b3a6b"))
	_spr(stamp, "view_stamp")
	var gun: Image = _new(96, 96)
	_r(gun, 30, 26, 34, 46, Color("#2d7bd8"))
	_r(gun, 36, 12, 22, 20, Color("#2a2f38"))
	_r(gun, 42, 6, 10, 8, Color("#8fffe0"))
	_r(gun, 34, 36, 4, 30, Color("#8fd8ff"))
	_r(gun, 40, 68, 30, 28, Color("#f2c29a"))
	_r(gun, 36, 84, 40, 12, Color("#2b3a6b"))
	_spr(gun, "view_stapler")
	var clip: Image = _new(160, 120)
	_r(clip, 10, 14, 140, 106, Color("#8a5a32"))
	_r(clip, 20, 26, 120, 94, Color("#f4f0e0"))
	_r(clip, 60, 6, 40, 18, Color("#9aa0a8"))
	for y: int in range(42, 110, 12):
		_r(clip, 32, y, 96, 3, Color("#9a967f"))
	_r(clip, 4, 60, 20, 40, Color("#f2c29a"))
	_spr(clip, "view_clipboard")


func _icon(name: String, draw: Callable) -> void:
	var img: Image = _new(24, 24)
	draw.call(img)
	_spr(img, "icon_" + name)


func _icons() -> void:
	_icon("database", func(i: Image) -> void:
		for y: int in [3, 9, 15]:
			_r(i, 4, y, 16, 5, Color("#3a6fb0"))
			_r(i, 5, y + 1, 14, 1, Color("#9fc6f0"))
			_r(i, 16, y + 2, 2, 2, Color("#39d46a")))
	_icon("scanner", func(i: Image) -> void:
		_r(i, 3, 6, 18, 14, Color("#555b66"))
		_r(i, 5, 8, 14, 10, Color("#14301f"))
		_r(i, 3, 12, 18, 2, Color("#4dff88")))
	_icon("mail", func(i: Image) -> void:
		_r(i, 2, 6, 20, 13, Color("#f4f0e0"))
		_line(i, Vector2(3, 7), Vector2(12, 13), 2, Color("#8a7a55"))
		_line(i, Vector2(12, 13), Vector2(20, 7), 2, Color("#8a7a55")))
	_icon("camera", func(i: Image) -> void:
		_r(i, 3, 7, 14, 9, Color("#3a3f48"))
		_r(i, 17, 9, 5, 5, Color("#22262d"))
		_disc(i, Vector2i(8, 11), 3, Color("#9fd8ff"))
		_r(i, 8, 16, 3, 5, Color("#3a3f48")))
	_icon("incident", func(i: Image) -> void:
		for y: int in 18:
			_r(i, 12 - y / 2, 3 + y, y + 1, 1, Color("#e8b53a"))
		_r(i, 11, 9, 3, 7, Color("#14101a"))
		_r(i, 11, 18, 3, 2, Color("#14101a")))
	_icon("settings", func(i: Image) -> void:
		_disc(i, Vector2i(12, 12), 8, Color("#7d838e"))
		for p: Vector2i in [Vector2i(11, 1), Vector2i(11, 19), Vector2i(1, 11), Vector2i(19, 11)]:
			_r(i, p.x, p.y, 4, 4, Color("#7d838e"))
		_disc(i, Vector2i(12, 12), 3, Color("#d8d8d8")))
	_icon("calculator", func(i: Image) -> void:
		_r(i, 5, 2, 14, 20, Color("#3a3f48"))
		_r(i, 7, 4, 10, 4, Color("#9fe8b0"))
		for y: int in [10, 14, 18]:
			for x: int in [7, 11, 15]:
				_r(i, x, y, 2, 2, Color("#e8e8e8")))
	_icon("recycle", func(i: Image) -> void:
		_r(i, 6, 7, 12, 15, Color("#9fb8c4"))
		_r(i, 4, 5, 16, 2, Color("#5a7480"))
		_r(i, 9, 2, 6, 3, Color("#5a7480"))
		for x: int in [8, 11, 14]:
			_r(i, x, 10, 2, 9, Color("#5a7480")))
	_icon("files", func(i: Image) -> void:
		_r(i, 2, 6, 9, 4, Color("#d9a92c"))
		_r(i, 2, 8, 20, 13, Color("#f0c64a"))
		_r(i, 3, 10, 18, 1, Color("#fde9a0")))
	_icon("about", func(i: Image) -> void:
		_disc(i, Vector2i(12, 12), 10, Color("#2b5fb0"))
		_r(i, 11, 5, 3, 3, Color.WHITE)
		_r(i, 11, 10, 3, 9, Color.WHITE))
	_icon("update", func(i: Image) -> void:
		_disc(i, Vector2i(12, 12), 10, Color("#2f8f4e"))
		_r(i, 10, 10, 5, 9, Color.WHITE)
		for y: int in 6:
			_r(i, 12 - y, 4 + y, y * 2 + 1, 1, Color.WHITE))
	_icon("store", func(i: Image) -> void:
		_r(i, 4, 9, 16, 12, Color("#c2554d"))
		_r(i, 8, 3, 8, 2, Color("#7a2f2a"))
		_r(i, 7, 4, 2, 7, Color("#7a2f2a"))
		_r(i, 15, 4, 2, 7, Color("#7a2f2a"))
		_r(i, 11, 12, 2, 7, Color("#ffe08a")))
	_icon("evidence", func(i: Image) -> void:
		_disc(i, Vector2i(10, 10), 8, Color("#4a4f58"))
		_disc(i, Vector2i(10, 10), 5, Color("#bfe3ee"))
		_line(i, Vector2(15, 15), Vector2(21, 21), 4, Color("#4a4f58")))
	_icon("synergy", func(i: Image) -> void:
		_disc(i, Vector2i(9, 12), 7, Color(0.9, 0.4, 0.2, 1))
		_disc(i, Vector2i(15, 12), 7, Color(0.3, 0.6, 0.9, 1)))
	_icon("junk", func(i: Image) -> void:
		_r(i, 5, 3, 14, 19, Color("#f4f0e0"))
		_r(i, 10, 7, 4, 3, Color("#b0302c"))
		_r(i, 12, 10, 3, 4, Color("#b0302c"))
		_r(i, 11, 17, 3, 3, Color("#b0302c")))
	var logo: Image = _new(128, 128, Color("#2b3a6b"))
	_r(logo, 6, 6, 116, 116, Color("#f4f0e0"))
	_line(logo, Vector2(22, 34), Vector2(42, 96), 12, Color("#2b3a6b"))
	_line(logo, Vector2(42, 96), Vector2(64, 52), 12, Color("#2b3a6b"))
	_line(logo, Vector2(64, 52), Vector2(86, 96), 12, Color("#2b3a6b"))
	_line(logo, Vector2(86, 96), Vector2(106, 34), 12, Color("#2f8f4e"))
	_spr(logo, "icon")
	_spr(logo, "logo_winy")
	var riny_logo: Image = _new(128, 128, Color("#8c1d2c"))
	_r(riny_logo, 6, 6, 116, 116, Color("#f4f0e0"))
	_line(riny_logo, Vector2(36, 28), Vector2(36, 100), 14, Color("#8c1d2c"))
	_line(riny_logo, Vector2(36, 30), Vector2(82, 30), 14, Color("#8c1d2c"))
	_line(riny_logo, Vector2(82, 30), Vector2(82, 62), 14, Color("#8c1d2c"))
	_line(riny_logo, Vector2(82, 62), Vector2(36, 62), 14, Color("#8c1d2c"))
	_line(riny_logo, Vector2(52, 64), Vector2(94, 100), 14, Color("#8c1d2c"))
	_spr(riny_logo, "logo_riny")


# ---------------------------------------------------------------- audio

func _wave(kind: String, phase: float) -> float:
	var t: float = fposmod(phase, 1.0)
	match kind:
		"square":
			return 1.0 if t < 0.5 else -1.0
		"pulse":
			return 1.0 if t < 0.25 else -1.0
		"tri":
			return 4.0 * absf(t - 0.5) - 1.0
		"saw":
			return 2.0 * t - 1.0
		"noise":
			return rng.randf_range(-1.0, 1.0)
	return sin(t * TAU)


## Adds a tone with a frequency sweep into a float buffer.
func _tone(buffer: PackedFloat32Array, start: float, length: float, f0: float, f1: float, kind: String, volume: float, decay: float = 1.0) -> void:
	var first: int = int(start * RATE)
	var count: int = int(length * RATE)
	var phase: float = 0.0
	for i: int in count:
		var index: int = first + i
		if index >= buffer.size():
			break
		var t: float = float(i) / float(count)
		phase += lerpf(f0, f1, t) / RATE
		var envelope: float = minf(1.0, float(i) / 80.0) * pow(1.0 - t, decay)
		buffer[index] += _wave(kind, phase) * volume * envelope


func _buffer(seconds: float) -> PackedFloat32Array:
	var buffer: PackedFloat32Array = PackedFloat32Array()
	buffer.resize(int(seconds * RATE))
	return buffer


func _wav(buffer: PackedFloat32Array, path: String) -> void:
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(buffer.size() * 2)
	for i: int in buffer.size():
		bytes.encode_s16(i * 2, int(clampf(buffer[i], -1.0, 1.0) * 32000.0))
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	wav.save_to_wav(path)


## Each step is [start, length, from_hz, to_hz, wave, volume, decay].
func _sfx(name: String, seconds: float, steps: Array) -> void:
	var buffer: PackedFloat32Array = _buffer(seconds)
	for s: Array in steps:
		_tone(buffer, s[0], s[1], s[2], s[3], s[4], s[5], s[6] if s.size() > 6 else 1.0)
	_wav(buffer, "res://assets/audio/%s.wav" % name)


func _sounds() -> void:
	_sfx("click", 0.05, [[0.0, 0.04, 900, 600, "square", 0.22]])
	_sfx("type", 0.03, [[0.0, 0.025, 1800, 900, "noise", 0.18, 3.0]])
	_sfx("paper", 0.22, [[0.0, 0.2, 1, 1, "noise", 0.16, 2.0]])
	_sfx("stamp", 0.25, [[0.0, 0.2, 160, 50, "square", 0.5, 2.0], [0.0, 0.08, 1, 1, "noise", 0.35, 2.0]])
	_sfx("correct", 0.35, [[0.0, 0.12, 660, 660, "square", 0.25], [0.1, 0.22, 990, 990, "square", 0.25]])
	_sfx("wrong", 0.45, [[0.0, 0.2, 220, 180, "saw", 0.3], [0.2, 0.24, 160, 90, "saw", 0.3]])
	_sfx("coin", 0.25, [[0.0, 0.07, 1200, 1200, "square", 0.18], [0.07, 0.17, 1600, 1600, "square", 0.18]])
	_sfx("scan", 0.6, [[0.0, 0.55, 500, 1400, "tri", 0.28, 0.3]])
	_sfx("notify", 0.3, [[0.0, 0.12, 880, 880, "tri", 0.35], [0.12, 0.18, 1175, 1175, "tri", 0.35]])
	_sfx("error", 0.3, [[0.0, 0.28, 200, 200, "square", 0.25, 0.4]])
	_sfx("door", 0.5, [[0.0, 0.45, 90, 180, "saw", 0.22, 0.6], [0.0, 0.45, 1, 1, "noise", 0.08]])
	_sfx("door_locked", 0.25, [[0.0, 0.08, 140, 120, "square", 0.3], [0.12, 0.08, 140, 120, "square", 0.3]])
	_sfx("step", 0.09, [[0.0, 0.08, 120, 60, "noise", 0.12, 3.0]])
	_sfx("swing", 0.25, [[0.0, 0.22, 800, 120, "noise", 0.22, 1.2], [0.0, 0.2, 400, 150, "tri", 0.2]])
	_sfx("hit", 0.18, [[0.0, 0.16, 300, 80, "square", 0.4, 2.0], [0.0, 0.05, 1, 1, "noise", 0.3]])
	_sfx("hurt", 0.35, [[0.0, 0.33, 330, 110, "saw", 0.35]])
	_sfx("block", 0.2, [[0.0, 0.18, 700, 500, "square", 0.22, 3.0], [0.0, 0.06, 1, 1, "noise", 0.2]])
	_sfx("parry", 0.45, [[0.0, 0.4, 1500, 1500, "tri", 0.4, 2.0], [0.0, 0.3, 2250, 2250, "tri", 0.2, 2.0]])
	_sfx("shot", 0.18, [[0.0, 0.16, 1500, 200, "pulse", 0.25, 1.5]])
	_sfx("pickup", 0.3, [[0.0, 0.08, 523, 523, "square", 0.22], [0.08, 0.08, 659, 659, "square", 0.22], [0.16, 0.14, 784, 784, "square", 0.22]])
	_sfx("windup", 0.55, [[0.0, 0.5, 180, 620, "saw", 0.28, 0.2], [0.0, 0.1, 1200, 1200, "square", 0.2]])
	_sfx("dash", 0.4, [[0.0, 0.38, 100, 900, "noise", 0.2, 0.5], [0.0, 0.35, 90, 500, "saw", 0.22]])
	_sfx("slam", 0.8, [[0.0, 0.75, 120, 30, "square", 0.45, 1.4], [0.0, 0.5, 1, 1, "noise", 0.28, 2.0]])
	_sfx("popup", 0.2, [[0.0, 0.09, 600, 1200, "square", 0.22], [0.09, 0.09, 1200, 600, "square", 0.22]])
	_sfx("glitch", 0.45, [[0.0, 0.07, 2400, 100, "square", 0.25], [0.07, 0.07, 80, 3000, "saw", 0.25], [0.14, 0.1, 1, 1, "noise", 0.3], [0.24, 0.2, 900, 90, "pulse", 0.25]])
	_sfx("blip", 0.06, [[0.0, 0.05, 440, 440, "pulse", 0.2]])
	_sfx("announce", 1.1, [[0.0, 0.3, 784, 784, "tri", 0.35], [0.3, 0.3, 659, 659, "tri", 0.35], [0.6, 0.45, 523, 516, "tri", 0.35]])
	_sfx("alarm", 1.2, [[0.0, 0.55, 700, 500, "square", 0.22, 0.1], [0.6, 0.55, 700, 500, "square", 0.22, 0.1]])
	_sfx("power_down", 1.6, [[0.0, 1.55, 440, 30, "saw", 0.3, 0.5]])
	_sfx("power_up", 1.2, [[0.0, 1.15, 60, 880, "tri", 0.35, 0.3]])
	_sfx("roar", 1.4, [[0.0, 1.3, 140, 60, "saw", 0.4, 0.5], [0.0, 1.3, 147, 55, "square", 0.25, 0.5], [0.0, 0.9, 1, 1, "noise", 0.15]])
	_sfx("defeat", 2.6, [[0.0, 2.5, 900, 40, "square", 0.25, 0.4], [0.0, 2.5, 1, 1, "noise", 0.18, 1.5], [0.5, 1.5, 1300, 60, "pulse", 0.2]])
	_sfx("tick", 0.04, [[0.0, 0.03, 2000, 2000, "square", 0.12]])
	_sfx("heartbeat", 0.9, [[0.0, 0.18, 70, 40, "sine", 0.8], [0.28, 0.22, 60, 35, "sine", 0.6]])

	var office: PackedFloat32Array = _buffer(4.0)
	_tone(office, 0.0, 4.0, 100, 100, "sine", 0.05, 0.0)
	_tone(office, 0.0, 4.0, 200, 200, "sine", 0.015, 0.0)
	for i: int in 14:
		_tone(office, rng.randf() * 3.8, 0.02, 2200, 900, "noise", 0.05, 2.0)
	_wav(office, "res://assets/audio/amb_office.wav")
	var hq: PackedFloat32Array = _buffer(8.0)
	_tone(hq, 0.0, 8.0, 48, 48, "sine", 0.18, 0.0)
	_tone(hq, 0.0, 8.0, 72.25, 72.25, "tri", 0.05, 0.0)
	_tone(hq, 1.3, 0.3, 1400, 900, "sine", 0.1, 3.0)
	_tone(hq, 4.9, 0.3, 1100, 700, "sine", 0.08, 3.0)
	_tone(hq, 6.2, 1.4, 60, 40, "noise", 0.04, 1.0)
	_wav(hq, "res://assets/audio/amb_hq.wav")


func _note(midi: int) -> float:
	return 440.0 * pow(2.0, float(midi - 69) / 12.0)


## Sequences a loop: chord roots, a melody (midi numbers, 0 = rest) and drums.
func _song(name: String, bpm: float, roots: Array, melody: Array, options: Dictionary = {}) -> void:
	var beat: float = 60.0 / bpm
	var bars: int = roots.size()
	var buffer: PackedFloat32Array = _buffer(bars * 4 * beat)
	var lead: String = options.get("lead", "pulse")
	var lead_volume: float = options.get("lead_volume", 0.13)
	var bass_volume: float = options.get("bass_volume", 0.2)
	var drums: int = options.get("drums", 1)
	var minor: bool = options.get("minor", false)
	for bar: int in bars:
		var root: int = roots[bar]
		var start: float = bar * 4 * beat
		for i: int in 8:
			var bass: int = root - 24 + (12 if i % 2 == 1 else 0)
			_tone(buffer, start + i * beat * 0.5, beat * 0.45, _note(bass), _note(bass), "tri", bass_volume, 0.6)
		var third: int = 3 if minor else 4
		for i: int in 4:
			for interval: int in [0, third, 7]:
				_tone(buffer, start + i * beat + beat * 0.5, beat * 0.3, _note(root + interval), _note(root + interval), "square", 0.028, 1.0)
		if drums > 0:
			for i: int in 4:
				_tone(buffer, start + i * beat, 0.11, 130 if i % 2 == 0 else 1, 45 if i % 2 == 0 else 1, "sine" if i % 2 == 0 else "noise", 0.35 if i % 2 == 0 else 0.13, 2.0)
				_tone(buffer, start + i * beat + beat * 0.5, 0.03, 1, 1, "noise", 0.06, 2.0)
				if drums > 1:
					_tone(buffer, start + i * beat + beat * 0.75, 0.05, 1, 1, "noise", 0.09, 2.0)
					_tone(buffer, start + i * beat + beat * 0.25, 0.09, 110, 45, "sine", 0.22, 2.0)
	var step: float = beat * 0.5
	var total_steps: int = bars * 8
	for i: int in total_steps:
		var midi: int = melody[i % melody.size()]
		if midi > 0:
			_tone(buffer, i * step, step * 0.92, _note(midi), _note(midi) * float(options.get("bend", 1.0)), lead, lead_volume, 0.7)
	_wav(buffer, "res://assets/music/%s.wav" % name)


func _music() -> void:
	var cheer: Array = [76, 0, 79, 76, 72, 0, 74, 76, 77, 0, 81, 77, 74, 0, 0, 0, 74, 0, 77, 74, 71, 0, 72, 74, 76, 79, 84, 79, 76, 0, 72, 0]
	_song("menu", 116, [60, 65, 67, 60], cheer)
	var off_key: Array = cheer.duplicate()
	for i: int in off_key.size():
		if off_key[i] > 0 and i % 5 == 3:
			off_key[i] -= 1
	_song("menu_off", 96, [60, 65, 66, 60], off_key, {"bend": 0.985, "lead": "tri", "lead_volume": 0.2})
	_song("office", 104, [65, 62, 67, 60], [72, 0, 0, 76, 0, 77, 0, 0, 74, 0, 0, 77, 0, 81, 79, 0, 71, 0, 0, 74, 0, 79, 0, 0, 72, 76, 0, 79, 0, 0, 0, 0], {"lead": "tri", "lead_volume": 0.19})
	_song("office_uneasy", 92, [57, 53, 58, 56], [69, 0, 0, 72, 0, 0, 71, 0, 68, 0, 0, 0, 72, 0, 0, 0, 70, 0, 0, 74, 0, 0, 73, 0, 68, 0, 71, 0, 0, 0, 0, 0], {"lead": "tri", "lead_volume": 0.16, "minor": true})
	_song("tension", 104, [41, 41, 42, 41], [0, 0, 84, 0, 0, 0, 83, 0, 0, 0, 0, 0, 90, 0, 0, 0], {"lead": "sine", "lead_volume": 0.07, "drums": 0, "bass_volume": 0.09, "minor": true})
	_song("incident", 140, [52, 52, 53, 51], [76, 77, 76, 0, 76, 77, 76, 0, 79, 0, 77, 0, 76, 0, 71, 0], {"lead": "square", "lead_volume": 0.09, "drums": 2, "minor": true})
	_song("boss1", 144, [45, 45, 48, 43], [69, 0, 69, 72, 0, 69, 76, 75, 69, 0, 69, 72, 0, 77, 76, 72, 72, 0, 72, 76, 0, 72, 79, 77, 67, 0, 71, 74, 0, 79, 77, 74], {"lead": "pulse", "lead_volume": 0.11, "drums": 2, "minor": true})
	_song("boss2", 160, [44, 47, 42, 45], [80, 0, 75, 80, 83, 0, 82, 80, 78, 0, 74, 78, 81, 80, 78, 74, 0, 80, 0, 87, 86, 83, 80, 0], {"lead": "square", "lead_volume": 0.1, "drums": 2, "minor": true})
	_song("boss3", 178, [40, 41, 40, 46, 40, 41, 43, 39], [76, 76, 88, 76, 87, 76, 86, 76, 85, 76, 84, 83, 82, 0, 83, 0, 77, 77, 89, 77, 88, 77, 87, 0], {"lead": "saw", "lead_volume": 0.11, "drums": 2, "minor": true, "bass_volume": 0.24})
	_song("credits", 100, [60, 57, 65, 67, 60, 64, 65, 67], [72, 0, 76, 0, 79, 0, 76, 0, 69, 0, 72, 0, 76, 0, 72, 0, 77, 0, 81, 0, 84, 81, 77, 0, 79, 0, 83, 0, 86, 0, 83, 0], {"lead": "tri", "lead_volume": 0.2, "drums": 1})
