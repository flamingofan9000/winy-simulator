class_name WinyDesktop
extends Control
## WinyOS: wallpaper, shortcuts, taskbar, start menu, notifications and apps.

signal app_opened(id: String)
## Lets the first-person desk repeat notifications while the screen is not in focus.
signal notified(title: String, message: String)
## Multiplayer: the transfer app asks the office to show a colleague's case.
signal case_review_requested(owner: int)

const APPS: Dictionary = {
	"window": ["At the Window", "database", "res://scripts/desktop/apps/window_app.gd", Vector2(470, 350)],
	"database": ["Employee Database", "database", "res://scripts/desktop/apps/database_app.gd", Vector2(430, 370)],
	"scanner": ["ID Scanner", "scanner", "res://scripts/desktop/apps/scanner_app.gd", Vector2(330, 320)],
	"email": ["WinyMail", "mail", "res://scripts/desktop/apps/email_app.gd", Vector2(440, 320)],
	"cameras": ["Security Cameras", "camera", "res://scripts/desktop/apps/camera_app.gd", Vector2(400, 350)],
	"incidents": ["Incident Reports", "incident", "res://scripts/desktop/apps/incident_app.gd", Vector2(380, 300)],
	"evidence": ["Evidence Board", "evidence", "res://scripts/desktop/apps/evidence_app.gd", Vector2(400, 320)],
	"store": ["Corporate Store", "store", "res://scripts/desktop/apps/store_app.gd", Vector2(420, 370)],
	"files": ["File Explorer", "files", "res://scripts/desktop/apps/files_app.gd", Vector2(380, 280)],
	"recycle": ["Recycle Bin", "recycle", "res://scripts/desktop/apps/recycle_app.gd", Vector2(360, 260)],
	"calculator": ["Calculator", "calculator", "res://scripts/desktop/apps/calculator_app.gd", Vector2(210, 290)],
	"settings": ["Desktop Settings", "settings", "res://scripts/desktop/apps/settings_app.gd", Vector2(320, 290)],
	"update": ["System Update", "update", "res://scripts/desktop/apps/update_app.gd", Vector2(340, 250)],
	"about": ["About WinyOS", "about", "res://scripts/desktop/apps/about_app.gd", Vector2(310, 270)],
	"recovery": ["Record Recovery", "database", "res://scripts/desktop/apps/recovery_app.gd", Vector2(440, 400)],
}
const SHORTCUTS: Array[String] = ["window", "database", "scanner", "email", "cameras", "incidents", "evidence", "store", "files", "recycle", "calculator", "settings", "update", "about"]
const DEAD_SHORTCUTS: Array = [["Synergy.lnk", "synergy"], ["Productivity Booster", "junk"], ["DO NOT CLICK", "junk"]]
const WALLPAPERS: Array = [["Corporate Teal", "#1f6f78"], ["Beige Ambition", "#a89c7a"], ["Night Shift", "#1c2340"], ["Winy Green", "#2f6b45"], ["Plum Meeting", "#5a3560"]]
const ACCENTS: Array = [["Blue", "#213d8c"], ["Green", "#1f6b3a"], ["Purple", "#53288c"], ["Graphite", "#3a3f48"]]

## The running office day; apps read their data from it. May be null.
var session: OfficeSession
var windows: WindowManager
## Multiplayer additions, keyed like APPS; an entry with the same id replaces it.
var extra_apps: Dictionary = {}
var corruption: int = 0
var ui_broken: bool = false
var junk_clicks: int = 0

var _wallpaper: Control
var _icons: GridContainer
var _taskbar_items: HBoxContainer
var _clock: Label
var _start_button: Button
var _start_menu: PanelContainer
var _toasts: VBoxContainer
var _glitch_timer: float = 0.0
var _glitches: Array[Rect2] = []
var _overlay: Control
var _cascade: int = 0


func _ready() -> void:
	if Net.active:
		extra_apps = CoopData.APPS
	clip_contents = true
	_wallpaper = Control.new()
	_wallpaper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_wallpaper.mouse_filter = Control.MOUSE_FILTER_STOP
	_wallpaper.draw.connect(_draw_wallpaper)
	_wallpaper.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			_start_menu.visible = false)
	add_child(_wallpaper)
	_icons = GridContainer.new()
	_icons.columns = 7
	_icons.position = Vector2(6, 6)
	_icons.add_theme_constant_override("h_separation", 2)
	_icons.add_theme_constant_override("v_separation", 2)
	add_child(_icons)
	_build_icons()
	windows = WindowManager.new()
	add_child(windows)
	_build_taskbar()
	_toasts = UIKit.vbox(4)
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toasts.alignment = BoxContainer.ALIGNMENT_END
	add_child(_toasts)
	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.draw.connect(_draw_glitches)
	add_child(_overlay)
	windows.windows_changed.connect(_refresh_taskbar)
	resized.connect(_layout)
	_layout()


