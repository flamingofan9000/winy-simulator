class_name SignatureView
extends Control
## Draws a "Winy" signature. Honest and forged signatures differ only in the details.

var style: String = "loop"
var traced: bool = false
var _progress: float = 1.0
var _speed: float = 1.0


func show_signature(new_style: String, animate: bool, is_traced: bool) -> void:
	style = new_style
	traced = is_traced
	_progress = 0.0 if animate else 1.0
	_speed = 0.45 if is_traced else 0.9
	queue_redraw()


func is_finished() -> bool:
	return _progress >= 1.0


func _process(delta: float) -> void:
	if _progress < 1.0:
		_progress = minf(1.0, _progress + delta * _speed)
		queue_redraw()


func _points() -> PackedVector2Array:
	var p: PackedVector2Array = PackedVector2Array([
		Vector2(0.04, 0.2), Vector2(0.09, 0.75), Vector2(0.13, 0.35), Vector2(0.17, 0.75), Vector2(0.23, 0.2),
		Vector2(0.28, 0.45), Vector2(0.28, 0.72), Vector2(0.34, 0.72), Vector2(0.36, 0.45), Vector2(0.43, 0.42),
		Vector2(0.45, 0.72), Vector2(0.5, 0.45), Vector2(0.54, 0.68), Vector2(0.6, 0.66), Vector2(0.63, 0.45),
		Vector2(0.61, 0.95), Vector2(0.67, 0.62),
	])
	match style:
		"loop":
			for i: int in 14:
				var a: float = PI * 0.75 - float(i) / 13.0 * TAU
				p.append(Vector2(0.8 + cos(a) * 0.09, 0.5 + sin(a) * 0.27))
			p.append(Vector2(0.95, 0.66))
		"hook":
			p.append_array([Vector2(0.9, 0.3), Vector2(0.84, 0.72)])
		"micro":
			for i: int in p.size():
				p[i] = Vector2(0.3 + p[i].x * 0.35, 0.4 + p[i].y * 0.35)
		"blocks":
			p.append_array([Vector2(0.72, 0.62), Vector2(0.72, 0.3), Vector2(0.8, 0.3), Vector2(0.8, 0.62), Vector2(0.88, 0.62), Vector2(0.88, 0.3), Vector2(0.96, 0.3)])
		"cursor":
			p.append_array([Vector2(0.82, 0.62), Vector2(0.84, 0.15), Vector2(0.84, 0.85), Vector2(0.8, 0.85), Vector2(0.9, 0.85)])
		"seal":
			for i: int in 17:
				var a: float = float(i) / 16.0 * TAU
				p.append(Vector2(0.82 + cos(a) * 0.12, 0.5 + sin(a) * 0.4))
		"serif":
			p.append_array([Vector2(0.78, 0.62), Vector2(0.9, 0.62), Vector2(0.9, 0.5), Vector2(0.9, 0.74), Vector2(0.96, 0.74)])
		"rounded":
			for i: int in 18:
				var t: float = float(i) / 17.0
				p.append(Vector2(0.7 + t * 0.26, 0.6 - sin(t * PI) * 0.35))
		"stitched":
			p.append_array([Vector2(0.95, 0.6)])
		_:
			p.append_array([Vector2(0.75, 0.2), Vector2(0.7, 0.8), Vector2(0.85, 0.3), Vector2(0.8, 0.9), Vector2(0.95, 0.4), Vector2(0.72, 0.55)])
	return p


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color.WHITE)
	draw_rect(Rect2(Vector2.ZERO, size), UIKit.INK, false, 1.0)
	draw_line(Vector2(6, size.y * 0.82), Vector2(size.x - 6, size.y * 0.82), Color(0.6, 0.6, 0.7), 1.0)
	var points: PackedVector2Array = _points()
	for i: int in points.size():
		points[i] = points[i] * (size - Vector2(8, 6)) + Vector2(4, 3)
	if traced:
		for i: int in points.size() - 1:
			draw_dashed_line(points[i] + Vector2(2, 2), points[i + 1] + Vector2(2, 2), Color(0.55, 0.55, 0.62), 1.0, 2.0)
	var count: int = clampi(int(ceil(points.size() * _progress)), 1, points.size())
	for i: int in count - 1:
		if style == "stitched" and i % 2 == 1:
			continue
		draw_line(points[i], points[i + 1], Color("#14246e"), 2.0)
