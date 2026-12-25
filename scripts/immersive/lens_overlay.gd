class_name LensOverlay
extends Control
## Screen dressing for the 3D desk: corner marks on whatever is under the
## pointer, and a darkened frame while leaning in to look at someone.

var _mark: Rect2 = Rect2()
var _strength: float = 0.0
var _wanted: float = 0.0
var _vignette: GradientTexture2D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var gradient: Gradient = Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gradient.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.12), Color(0, 0, 0, 0.82)])
	_vignette = GradientTexture2D.new()
	_vignette.gradient = gradient
	_vignette.fill = GradientTexture2D.FILL_RADIAL
	_vignette.fill_from = Vector2(0.5, 0.45)
	_vignette.fill_to = Vector2(1.05, 0.95)
	_vignette.width = 240
	_vignette.height = 135


func fade(on: bool) -> void:
	_wanted = 1.0 if on else 0.0


func mark(rect: Rect2) -> void:
	_mark = rect
	queue_redraw()


func _process(delta: float) -> void:
	_strength = move_toward(_strength, _wanted, delta * 5.0)


func _draw() -> void:
	if _strength > 0.0:
		draw_texture_rect(_vignette, Rect2(Vector2.ZERO, size), false, Color(1, 1, 1, _strength))
		draw_rect(Rect2(0, 30, size.x, 22 * _strength), Color(0, 0, 0, 0.85 * _strength))
		draw_rect(Rect2(0, size.y - 22 * _strength, size.x, 22 * _strength), Color(0, 0, 0, 0.85 * _strength))
	if _mark.size.x <= 0.0:
		return
	var box: Rect2 = _mark.grow(4)
	var arm: float = clampf(minf(box.size.x, box.size.y) * 0.25, 6.0, 22.0)
	for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		var at: Vector2 = box.position + box.size * corner
		var inward: Vector2 = Vector2(1.0 - 2.0 * corner.x, 1.0 - 2.0 * corner.y)
		for width: Array in [[4.0, Color(0, 0, 0, 0.7)], [2.0, Color("#ffe27a")]]:
			draw_line(at, at + Vector2(arm * inward.x, 0), width[1], width[0])
			draw_line(at, at + Vector2(0, arm * inward.y), width[1], width[0])