func _layout() -> void:
	windows.position = Vector2.ZERO
	windows.size = size - Vector2(0, 28)
	_toasts.position = Vector2(size.x - 236, size.y - 28 - 170)
	_toasts.size = Vector2(230, 166)
	for id: String in windows.ids():
		var window: WinyWindow = windows.window(id)
		if window.maximized:
			window.size = windows.size
		window.clamp_to_host()
	_wallpaper.queue_redraw()


func _build_icons() -> void:
	UIKit.clear(_icons)
	var labels: bool = SettingsManager.flag("icon_labels")
	for id: String in shortcuts():
		var app: Array = app_info(id)
		_icons.add_child(_shortcut(str(app[0]), str(app[1]), labels, open_app.bind(id)))
	for dead: Array in DEAD_SHORTCUTS:
		_icons.add_child(_shortcut(str(dead[0]), str(dead[1]), labels, _click_dead.bind(str(dead[0]))))


func _shortcut(title: String, icon: String, labels: bool, action: Callable) -> Button:
	var button: Button = Button.new()
	button.flat = true
	button.icon = load("res://assets/sprites/icon_%s.png" % icon)
	button.expand_icon = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	button.custom_minimum_size = Vector2(76, 62)
	button.tooltip_text = title
	button.name = title.validate_node_name()
	if labels:
		button.text = title
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.clip_text = true
	button.add_theme_font_size_override("font_size", int(10 * UIKit.scale))
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, Color.WHITE)
	button.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	button.add_theme_constant_override("outline_size", 3)
	button.add_theme_stylebox_override("hover", UIKit.box(Color(1, 1, 1, 0.18), Color(1, 1, 1, 0.5), 1, 2))
	button.add_theme_stylebox_override("pressed", UIKit.box(Color(1, 1, 1, 0.3), Color.WHITE, 1, 2))
	button.pressed.connect(func() -> void:
		AudioManager.sfx("click")
		action.call())
	return button


func _click_dead(title: String) -> void:
	junk_clicks += 1
	# These shortcuts do nothing, and are very consistent about it.
	if junk_clicks == 12:
		notify("WinyOS", "You have clicked nothing 12 times. Nothing is grateful.")
	if title == "DO NOT CLICK" and junk_clicks == 25:
		notify("WinyOS", "Fine. It still does nothing.")


func refresh_appearance() -> void:
	_build_icons()
	_wallpaper.queue_redraw()
	for id: String in windows.ids():
		_tint_window(windows.window(id))


func app_info(id: String) -> Array:
	return extra_apps.get(id, APPS.get(id, []))


func shortcuts() -> Array:
	var list: Array = []
	for id: String in extra_apps:
		if not SHORTCUTS.has(id) and id != "recovery":
			list.append(id)
	list.append_array(SHORTCUTS)
	return list


func open_app(id: String) -> WinyWindow:
	_start_menu.visible = false
	var app: Array = app_info(id)
	if app.is_empty():
		return null
	var wanted: Vector2 = app[3]
	var area: Vector2 = windows.size
	var rect_size: Vector2 = Vector2(minf(wanted.x, area.x - 4), minf(wanted.y, area.y - 4))
	_cascade = (_cascade + 1) % 6
	var spot: Vector2 = Vector2(12 + _cascade * 20, 8 + _cascade * 14)
	spot.x = minf(spot.x, maxf(0.0, area.x - rect_size.x))
	spot.y = minf(spot.y, maxf(0.0, area.y - rect_size.y))
	var script: GDScript = load(str(app[2]))
	var window: WinyWindow = windows.open(id, str(app[0]), func() -> Control:
		var body: DesktopApp = script.new() as DesktopApp
		body.desktop = self
		return body, Rect2(spot, rect_size))
	_tint_window(window)
	_refresh_taskbar()
	app_opened.emit(id)
	return window


func _tint_window(window: WinyWindow) -> void:
	var accent: Color = Color(str(ACCENTS[int(SettingsManager.value("accent")) % ACCENTS.size()][1]))
	if corruption >= 4:
		accent = Color("#7a1220")
	var bar: PanelContainer = window.get_child(0).get_child(0) as PanelContainer
	bar.add_theme_stylebox_override("panel", UIKit.box(accent, UIKit.INK, 0, 2))


