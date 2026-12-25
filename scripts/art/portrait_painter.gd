class_name PortraitPainter
extends RefCounted
## Paints every person in the game as original 48x64 pixel art from a "look".

const OUTLINE: Color = Color(0.08, 0.06, 0.1)

static var _cache: Dictionary = {}


static func texture(look: Dictionary, expression: String = "neutral") -> ImageTexture:
	var key: String = JSON.stringify(look) + expression
	if not _cache.has(key):
		if _cache.size() > 400:
			_cache.clear()
		_cache[key] = ImageTexture.create_from_image(paint(look, expression))
	return _cache[key]


static func _r(img: Image, x: int, y: int, w: int, h: int, color: Color) -> void:
	img.fill_rect(Rect2i(x, y, w, h), color)


static func paint(look: Dictionary, expression: String = "neutral", step: int = 0) -> Image:
	var img: Image = Image.create_empty(48, 64, false, Image.FORMAT_RGBA8)
	var skin: Color = Color(str(look.get("skin", "#f2c29a")))
	var hair: Color = Color(str(look.get("hair", "#6b4226")))
	var jacket: Color = Color(str(look.get("jacket", "#2b3a6b")))
	var shirt: Color = Color(str(look.get("shirt", "#f4f4f4")))
	var pants: Color = jacket.darkened(0.35)
	if expression == "angry":
		skin = skin.lerp(Color(0.9, 0.3, 0.25), 0.3)
	# Legs and shoes.
	_r(img, 15, 53, 7, 8 - step, pants)
	_r(img, 26, 53, 7, 8 - (1 - step if step > 0 else 0), pants)
	_r(img, 13, 61 - step, 9, 3, OUTLINE.lightened(0.15))
	_r(img, 26, 61 - (1 - step if step > 0 else 0), 9, 3, OUTLINE.lightened(0.15))
	# Torso, arms, hands.
	_r(img, 11, 34, 26, 20, jacket)
	_r(img, 13, 33, 22, 2, jacket)
	_r(img, 6, 36, 5, 15, jacket.darkened(0.12))
	_r(img, 37, 36, 5, 15, jacket.darkened(0.12))
	_r(img, 6, 51, 5, 4, skin)
	_r(img, 37, 51, 5, 4, skin)
	# Shirt opening and tie.
	for row: int in 13:
		var half: int = maxi(1, 7 - row / 2)
		_r(img, 24 - half, 33 + row, half * 2, 1, shirt)
	_tie(img, str(look.get("tie_pattern", "stripe")), Color(str(look.get("tie", "#2f8f4e"))))
	_r(img, 18, 33, 3, 3, shirt.lightened(0.3))
	_r(img, 27, 33, 3, 3, shirt.lightened(0.3))
	_r(img, 33, 42, 3, 4, Color(0.95, 0.95, 0.95))
	# Neck and head.
	_r(img, 20, 29, 8, 5, skin.darkened(0.12))
	_r(img, 14, 9, 20, 21, skin)
	_r(img, 13, 11, 22, 17, skin)
	_r(img, 11, 18, 2, 6, skin.darkened(0.08))
	_r(img, 35, 18, 2, 6, skin.darkened(0.08))
	_hair(img, str(look.get("hair_style", "tuft_l")), hair, bool(look.get("hat", false)))
	_face(img, look, expression, skin, hair)
	_accessory(img, look, skin)
	_hat_style(img, str(look.get("hat_style", "")))
	_outline(img)
	if str(look.get("accessory", "")) == "scanlines":
		_scanlines(img)
	var height: float = float(look.get("height", 1.0))
	if height < 0.99:
		var small: Image = img.duplicate() as Image
		var w: int = int(48 * (0.45 + height * 0.55))
		var h: int = int(64 * height)
		small.resize(w, h, Image.INTERPOLATE_NEAREST)
		img.fill(Color(0, 0, 0, 0))
		img.blit_rect(small, Rect2i(0, 0, w, h), Vector2i((48 - w) / 2, 64 - h))
	return img


