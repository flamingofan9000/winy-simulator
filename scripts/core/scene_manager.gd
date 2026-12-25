extends Node
## Scene changes with fades, plus the persistent subtitle overlay.

signal scene_changed

var params: Dictionary = {}
var busy: bool = false
var _layer: CanvasLayer
var _fade: ColorRect
var _subtitle_box: PanelContainer
var _subtitle: Label
var _subtitle_time: float = 0.0
var _subtitle_bottom: float = 534.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_layer = CanvasLayer.new()
	_layer.layer = 100
	add_child(_layer)
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_fade)
	_subtitle_box = PanelContainer.new()
	_subtitle_box.add_theme_stylebox_override("panel", UIKit.box(Color(0, 0, 0, 0.82), Color(0.7, 0.7, 0.7), 1, 6))
	_subtitle_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_subtitle_box.position = Vector2(180, 486)
	_subtitle_box.size = Vector2(600, 40)
	_subtitle_box.visible = false
	_layer.add_child(_subtitle_box)
	_subtitle = UIKit.label("", 14, Color(1, 1, 0.85))
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle.custom_minimum_size = Vector2(580, 0)
	_subtitle_box.add_child(_subtitle)
	AudioManager.subtitle_requested.connect(show_subtitle)


func _process(delta: float) -> void:
	_subtitle_box.position.y = _subtitle_bottom - _subtitle_box.size.y
	if _subtitle_time > 0.0:
		_subtitle_time -= delta
		if _subtitle_time <= 0.0:
			_subtitle_box.visible = false


func show_subtitle(text: String, duration: float) -> void:
	if not SettingsManager.flag("subtitles"):
		return
	_subtitle.text = text
	_subtitle_box.size = Vector2(_subtitle.custom_minimum_size.x + 20.0, 0)
	_subtitle_box.visible = true
	_subtitle_time = duration


## Where subtitles appear; each screen keeps them clear of its own controls.
func place_subtitles(left: float = 180.0, bottom: float = 534.0, width: float = 600.0) -> void:
	_subtitle_bottom = bottom
	_subtitle_box.position = Vector2(left, bottom - 40.0)
	_subtitle.custom_minimum_size.x = width - 20.0
	_subtitle_box.size = Vector2(width, 0)


func clear_subtitle() -> void:
	_subtitle_time = 0.0
	_subtitle_box.visible = false


func goto(path: String, new_params: Dictionary = {}, fade_time: float = 0.35) -> void:
	if busy:
		return
	busy = true
	var route: Array = Presentation.route(path, new_params)
	path = route[0]
	params = route[1]
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	if fade_time > 0.0:
		var out: Tween = create_tween()
		out.tween_property(_fade, "color:a", 1.0, fade_time)
		await out.finished
	else:
		_fade.color.a = 1.0
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	clear_subtitle()
	place_subtitles()
	get_tree().change_scene_to_file(path)
	await get_tree().process_frame
	await get_tree().process_frame
	busy = false
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scene_changed.emit()
	create_tween().tween_property(_fade, "color:a", 0.0, maxf(fade_time, 0.05))
