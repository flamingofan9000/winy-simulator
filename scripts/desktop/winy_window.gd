class_name WinyWindow
extends PanelContainer
## A draggable window used by WinyOS apps and by physical paperwork.

signal close_requested(window: WinyWindow)
signal state_changed(window: WinyWindow)
signal drag_released(window: WinyWindow, mouse: Vector2)

var app_id: String = ""
var title_text: String = ""
var content: Control
var maximized: bool = false
var paper: bool = false

var _title_bar: PanelContainer
var _title_label: Label
var _restore: Rect2
var _dragging: bool = false
var _grab: Vector2
var _max_button: Button


func setup(id: String, title: String, body: Control, rect: Rect2, options: Dictionary = {}) -> void:
	app_id = id
	name = "Window_" + id
	title_text = title
	content = body
	paper = bool(options.get("paper", false))
	var frame_color: Color = Color("#d8c8a0") if paper else UIKit.CHROME
	add_theme_stylebox_override("panel", UIKit.box(frame_color, UIKit.INK, 2, 3))
	var column: VBoxContainer = UIKit.vbox(2)
	add_child(column)
	_title_bar = PanelContainer.new()
	_title_bar.add_theme_stylebox_override("panel", UIKit.box(Color("#7a5a34") if paper else UIKit.BLUE, UIKit.INK, 0, 2))
	_title_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_title_bar.mouse_default_cursor_shape = Control.CURSOR_MOVE
	_title_bar.gui_input.connect(_on_title_input)
	column.add_child(_title_bar)
	var row: HBoxContainer = UIKit.hbox(2)
	_title_bar.add_child(row)
	_title_label = UIKit.label(title, 12, Color.WHITE)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.clip_text = true
	row.add_child(_title_label)
	if not paper:
		row.add_child(_title_button("_", "Minimize", minimize))
		_max_button = _title_button("□", "Maximize", toggle_maximize)
		row.add_child(_max_button)
	row.add_child(_title_button("X", "Close", close))
	var holder: PanelContainer = PanelContainer.new()
	holder.add_theme_stylebox_override("panel", UIKit.box(UIKit.PAPER, UIKit.INK, 1, 5))
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.clip_contents = true
	column.add_child(holder)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.add_child(body)
	position = rect.position
	size = rect.size


func _title_button(text: String, tip: String, action: Callable) -> Button:
	var button: Button = UIKit.button(text, action, Vector2(20, 16), 10)
	button.tooltip_text = tip
	button.name = tip
	return button


func set_title(title: String) -> void:
	title_text = title
	_title_label.text = title


func close() -> void:
	close_requested.emit(self)


func minimize() -> void:
	visible = false
	state_changed.emit(self)


func restore() -> void:
	visible = true
	move_to_front()
	state_changed.emit(self)


func toggle_maximize() -> void:
	var host: Control = get_parent() as Control
	if maximized:
		position = _restore.position
		size = _restore.size
	else:
		_restore = Rect2(position, size)
		position = Vector2.ZERO
		size = host.size
	maximized = not maximized
	move_to_front()
	state_changed.emit(self)


## Keeps the title bar reachable inside the host area.
func clamp_to_host() -> void:
	var host: Control = get_parent() as Control
	if host == null:
		return
	position.x = clampf(position.x, 40.0 - size.x, host.size.x - 40.0)
	position.y = clampf(position.y, 0.0, host.size.y - 24.0)


func _on_title_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			move_to_front()
			if event.double_click and not paper:
				toggle_maximize()
				return
			_dragging = not maximized
			_grab = get_global_mouse_position() - global_position
		else:
			if _dragging:
				drag_released.emit(self, get_global_mouse_position())
			_dragging = false
	elif event is InputEventMouseMotion and _dragging:
		global_position = get_global_mouse_position() - _grab
		clamp_to_host()