## Cosmetic hats for multiplayer colleagues.
static func _hat_style(img: Image, style: String) -> void:
	match style:
		"party":
			for row: int in 9:
				_r(img, 24 - row / 2 - 1, 1 + row, row + 2, 1, Color("#e0468a") if row % 3 else Color("#ffd23f"))
		"top":
			_r(img, 17, 1, 14, 9, Color("#1d1d26"))
			_r(img, 17, 7, 14, 2, Color("#b0302c"))
			_r(img, 12, 10, 24, 2, Color("#1d1d26"))
		"crown":
			_r(img, 16, 6, 16, 5, Color("#f2c230"))
			for x: int in [16, 23, 29]:
				_r(img, x, 3, 3, 3, Color("#f2c230"))
			_r(img, 23, 7, 2, 2, Color("#d0303c"))


static func _tie(img: Image, pattern: String, color: Color) -> void:
	if pattern == "none":
		return
	_r(img, 22, 34, 4, 3, color.darkened(0.2))
	_r(img, 22, 37, 4, 10, color)
	_r(img, 21, 41, 6, 6, color)
	_r(img, 22, 47, 4, 1, color)
	_r(img, 23, 48, 2, 1, color)
	var light: Color = color.lightened(0.55)
	match pattern:
		"stripe":
			for y: int in [38, 42, 46]:
				_r(img, 22, y, 2, 1, light)
				_r(img, 24, y - 1, 2, 1, light)
		"dot":
			for spot: Vector2i in [Vector2i(23, 39), Vector2i(22, 43), Vector2i(25, 44), Vector2i(23, 46)]:
				_r(img, spot.x, spot.y, 1, 1, light)
		"check":
			for y: int in range(37, 48):
				for x: int in range(22, 26):
					if (x / 2 + y / 2) % 2 == 0:
						_r(img, x, y, 1, 1, light)


static func _hair(img: Image, style: String, hair: Color, hat: bool) -> void:
	var shine: Color = hair.lightened(0.22)
	if style == "bald":
		_r(img, 12, 14, 3, 8, hair)
		_r(img, 33, 14, 3, 8, hair)
		_r(img, 18, 10, 5, 1, Color(1, 1, 1, 0.8))
	else:
		_r(img, 14, 7, 20, 5, hair)
		_r(img, 12, 9, 24, 4, hair)
		_r(img, 12, 13, 3, 6, hair)
		_r(img, 33, 13, 3, 6, hair)
		_r(img, 17, 8, 8, 1, shine)
		match style:
			"tuft_l":
				_r(img, 19, 4, 6, 3, hair)
				_r(img, 16, 2, 5, 3, hair)
				_r(img, 14, 4, 2, 2, hair)
				_r(img, 15, 12, 9, 2, hair)
			"tuft_r":
				_r(img, 23, 4, 6, 3, hair)
				_r(img, 27, 2, 5, 3, hair)
				_r(img, 32, 4, 2, 2, hair)
				_r(img, 24, 12, 9, 2, hair)
			"parted":
				_r(img, 20, 7, 1, 6, hair.darkened(0.5))
				_r(img, 21, 12, 12, 2, hair)
			"flat":
				_r(img, 14, 12, 20, 2, hair)
	if hat:
		var cap: Color = Color(0.35, 0.22, 0.45)
		_r(img, 13, 3, 22, 9, cap)
		_r(img, 10, 11, 28, 3, cap.darkened(0.2))
		_r(img, 21, 5, 6, 4, Color(0.95, 0.85, 0.3))


