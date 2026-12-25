class_name ThumbView
extends Control
## Each thumbprint pattern is a distinct shape, so colour is never required.

var pattern: String = "WHORL"
var residue: bool = false


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#e8efe8"))
	var c: Vector2 = size * 0.5
	var ink: Color = Color("#23304a")
	var r: float = minf(size.x, size.y) * 0.45
	match pattern:
		"WHORL":
			for i: int in 6:
				draw_arc(c, r * (i + 1) / 6.0, i * 0.9, i * 0.9 + 5.4, 28, ink, 1.5)
		"ARCH":
			for i: int in 7:
				var y: float = size.y * 0.22 + i * size.y * 0.1
				var line: PackedVector2Array = []
				for x: int in 13:
					var t: float = x / 12.0
					line.append(Vector2(size.x * (0.1 + t * 0.8), y + 10.0 - sin(t * PI) * 14.0))
				draw_polyline(line, ink, 1.5)
		"TINY LOOP":
			for i: int in 3:
				draw_arc(c, 4.0 + i * 3.0, 0.5, 5.6, 20, ink, 1.0)
		"DOT GRID":
			for x: int in 6:
				for y: int in 7:
					if (x * 3 + y * 5) % 7 != 0:
						draw_rect(Rect2(c + Vector2(x - 3, y - 3.5) * 8, Vector2(3, 3)), ink)
		"SMOOTH":
			draw_circle(c, r * 0.8, Color(ink, 0.22))
			draw_circle(c, r * 0.45, Color(ink, 0.12))
		"404":
			draw_string(get_theme_default_font(), c + Vector2(-15, 6), "404", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, ink)
		"GRID SEAL":
			for i: int in 7:
				var d: float = -r + i * r / 3.0
				draw_line(c + Vector2(d, -r), c + Vector2(d, r), ink, 1.0)
				draw_line(c + Vector2(-r, d), c + Vector2(r, d), ink, 1.0)
			draw_arc(c, r, 0, TAU, 30, ink, 3.0)
		"PATCHWORK":
			for x: int in 3:
				for y: int in 3:
					var at: Vector2 = c + Vector2(x - 1.5, y - 1.5) * 16
					draw_rect(Rect2(at, Vector2(14, 14)), ink, false, 1.0)
					draw_line(at, at + Vector2(14, 14 if (x + y) % 2 == 0 else 0), ink, 1.0)
		"CLASSIC":
			for i: int in 9:
				var o: float = -r + i * r / 4.0
				draw_line(c + Vector2(o - r * 0.5, r * 0.8), c + Vector2(o + r * 0.5, -r * 0.8), ink, 1.5)
		"ROUNDED":
			for i: int in 4:
				var half: float = r * (i + 1) / 4.0
				var box_style: StyleBoxFlat = StyleBoxFlat.new()
				box_style.draw_center = false
				box_style.border_color = ink
				box_style.set_border_width_all(1)
				box_style.set_corner_radius_all(int(half * 0.6))
				draw_style_box(box_style, Rect2(c - Vector2(half, half), Vector2(half, half) * 2))
		_:
			var line: PackedVector2Array = []
			for i: int in 40:
				line.append(c + Vector2(sin(i * 2.3) * r, cos(i * 1.7) * r * 0.9))
			draw_polyline(line, ink, 1.0)
	if residue:
		draw_circle(c + Vector2(r * 0.4, r * 0.35), r * 0.4, Color(0.95, 0.9, 0.55, 0.55))
		draw_arc(c + Vector2(r * 0.4, r * 0.35), r * 0.4, 0, TAU, 20, Color(0.6, 0.55, 0.2), 1.0)