func _build_taskbar() -> void:
	var bar: PanelContainer = UIKit.panel(UIKit.CHROME, UIKit.INK, 2)
	bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -28
	add_child(bar)
	var row: HBoxContainer = UIKit.hbox(3)
	bar.add_child(row)
	_start_button = UIKit.button("Start", func() -> void:
		_start_menu.visible = not _start_menu.visible
		_start_menu.move_to_front(), Vector2(54, 22), 12)
	row.add_child(_start_button)
	_taskbar_items = UIKit.hbox(2)
	_taskbar_items.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_taskbar_items.clip_contents = true
	row.add_child(_taskbar_items)
	_clock = UIKit.label("9:00", 11)
	_clock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_clock)
	_start_menu = UIKit.panel(UIKit.CHROME, UIKit.INK, 3)
	_start_menu.visible = false
	add_child(_start_menu)
	var column: VBoxContainer = UIKit.vbox(1)
	_start_menu.add_child(column)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	column.add_child(grid)
	grid.columns = 3 if not extra_apps.is_empty() else 2
	for id: String in shortcuts():
		grid.add_child(UIKit.button(str(app_info(id)[0]), open_app.bind(id), Vector2(126, 20), 11))
	column.add_child(UIKit.button("Shut Down", func() -> void:
		_start_menu.visible = false
		notify("WinyOS", "You cannot shut down during business hours. Or after."), Vector2(254, 20), 11))
	_start_menu.resized.connect(func() -> void:
		_start_menu.position = Vector2(2, size.y - 30 - _start_menu.size.y))
	_start_menu.visibility_changed.connect(func() -> void:
		_start_menu.position = Vector2(2, size.y - 30 - _start_menu.size.y))


func _refresh_taskbar() -> void:
	UIKit.clear(_taskbar_items)
	for id: String in windows.ids():
		var window: WinyWindow = windows.window(id)
		var button: Button = UIKit.button(window.title_text, _taskbar_click.bind(id), Vector2(0, 22), 10)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.clip_text = true
		button.name = "Task_" + id
		if not window.visible:
			button.modulate = Color(0.75, 0.75, 0.75)
		_taskbar_items.add_child(button)


func _taskbar_click(id: String) -> void:
	var window: WinyWindow = windows.window(id)
	if window == null:
		return
	if not window.visible:
		window.restore()
	elif window.get_index() == windows.get_child_count() - 1:
		window.minimize()
	else:
		window.move_to_front()


func set_clock(text: String) -> void:
	_clock.text = text


func notify(title: String, message: String, duration: float = 6.0) -> void:
	notified.emit(title, message)
	AudioManager.sfx("notify")
	while _toasts.get_child_count() >= 3:
		var oldest: Node = _toasts.get_child(0)
		_toasts.remove_child(oldest)
		oldest.queue_free()
	var card: PanelContainer = UIKit.panel(Color("#fff7c8"), UIKit.INK, 5)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var column: VBoxContainer = UIKit.vbox(1)
	card.add_child(column)
	column.add_child(UIKit.label(title, 11, UIKit.BLUE))
	var body: Label = UIKit.label(message, 11, UIKit.INK, true)
	body.custom_minimum_size.x = 215
	column.add_child(body)
	card.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			card.queue_free())
	_toasts.add_child(card)
	# The tween belongs to the card, so dismissing it early cancels the timeout.
	var expire: Tween = card.create_tween()
	expire.tween_interval(duration)
	expire.tween_callback(card.queue_free)


func set_corruption(level: int) -> void:
	corruption = level
	for id: String in windows.ids():
		_tint_window(windows.window(id))
	_wallpaper.queue_redraw()


func _process(delta: float) -> void:
	if corruption < 2:
		if not _glitches.is_empty():
			_glitches.clear()
			_overlay.queue_redraw()
		return
	_glitch_timer -= delta
	if _glitch_timer > 0.0:
		return
	_glitches.clear()
	var calm: bool = SettingsManager.flag("reduced_flashing")
	_glitch_timer = 0.12 if randf() < 0.5 else randf_range(1.0, 5.0 - corruption * 0.6)
	if _glitch_timer < 0.5:
		for i: int in corruption * (1 if calm else 2):
			_glitches.append(Rect2(randf() * size.x, randf() * size.y, randf_range(20, 160), randf_range(2, 7)))
	_overlay.queue_redraw()


func _draw_glitches() -> void:
	var alpha: float = 0.25 if SettingsManager.flag("reduced_flashing") else 0.6
	for i: int in _glitches.size():
		var color: Color = Color("#ff2b4d") if i % 2 == 0 else Color("#35e0c8")
		_overlay.draw_rect(_glitches[i], Color(color, alpha))


func _draw_wallpaper() -> void:
	var base: Color = Color(str(WALLPAPERS[int(SettingsManager.value("wallpaper")) % WALLPAPERS.size()][1]))
	if corruption >= 3:
		base = base.lerp(Color("#3a0d14"), (corruption - 2) * 0.3)
	_wallpaper.draw_rect(Rect2(Vector2.ZERO, _wallpaper.size), base)
	for i: int in 12:
		_wallpaper.draw_rect(Rect2(0, i * 44, _wallpaper.size.x, 2), base.lightened(0.05))
	var logo: Texture2D = load("res://assets/sprites/logo_%s.png" % ("riny" if corruption >= 4 else "winy"))
	var at: Vector2 = Vector2(_wallpaper.size.x - 150, _wallpaper.size.y - 180)
	_wallpaper.draw_texture_rect(logo, Rect2(at, Vector2(112, 112)), false, Color(1, 1, 1, 0.28))
	var version: String = "WinyOS 11" if corruption < 5 else "RinyOS 11"
	_wallpaper.draw_string(get_theme_default_font(), at + Vector2(16, 130), version, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.45))