static func _face(img: Image, look: Dictionary, expression: String, skin: Color, hair: Color) -> void:
	# It keeps the face on straight until it has no reason to.
	if bool(look.get("revealed", false)):
		_hollow_face(img, expression, skin)
		return
	var eyes: String = str(look.get("eyes", "dot"))
	var brow: Color = hair.darkened(0.25)
	for side: int in 2:
		var x: int = 17 if side == 0 else 27
		var inner_drop: int = 0
		if expression == "angry" or eyes == "sly":
			inner_drop = 1
		_r(img, x, 15 + (0 if side == 0 else inner_drop), 2, 1, brow)
		_r(img, x + 2, 15 + (inner_drop if side == 0 else 0), 2, 1, brow)
		if expression == "blink":
			_r(img, x, 19, 4, 1, OUTLINE)
			continue
		match eyes:
			"big":
				_r(img, x, 17, 4, 5, Color.WHITE)
				_r(img, x + 1, 18, 2, 3, OUTLINE)
				_r(img, x + 1, 18, 1, 1, Color.WHITE)
			"square":
				_r(img, x, 17, 4, 4, Color(0.05, 0.2, 0.15))
				_r(img, x + 1, 18, 2, 2, Color(0.4, 1.0, 0.7))
			"tired":
				_r(img, x, 18, 4, 1, OUTLINE)
				_r(img, x + 1, 19, 2, 2, OUTLINE)
				_r(img, x, 22, 4, 1, skin.darkened(0.25))
			"sly":
				_r(img, x, 18, 4, 1, OUTLINE)
				_r(img, x + 1, 19, 2, 2, OUTLINE)
			_:
				_r(img, x + 1, 18, 2, 3, OUTLINE)
				_r(img, x + 1, 18, 1, 1, Color(1, 1, 1, 0.9))
	_r(img, 23, 21, 2, 3, skin.darkened(0.18))
	var mouth: Color = Color(0.45, 0.12, 0.12)
	match expression:
		"talk":
			_r(img, 21, 25, 6, 4, mouth)
			_r(img, 22, 25, 4, 1, Color.WHITE)
		"angry":
			_r(img, 20, 27, 2, 1, mouth)
			_r(img, 22, 26, 4, 1, mouth)
			_r(img, 26, 27, 2, 1, mouth)
		"happy":
			_r(img, 20, 25, 2, 1, mouth)
			_r(img, 22, 26, 4, 2, mouth)
			_r(img, 26, 25, 2, 1, mouth)
		"sweat":
			for i: int in 8:
				_r(img, 20 + i, 26 + (i / 2) % 2, 1, 1, mouth)
			_r(img, 31, 13, 2, 3, Color(0.5, 0.8, 1.0))
			_r(img, 31, 16, 2, 1, Color(0.8, 0.95, 1.0))
		_:
			_r(img, 21, 26, 6, 1, mouth)
	var mole: String = str(look.get("mole", ""))
	if mole != "":
		var mole_x: int = 16 if mole == "l" else 30
		var mole_color: Color = Color(0.22, 0.12, 0.08)
		_r(img, mole_x, 23, 2, 2, mole_color)
		if bool(look.get("smudged", false)):
			_r(img, mole_x + 2, 24, 2, 1, Color(mole_color, 0.55).blend(skin))
			_r(img, mole_x + 4, 25, 1, 1, skin.darkened(0.3))
	if bool(look.get("hollow", false)):
		_hollow_tells(img, expression, skin)


## The only things wrong with it: no shine in the eyes, and a smile that goes
## further than a face does, with a row of small teeth in it.
static func _hollow_tells(img: Image, expression: String, skin: Color) -> void:
	for x: int in [18, 28]:
		if expression != "blink":
			_r(img, x, 18, 2, 3, OUTLINE)
	if expression == "talk":
		return
	var mouth: Color = Color(0.45, 0.12, 0.12)
	_r(img, 19, 26, 10, 1, mouth)
	_r(img, 18, 25, 1, 1, mouth)
	_r(img, 29, 25, 1, 1, mouth)
	for x: int in range(20, 28, 2):
		_r(img, x, 26, 1, 1, Color(0.93, 0.9, 0.76).lerp(skin, 0.15))


