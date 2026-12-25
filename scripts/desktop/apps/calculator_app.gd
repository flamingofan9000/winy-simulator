extends DesktopApp
## A working calculator with one opinion.

var display: String = "0"

var _screen: Label
var _stored: float = 0.0
var _operator: String = ""
var _fresh: bool = true


func _build() -> void:
	var frame: PanelContainer = UIKit.panel(Color("#bfe8c4"), UIKit.INK, 5)
	add_child(frame)
	_screen = UIKit.label("0", 20)
	_screen.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	frame.add_child(_screen)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 4
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(grid)
	for key: String in ["7", "8", "9", "/", "4", "5", "6", "*", "1", "2", "3", "-", "C", "0", ".", "+", "±", "="]:
		var button: Button = UIKit.button(key, press.bind(key), Vector2(42, 32), 15)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.name = "Key_%d" % grid.get_child_count()
		grid.add_child(button)


func press(key: String) -> void:
	if key.is_valid_int():
		display = key if _fresh or display == "0" else display + key
		_fresh = false
		display = display.left(12)
	elif key == ".":
		if _fresh:
			display = "0."
			_fresh = false
		elif not display.contains("."):
			display += "."
	elif key == "C":
		display = "0"
		_stored = 0.0
		_operator = ""
		_fresh = true
	elif key == "±":
		display = _format(-display.to_float())
	else:
		if not _operator.is_empty() and not _fresh:
			display = _apply(_stored, display.to_float(), _operator)
		_stored = display.to_float()
		_operator = "" if key == "=" else key
		_fresh = true
	_screen.text = display
	if key == "=" and display == "4343":
		GameManager.set_story_flag("vault")
		GameManager.persist()
		desktop.notify("WinyOS", "A folder has appeared in File Explorer.")


func _apply(a: float, b: float, operator: String) -> String:
	match operator:
		"+":
			return _format(a + b)
		"-":
			return _format(a - b)
		"*":
			return _format(a * b)
		"/":
			return "Winy/0" if b == 0.0 else _format(a / b)
	return _format(b)


func _format(value: float) -> String:
	if value == floorf(value) and absf(value) < 1.0e12:
		return str(int(value))
	return String.num(value, 6)
