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

## How far in from the edge the pointer can take hold of it, and of a corner.
const EDGE: float = 6.0
const CORNER: float = 16.0
## The size each window was last left at, so it opens that way again.
static var remembered: Dictionary = {}

var _sizing: Vector2i = Vector2i.ZERO
var _sizing_from: Rect2
var _sizing_grab: Vector2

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
	add_theme_stylebox_override("panel", UIKit.box(frame_color, UIKit.INK, 2, int(EDGE)))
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
	queue_redraw()
	move_to_front()
	state_changed.emit(self)


## Which edges are under the pointer: x is -1 left or 1 right, y is 1 bottom.
## The top edge is the title bar, which moves the window instead.
func edge_at(at: Vector2) -> Vector2i:
	if maximized:
		return Vector2i.ZERO
	var near_x: float = CORNER if at.y > size.y - CORNER else EDGE
	var near_y: float = CORNER if at.x > size.x - CORNER or at.x < CORNER else EDGE
	var edge: Vector2i = Vector2i.ZERO
	if at.x <= near_x:
		edge.x = -1
	elif at.x >= size.x - near_x:
		edge.x = 1
	if at.y >= size.y - near_y:
		edge.y = 1
	return edge


func _get_cursor_shape(at: Vector2 = Vector2.ZERO) -> CursorShape:
	var edge: Vector2i = _sizing if _sizing != Vector2i.ZERO else edge_at(at)
	if edge.x != 0 and edge.y != 0:
		return CURSOR_FDIAGSIZE if edge.x > 0 else CURSOR_BDIAGSIZE
	if edge.x != 0:
		return CURSOR_HSIZE
	return CURSOR_VSIZE if edge.y != 0 else CURSOR_ARROW


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			move_to_front()
			_sizing = edge_at(event.position)
			_sizing_from = Rect2(position, size)
			_sizing_grab = get_parent().get_local_mouse_position()
		elif _sizing != Vector2i.ZERO:
			_sizing = Vector2i.ZERO
			remembered[app_id] = size
			state_changed.emit(self)
	elif event is InputEventMouseMotion and _sizing != Vector2i.ZERO:
		resize_by(_sizing, get_parent().get_local_mouse_position() - _sizing_grab, _sizing_from)


## Drags the given edges of `from` by `moved`, keeping the others where they are,
## never smaller than the contents need nor larger than the screen.
func resize_by(edge: Vector2i, moved: Vector2, from: Rect2) -> void:
	var host: Control = get_parent() as Control
	var smallest: Vector2 = get_combined_minimum_size().max(Vector2(180, 120))
	var wanted: Vector2 = from.size
	if edge.x != 0:
		var room: float = from.end.x if edge.x < 0 else host.size.x - from.position.x
		wanted.x = clampf(from.size.x + moved.x * edge.x, smallest.x, maxf(smallest.x, room))
	if edge.y != 0:
		wanted.y = clampf(from.size.y + moved.y, smallest.y, maxf(smallest.y, host.size.y - from.position.y))
	size = wanted
	if edge.x < 0:
		position.x = from.end.x - size.x


## Three notches in the corner that can be dragged.
func _draw() -> void:
	if maximized:
		return
	for i: int in 3:
		var reach: float = 4.0 + i * 4.0
		draw_line(Vector2(size.x - reach, size.y - 1), Vector2(size.x - 1, size.y - reach), UIKit.INK, 1.0)


func end_position() -> Vector2:
	return position + size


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
