class_name GlitchOverlay
extends Control
## Screen tearing drawn as flat bars. Much gentler with reduced flashing on.

var intensity: float = 0.0

var _timer: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.5 if SettingsManager.flag("reduced_flashing") else 0.09
		queue_redraw()


func _draw() -> void:
	if intensity <= 0.0:
		return
	var calm: bool = SettingsManager.flag("reduced_flashing")
	var count: int = int(intensity * (4.0 if calm else 14.0))
	for i: int in count:
		var height: float = randf_range(2.0, 9.0)
		var colour: Color = [Color(1, 0.1, 0.4), Color(0.1, 0.9, 0.8), Color(1, 1, 1)][randi() % 3]
		colour.a = 0.12 if calm else 0.3
		# Keep the middle of the screen readable.
		var y: float = randf_range(0.0, size.y)
		var width: float = randf_range(40.0, 300.0)
		var x: float = randf_range(0.0, size.x - width)
		if absf(y - size.y * 0.5) < 60.0:
			x = 0.0 if randf() < 0.5 else size.x - width * 0.5
			width *= 0.5
		draw_rect(Rect2(x, y, width, height), colour)