## No eyes, one point of light in each hole, and a mouth that does not stop.
static func _hollow_face(img: Image, expression: String, skin: Color) -> void:
	var black: Color = Color(0.02, 0.0, 0.01)
	for x: int in [16, 26]:
		_r(img, x, 15, 6, 7, black)
		_r(img, x + 1, 14, 4, 9, black)
		_r(img, x + 2, 18, 1, 1, Color.WHITE)
		_r(img, x + 2, 23, 1, 3, Color(0.25, 0.02, 0.04))
	var open: int = 6 if expression in ["talk", "angry"] else 4
	_r(img, 14, 23, 20, open, black)
	_r(img, 13, 22, 2, 3, black)
	_r(img, 33, 22, 2, 3, black)
	var tooth: Color = Color(0.93, 0.9, 0.76)
	for x: int in range(15, 33, 2):
		_r(img, x, 23, 1, 2, tooth)
		_r(img, x + 1, 23 + open - 2, 1, 2, tooth)
	_r(img, 30, 23, 2, 2, Color(0.22, 0.12, 0.08).blend(skin))


static func _accessory(img: Image, look: Dictionary, skin: Color) -> void:
	if bool(look.get("glasses", false)):
		var frame: Color = Color(0.1, 0.1, 0.12)
		for x: int in [16, 26]:
			_r(img, x, 16, 6, 1, frame)
			_r(img, x, 22, 6, 1, frame)
			_r(img, x, 16, 1, 7, frame)
			_r(img, x + 5, 16, 1, 7, frame)
		_r(img, 22, 18, 4, 1, frame)
	match str(look.get("accessory", "")):
		"headset":
			_r(img, 10, 12, 3, 12, Color(0.15, 0.15, 0.18))
			_r(img, 12, 6, 24, 2, Color(0.15, 0.15, 0.18))
			_r(img, 12, 24, 8, 1, Color(0.15, 0.15, 0.18))
			_r(img, 19, 23, 3, 3, Color(0.9, 0.2, 0.2))
		"bandage_l", "bandage_r":
			var bx: int = 13 if str(look.get("accessory", "")) == "bandage_l" else 27
			_r(img, bx, 22, 8, 4, Color(0.93, 0.8, 0.6))
			_r(img, bx + 2, 23, 1, 1, skin.darkened(0.3))
			_r(img, bx + 5, 24, 1, 1, skin.darkened(0.3))
		"gold_pin":
			_r(img, 15, 38, 3, 3, Color(1.0, 0.82, 0.2))
			_r(img, 16, 39, 1, 1, Color.WHITE)
		"watermark":
			for i: int in 34:
				for band: int in [0, 14]:
					var p: Vector2i = Vector2i(8 + i, 58 - i - band)
					if p.y >= 0 and img.get_pixel(p.x, p.y).a > 0.0:
						img.set_pixelv(p, img.get_pixelv(p).lerp(Color.WHITE, 0.55))
		"chip":
			_r(img, 30, 38, 6, 6, Color(0.2, 0.6, 0.3))


static func _outline(img: Image) -> void:
	var source: Image = img.duplicate() as Image
	for y: int in img.get_height():
		for x: int in img.get_width():
			if source.get_pixel(x, y).a > 0.0:
				continue
			for offset: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var p: Vector2i = Vector2i(x, y) + offset
				if p.x >= 0 and p.y >= 0 and p.x < img.get_width() and p.y < img.get_height() and source.get_pixelv(p).a > 0.0:
					img.set_pixel(x, y, OUTLINE)
					break


static func _scanlines(img: Image) -> void:
	for y: int in range(0, img.get_height(), 3):
		for x: int in img.get_width():
			var c: Color = img.get_pixel(x, y)
			if c.a > 0.0:
				img.set_pixel(x, y, Color(c.r * 0.5, c.g * 0.9, c.b * 0.6, c.a * 0.75))
