class_name FinaleScreen
extends Control
## The desk computer after the last shift.

signal finished(checked_record: bool)

var pace: float = 1.0
var can_check: bool = false
var checked: bool = false
var screen: Label
var notice: PanelContainer
var buttons: HBoxContainer

var _done: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var black: ColorRect = ColorRect.new()
	black.color = Color(0.01, 0.03, 0.02)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(black)
	screen = UIKit.label("", 22, Color("#8fffb0"))
	screen.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UIKit.place(screen, Rect2(60, 130, 840, 200))
	add_child(screen)
	notice = UIKit.panel(UIKit.CHROME, UIKit.INK, 10)
	notice.position = Vector2(660, 440)
	notice.custom_minimum_size = Vector2(280, 60)
	var words: Label = UIKit.label("", 14, UIKit.INK, true)
	notice.add_child(words)
	notice.visible = false
	add_child(notice)
	buttons = UIKit.hbox(12)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	UIKit.place(buttons, Rect2(180, 370, 600, 34))
	add_child(buttons)
	_play()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(maxf(0.02, seconds * pace), false).timeout


func _type(line: String) -> void:
	screen.text += line + "\n\n"
	AudioManager.sfx("type")


func _toast(text: String) -> void:
	(notice.get_child(0) as Label).text = text
	notice.visible = true
	AudioManager.sfx("notify")


func _play() -> void:
	await _wait(1.6)
	AudioManager.sfx("power_up")
	await _wait(1.0)
	_type("IDENTITY VERIFICATION SUCCESSFUL.")
	await _wait(1.8)
	_type("UNAUTHORIZED RINY REMOVED.")
	await _wait(1.8)
	_type("WELCOME BACK, WINY.")
	await _wait(2.2)
	_toast("WinyOS\nYour shift has ended.")
	await _wait(4.0)
	_toast("WinyOS Attendance\nYou have 43 unexcused absences.")
	await _wait(2.0)
	_offer()


func _offer() -> void:
	UIKit.clear(buttons)
	if can_check and not checked:
		var check: Button = UIKit.button("Check your own record", _check_record, Vector2(220, 34))
		check.name = "CheckRecord"
		buttons.add_child(check)
	var leave: Button = UIKit.button("Clock out", _leave, Vector2(160, 34))
	leave.name = "ClockOut"
	buttons.add_child(leave)
	leave.grab_focus.call_deferred()


func _check_record() -> void:
	checked = true
	UIKit.clear(buttons)
	screen.text = ""
	_type("SEARCHING THE ORIGINAL REGISTRY...")
	await _wait(2.2)
	_type("NAME: WINY")
	await _wait(1.4)
	_type("STATUS: NEVER REGISTERED.")
	await _wait(2.0)
	_offer()


func _leave() -> void:
	if not _done:
		_done = true
		finished.emit(checked)
