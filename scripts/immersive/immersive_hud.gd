class_name ImmersiveHud
extends Control
## The little that is on screen while walking: where you are, what to do next,
## what the thing in front of you does, and what you are thinking.

var crosshair: Label
var prompt: Label
var objective: Label
var place: Label
var thought_label: Label
var fade: ColorRect

var _toasts: VBoxContainer
var _thought_time: float = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair = _text("+", 16, Rect2(470, 259, 20, 22), HORIZONTAL_ALIGNMENT_CENTER)
	prompt = _text("", 15, Rect2(230, 300, 500, 24), HORIZONTAL_ALIGNMENT_CENTER)
	prompt.name = "Prompt"
	objective = _text("", 13, Rect2(10, 8, 640, 40), HORIZONTAL_ALIGNMENT_LEFT)
	objective.name = "Objective"
	place = _text("", 13, Rect2(640, 8, 310, 20), HORIZONTAL_ALIGNMENT_RIGHT)
	_text("Tab: directory    Esc: pause", 11, Rect2(10, 518, 300, 18), HORIZONTAL_ALIGNMENT_LEFT).modulate.a = 0.6
	thought_label = _text("", 19, Rect2(180, 360, 600, 50), HORIZONTAL_ALIGNMENT_CENTER)
	thought_label.name = "Thought"
	thought_label.add_theme_color_override("font_color", Color("#cfe0ff"))
	_toasts = UIKit.vbox(3)
	_toasts.position = Vector2(10, 52)
	_toasts.custom_minimum_size.x = 320
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toasts)
	fade = ColorRect.new()
	fade.color = Color(0, 0, 0, 0)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(fade)


func _text(text: String, size: int, rect: Rect2, align: HorizontalAlignment) -> Label:
	var label: Label = UIKit.label(text, size, Color.WHITE)
	label.horizontal_alignment = align
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_constant_override("outline_size", 5)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	UIKit.place(label, rect)
	return label


func message(text: String, duration: float = 5.0) -> void:
	var label: Label = UIKit.label(text, 13, Color("#fff3b0"), true)
	label.custom_minimum_size.x = 320
	label.add_theme_constant_override("outline_size", 5)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_toasts.add_child(label)
	while _toasts.get_child_count() > 3:
		_toasts.get_child(0).free()
	var tween: Tween = label.create_tween()
	tween.tween_interval(duration)
	tween.tween_property(label, "modulate:a", 0.0, 0.6)
	tween.tween_callback(label.queue_free)


func think(line: String, duration: float = 4.5) -> void:
	thought_label.text = line
	_thought_time = duration


func _process(delta: float) -> void:
	if _thought_time > 0.0:
		_thought_time -= delta
		if _thought_time <= 0.0:
			thought_label.text = ""
