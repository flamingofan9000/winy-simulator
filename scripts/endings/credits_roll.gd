class_name CreditsRoll
extends Control
## Scrolling credits, used from the menu and after the final shift.

signal finished

const TEXT: String = """WINY SIMULATOR


A Winy Company Ltd. Production

Game, pixels, sounds and music
generated especially for this project

Engine
Godot Engine (MIT licence)

Starring
Winy .......................... Winy
Riny .................... not Winy
Tiny ........................ himself
Biny ...................... 10110
Gary ............ a normal person
Winy.exe ............. Not Responding

Verification Department
You

No thumbs were harmed.
All sandwiches are fictional.

Winy Company Ltd. would like to remind you
to back up your computer to a Winy account.


Thank you for working here."""

var speed: float = 34.0
var _label: Label
var _done: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0.02, 0.02, 0.05, 0.97)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	_label = UIKit.label(TEXT, 17, Color.WHITE)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.position = Vector2(0, 480)
	_label.size.x = 960
	add_child(_label)
	var skip: Button = UIKit.button("Skip", finish, Vector2(90, 30))
	skip.name = "SkipCredits"
	skip.position = Vector2(850, 495)
	add_child(skip)
	skip.grab_focus.call_deferred()


func _process(delta: float) -> void:
	_label.position.y -= speed * delta
	if _label.position.y + _label.size.y < -10.0:
		finish()


func finish() -> void:
	if not _done:
		_done = true
		finished.emit()
