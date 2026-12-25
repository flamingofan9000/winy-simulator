class_name StampCursor
extends RefCounted
## Turns the mouse pointer into the rubber stamp you picked up: its colour, and
## a letter so that colour is never the only clue. A normal pointer's size.

const SIZE: int = 32
## The middle of the rubber, where it lands.
const HOTSPOT: Vector2 = Vector2(16, 30)
const LETTERS: Dictionary = {
	"winy": ["10001", "10001", "10001", "10101", "10101", "11011", "10001"],
	"riny": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
	"staff": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
	"reject": ["10001", "10001", "01010", "00100", "01010", "10001", "10001"],
}
const SHAPES: Array = [Input.CURSOR_ARROW, Input.CURSOR_POINTING_HAND, Input.CURSOR_HELP]

## The stamp the pointer currently is, or "".
static var current: String = ""
static var _cache: Dictionary = {}


static func image(stamp: String, color: Color) -> Image:
	var img: Image = Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	# Knob, neck, block, then the rubber under it.
	for part: Rect2i in [Rect2i(11, 2, 10, 7), Rect2i(13, 8, 6, 9), Rect2i(6, 16, 20, 11)]:
		img.fill_rect(part.grow(1), Color.BLACK)
	for part: Rect2i in [Rect2i(11, 2, 10, 7), Rect2i(13, 8, 6, 9), Rect2i(6, 16, 20, 11)]:
		img.fill_rect(part, color)
	img.fill_rect(Rect2i(12, 3, 3, 2), color.lightened(0.45))
	img.fill_rect(Rect2i(5, 27, 22, 4), Color.BLACK)
	img.fill_rect(Rect2i(6, 28, 20, 2), color.darkened(0.55))
	var rows: Array = LETTERS.get(stamp, [])
	for y: int in rows.size():
		for x: int in 5:
			if str(rows[y])[x] == "1":
				img.set_pixel(14 + x, 18 + y, Color.WHITE)
	return img


## The gun is aimed, not pressed down: a sight, held by its middle.
static func sight(color: Color) -> Image:
	var img: Image = Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y: int in SIZE:
		for x: int in SIZE:
			var away: Vector2 = Vector2(x - 15.5, y - 15.5)
			var ring: float = absf(away.length() - 10.0)
			var cross: float = minf(absf(away.x), absf(away.y))
			var reach: float = maxf(absf(away.x), absf(away.y))
			if ring < 1.2 or (cross < 1.0 and reach > 4.0 and reach < 15.0) or away.length() < 1.6:
				img.set_pixel(x, y, color)
			elif ring < 2.4 or (cross < 2.0 and reach > 3.0 and reach < 16.0) or away.length() < 2.8:
				img.set_pixel(x, y, Color.BLACK)
	return img


static func apply(stamp: String, color: Color) -> void:
	var gun: bool = stamp == "gun"
	if not _cache.has(stamp):
		_cache[stamp] = ImageTexture.create_from_image(sight(color) if gun else image(stamp, color))
	current = stamp
	for shape: Input.CursorShape in SHAPES:
		Input.set_custom_mouse_cursor(_cache[stamp], shape, Vector2(16, 16) if gun else HOTSPOT)


static func clear() -> void:
	if current.is_empty():
		return
	current = ""
	for shape: Input.CursorShape in SHAPES:
		Input.set_custom_mouse_cursor(null, shape)
