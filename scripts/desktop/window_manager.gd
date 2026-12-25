class_name WindowManager
extends Control
## Opens, focuses, minimises and closes WinyWindows inside its own rectangle.

signal windows_changed

var _windows: Dictionary = {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## `factory` builds the window body and is only called when a new window opens.
func open(id: String, title: String, factory: Callable, rect: Rect2, options: Dictionary = {}) -> WinyWindow:
	if _windows.has(id):
		var existing: WinyWindow = _windows[id]
		existing.restore()
		if existing.content.has_method("refresh"):
			existing.content.call("refresh")
		return existing
	var window: WinyWindow = WinyWindow.new()
	add_child(window)
	if WinyWindow.remembered.has(id):
		var kept: Vector2 = WinyWindow.remembered[id]
		rect.size = kept.min(size) if size.x > 0.0 else kept
		rect.position = rect.position.min((size - rect.size).max(Vector2.ZERO))
	window.setup(id, title, factory.call() as Control, rect, options)
	window.close_requested.connect(func(which: WinyWindow) -> void: close(which.app_id))
	window.state_changed.connect(func(_which: WinyWindow) -> void: windows_changed.emit())
	_windows[id] = window
	window.clamp_to_host.call_deferred()
	windows_changed.emit()
	return window


func close(id: String) -> void:
	if not _windows.has(id):
		return
	var window: WinyWindow = _windows[id]
	_windows.erase(id)
	remove_child(window)
	window.queue_free()
	windows_changed.emit()


func close_all() -> void:
	for id: String in _windows.keys():
		close(id)


func window(id: String) -> WinyWindow:
	return _windows.get(id)


func ids() -> Array:
	return _windows.keys()


func refresh(id: String = "") -> void:
	for key: String in _windows:
		if id.is_empty() or key == id:
			var body: Control = (_windows[key] as WinyWindow).content
			if body.has_method("refresh"):
				body.call("refresh")


## The topmost visible window under a point, or null.
func window_at(point: Vector2) -> WinyWindow:
	for i: int in range(get_child_count() - 1, -1, -1):
		var child: Node = get_child(i)
		if child is WinyWindow and (child as WinyWindow).visible and (child as WinyWindow).get_global_rect().has_point(point):
			return child
	return null


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var local: InputEventMouseButton = make_input_local(event) as InputEventMouseButton
		var hit: WinyWindow = window_at(get_global_transform() * local.position)
		if hit != null and hit.get_index() != get_child_count() - 1:
			hit.move_to_front()
			windows_changed.emit()
