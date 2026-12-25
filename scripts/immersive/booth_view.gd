class_name BoothView
extends Control
## The verification desk in 3D. The shift itself is the normal office node
## (single-player or shared): this hides its flat desk and drives the same
## functions from objects on a real one. No rule lives here.

signal stand_requested
signal clock_out_requested
signal attention_needed

const SEAT_OFFSET: Vector3 = Vector3(-1.05, 1.42, 0.0)
const STAND_X: float = 1.9
const DOOR_X: float = 7.4
## Where WinyOS is shown while the computer is in use, and how much bigger than
## life. The second monitor upgrade can trade the size for room.
const DISPLAY: Rect2 = Rect2(10, 34, 940, 504)
const ZOOM: float = 1.3
const PIXEL: float = 0.027
const STAMP_COLORS: Dictionary = {"winy": "#2f8f4e", "riny": "#b0302c", "staff": "#2b5fb0", "reject": "#565b66"}

var office: Control
var world: Node3D
var camera: Camera3D
var view_size: Callable
var desk: Vector3 = Vector3.ZERO

var seated: bool = false
var on_break: bool = false
var computer_open: bool = false
var _roomy: bool = false
var shift_over: bool = false
var hovered: String = ""
var monitor_on: bool = true

var _root: Node3D
var _targets: Dictionary = {}
var _order: Array[String] = []
var _visitor: Sprite3D
var _mark: Label3D
var _break_sign: Label3D
var _screen_material: StandardMaterial3D
var _screen_holder: SubViewportContainer
var _screen_view: SubViewport
var _frame: Panel
var _leave_computer: Button
var _widen: Button
var _bubble: PanelContainer
var _speech: Label
var _patience: ProgressBar
var _tooltip: Label
var _toasts: VBoxContainer
var _break_button: Button
var _report_handled: bool = false
var _was_busy: bool = false
var _phantom: float = 30.0
var _phantom_left: float = 0.0
## The part of the visitor the camera is leaning in on, or "".
var zoomed: String = ""
var _zoom_from: Array = []
var _zoom_tween: Tween
var _zoom_uid: String = ""
var _lens: LensOverlay
var _caption: PanelContainer
var _caption_title: Label
var _caption_text: Label


## `office` must already be in the tree (its _ready has run).
func attach(office_node: Control, scene_root: Node3D, view_camera: Camera3D, desk_center: Vector3) -> void:
	office = office_node
	world = scene_root
	camera = view_camera
	desk = desk_center
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	office.mouse_filter = Control.MOUSE_FILTER_IGNORE
	office.inspect_view = zoom_on
	_take_over_office()
	_build_desk()
	_build_monitor()
	_build_overlay()


func _take_over_office() -> void:
	office.visitor_view.visible = false
	for item: Control in office._desk_items:
		item.visible = false
	for child: Node in office.get_children():
		if child is TextureRect or child is ProgressBar:
			(child as Control).visible = false
	for tab: Button in office._booth_tabs:
		tab.visible = false
	office._monitor.visible = false
	# The flat card is replaced by the one on the desk, but its "visible" flag
	# still says whether there is a card, so it is only made untouchable.
	office._card_button.modulate.a = 0.0
	office._card_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	office._card_button.focus_mode = Control.FOCUS_NONE
	# Likewise the gun button and the mark on the flat form: the desk shows both.
	office._gun_button.modulate.a = 0.0
	office._gun_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	office._gun_button.focus_mode = Control.FOCUS_NONE
	office._form_mark.modulate.a = 0.0
	office._hint.position = Vector2(612, 34)


func _build_overlay() -> void:
	_lens = LensOverlay.new()
	_lens.name = "Lens"
	add_child(_lens)
	_caption = UIKit.panel(Color(0.05, 0.06, 0.1, 0.94), Color("#ffe27a"), 8)
	_caption.name = "Caption"
	_caption.position = Vector2(230, 424)
	_caption.custom_minimum_size = Vector2(500, 0)
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption.visible = false
	var lines: VBoxContainer = UIKit.vbox(3)
	_caption.add_child(lines)
	_caption_title = UIKit.label("", 15, Color("#ffe27a"))
	lines.add_child(_caption_title)
	_caption_text = UIKit.label("", 13, Color.WHITE, true)
	_caption_text.name = "Description"
	_caption_text.custom_minimum_size.x = 482
	lines.add_child(_caption_text)
	lines.add_child(UIKit.label("Click another feature to look at it. Click anywhere else or press Esc to sit back.", 10, Color(0.7, 0.72, 0.8)))
	add_child(_caption)
	add_child(_frame)
	add_child(_screen_holder)
	_bubble = UIKit.panel(Color("#fffdf0"), UIKit.INK, 6)
	_bubble.position = Vector2(280, 34)
	_bubble.custom_minimum_size = Vector2(400, 0)
	_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble.visible = false
	add_child(_bubble)
	var column: VBoxContainer = UIKit.vbox(3)
	_bubble.add_child(column)
	_speech = UIKit.label("", 13, UIKit.INK, true)
	_speech.custom_minimum_size.x = 388
	column.add_child(_speech)
	_patience = ProgressBar.new()
	_patience.show_percentage = false
	_patience.custom_minimum_size = Vector2(150, 7)
	_patience.tooltip_text = "Visitor patience"
	column.add_child(_patience)
	_tooltip = UIKit.label("", 13, Color.WHITE)
	_tooltip.add_theme_stylebox_override("normal", UIKit.box(Color(0, 0, 0, 0.8), Color(1, 1, 0.6), 1, 5))
	_tooltip.visible = false
	_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tooltip)
	_toasts = UIKit.vbox(4)
	_toasts.position = Vector2(690, 120)
	_toasts.custom_minimum_size = Vector2(260, 0)
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toasts)
	_leave_computer = UIKit.button("Leave computer (Esc)", close_computer, Vector2(180, 24), 12)
	_leave_computer.name = "LeaveComputer"
	_leave_computer.position = Vector2(770, 44)
	_leave_computer.visible = false
	add_child(_leave_computer)
	if GameManager.has_upgrade("monitor_space"):
		_widen = UIKit.button("More room", toggle_wide, Vector2(120, 24), 12)
		_widen.name = "Widen"
		_widen.position = Vector2(586, 4)
		_widen.visible = false
		add_child(_widen)


# ---------------------------------------------------------------- 3D desk

func _material(color: String, texture: String = "") -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color(color)
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	if not texture.is_empty():
		material.albedo_texture = load(texture)
	return material


func _box(at: Vector3, size: Vector3, color: String, parent: Node3D = null, turn: float = 0.0) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = _material(color)
	instance.position = at
	instance.rotation.y = turn
	(_root if parent == null else parent).add_child(instance)
	return instance


## Text lying flat on the desk, readable from the chair.
func _flat(text: String, at: Vector3, color: Color = UIKit.INK, size: int = 30) -> Label3D:
	var label: Label3D = Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = 0.0016
	label.modulate = color
	label.outline_size = 0
	label.position = at
	label.rotation = Vector3(-PI / 2, -PI / 2, 0)
	_root.add_child(label)
	return label


## A tent card: for things at the back, where writing on the desk cannot be read.
func _upright(text: String, at: Vector3) -> Label3D:
	var label: Label3D = _flat(text, at)
	label.rotation = Vector3.ZERO
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.outline_size = 10
	label.outline_modulate = Color("#f4f0e0")
	return label


## Desk coordinates: x away from the chair, z to the right, y above the top.
func _at(x: float, z: float, y: float = 0.0) -> Vector3:
	return desk + Vector3(x, 0.89 + y, z)


func _target(id: String, label: String, center: Vector3, size: Vector3, action: Callable) -> Dictionary:
	var entry: Dictionary = {"id": id, "label": label, "box": AABB(center - size * 0.5, size), "action": action,
		"nodes": [] as Array, "enabled": true}
	_targets[id] = entry
	_order.append(id)
	return entry


func _build_desk() -> void:
	_root = Node3D.new()
	_root.name = "LiveDesk"
	world.add_child(_root)
	var form: MeshInstance3D = _box(_at(-0.38, -0.3, 0.006), Vector3(0.42, 0.012, 0.34), "#f4f0e0")
	var form_text: Label3D = _flat("ENTRY FORM\n\n\n(stamp here)", _at(-0.38, -0.3, 0.014))
	_target("form", "Entry form: stamp it here", _at(-0.38, -0.3, 0.03), Vector3(0.44, 0.08, 0.36), office.stamp_form).nodes = [form, form_text]
	_mark = _flat("", _at(-0.4, -0.3, 0.018), UIKit.BAD, 70)

	var card: MeshInstance3D = _box(_at(-0.4, 0.08, 0.012), Vector3(0.18, 0.02, 0.27), "#dfe6f4")
	var card_photo: MeshInstance3D = _box(_at(-0.4, 0.0, 0.024), Vector3(0.1, 0.004, 0.08), "#f2c29a")
	var card_text: Label3D = _flat("ID CARD", _at(-0.4, 0.13, 0.026))
	_target("card", "ID card: pick up and read", _at(-0.4, 0.08, 0.04), Vector3(0.2, 0.09, 0.28), office.open_card).nodes = [card, card_photo, card_text]

	var index: int = 0
	for stamp: String in STAMP_COLORS:
		var z: float = 0.28 + index * 0.155
		var base: MeshInstance3D = _box(_at(-0.42, z, 0.035), Vector3(0.12, 0.07, 0.11), str(STAMP_COLORS[stamp]))
		var handle: MeshInstance3D = _box(_at(-0.42, z, 0.11), Vector3(0.05, 0.09, 0.05), str(STAMP_COLORS[stamp]))
		var tag: Label3D = _flat(stamp.to_upper(), _at(-0.54, z, 0.002), Color(str(STAMP_COLORS[stamp])).darkened(0.3), 26)
		_target("stamp_" + stamp, "%s stamp (%s)" % [stamp.capitalize(), SettingsManager.binding_label("stamp_" + stamp)],
			_at(-0.42, z, 0.07), Vector3(0.13, 0.16, 0.115), office.select_stamp.bind(stamp)).nodes = [base, handle, tag]
		index += 1

	# Lying on its side on a cloth of its own, clear of the paperwork. The parts
	# overlap so that it reads as one thing.
	var mat: MeshInstance3D = _box(_at(-0.04, 0.8, 0.004), Vector3(0.25, 0.008, 0.32), "#3a2f3f")
	var body: MeshInstance3D = _box(_at(0.0, 0.815, 0.026), Vector3(0.08, 0.036, 0.25), "#4a505c")
	var ridge: MeshInstance3D = _box(_at(0.012, 0.815, 0.049), Vector3(0.034, 0.012, 0.23), "#8a909a")
	var muzzle: MeshInstance3D = _box(_at(0.0, 0.944, 0.028), Vector3(0.042, 0.026, 0.012), "#12161f")
	var grip: MeshInstance3D = _box(_at(-0.075, 0.728, 0.025), Vector3(0.12, 0.034, 0.068), "#6a4430", null, -0.28)
	var guard: MeshInstance3D = _box(_at(-0.078, 0.8, 0.018), Vector3(0.014, 0.022, 0.095), "#4a505c")
	var guard_front: MeshInstance3D = _box(_at(-0.055, 0.842, 0.018), Vector3(0.056, 0.022, 0.014), "#4a505c")
	var trigger: MeshInstance3D = _box(_at(-0.048, 0.79, 0.018), Vector3(0.036, 0.018, 0.012), "#12161f")
	var gun_text: Label3D = _upright("GUN", _at(0.12, 0.8, 0.085))
	_target("gun", "Gun: pick it up, then click the thing (G)", _at(-0.04, 0.8, 0.05), Vector3(0.25, 0.1, 0.32),
		office.select_stamp.bind("gun")).nodes = [mat, body, ridge, muzzle, grip, guard, guard_front, trigger, gun_text]

	var scanner: MeshInstance3D = _box(_at(-0.04, 0.12, 0.03), Vector3(0.28, 0.06, 0.36), "#555b66")
	var glass: MeshInstance3D = _box(_at(-0.04, 0.12, 0.064), Vector3(0.2, 0.008, 0.27), "#35e0c8")
	var scanner_text: Label3D = _flat("SCANNER", _at(-0.21, 0.12, 0.002), UIKit.INK)
	_target("scanner", "ID scanner: scan the card", _at(-0.04, 0.12, 0.05), Vector3(0.3, 0.12, 0.38), office.scan.bind("card")).nodes = [scanner, glass, scanner_text]

	var thumb: MeshInstance3D = _box(_at(0.03, -0.3, 0.03), Vector3(0.19, 0.06, 0.18), "#3f6f68")
	var thumb_pad: MeshInstance3D = _box(_at(0.03, -0.3, 0.064), Vector3(0.1, 0.008, 0.09), "#12161f")
	var thumb_text: Label3D = _flat("THUMB PAD", _at(-0.11, -0.3, 0.014))
	_target("thumb", "Thumb pad", _at(0.03, -0.3, 0.05), Vector3(0.21, 0.12, 0.2), office.scan.bind("thumb")).nodes = [thumb, thumb_pad, thumb_text]

	var pad: MeshInstance3D = _box(_at(0.05, 1.12, 0.02), Vector3(0.22, 0.04, 0.26), "#6a5a86")
	var sheet: MeshInstance3D = _box(_at(0.05, 1.12, 0.043), Vector3(0.15, 0.006, 0.2), "#f4f0e0")
	var sign_text: Label3D = _upright("SIGN", _at(0.18, 1.19, 0.09))
	_target("sign", "Signature pad", _at(0.05, 1.12, 0.04), Vector3(0.24, 0.1, 0.28), office.open_signature).nodes = [pad, sheet, sign_text]

	_box(_at(0.34, -0.3, 0.02), Vector3(0.3, 0.04, 0.4), "#a9784a")
	_box(_at(0.34, -0.36, 0.06), Vector3(0.1, 0.06, 0.1), "#c2554d")
	_box(_at(0.34, -0.22, 0.05), Vector3(0.12, 0.04, 0.09), "#d9c24a")
	_upright("BELONGINGS", _at(0.42, -0.3, 0.12))
	_target("belongings", "Belongings tray", _at(0.34, -0.3, 0.06), Vector3(0.32, 0.14, 0.42), office.open_belongings)

	_box(_at(-0.02, 0.45, 0.055), Vector3(0.14, 0.11, 0.22), "#c2554d")
	_box(_at(-0.095, 0.45, 0.065), Vector3(0.012, 0.06, 0.15), "#12161f")
	_upright("INTERCOM", _at(-0.02, 0.45, 0.155))
	_target("intercom", "Intercom: ask a question", _at(-0.02, 0.45, 0.08), Vector3(0.17, 0.16, 0.24), office.open_intercom)

	_box(_at(0.04, -0.66, 0.025), Vector3(0.3, 0.05, 0.24), "#d9c24a")
	_flat("MANUAL", _at(0.04, -0.66, 0.053))
	_target("manual", "Verification manual", _at(0.04, -0.66, 0.05), Vector3(0.32, 0.1, 0.26), office.open_manual)

	_box(_at(-0.36, -0.74, 0.02), Vector3(0.18, 0.04, 0.18), "#4a4f58")
	var button_cap: MeshInstance3D = _box(_at(-0.36, -0.74, 0.065), Vector3(0.12, 0.05, 0.12), "#d02a20")
	_flat("ON BREAK", _at(-0.5, -0.74, 0.002), UIKit.BAD, 34)
	_target("break", "ON BREAK button (%s)" % SettingsManager.binding_label("desk_break"), _at(-0.36, -0.74, 0.06), Vector3(0.2, 0.14, 0.2), request_break).nodes = [button_cap]

	_break_sign = Label3D.new()
	_break_sign.text = "ON BREAK"
	_break_sign.font_size = 90
	_break_sign.pixel_size = 0.004
	_break_sign.modulate = Color("#ff5a4a")
	_break_sign.outline_size = 20
	_break_sign.position = _at(0.55, 0.2, 0.62)
	_break_sign.rotation.y = -PI / 2
	_break_sign.visible = false
	_break_sign.double_sided = false
	_root.add_child(_break_sign)
	# The same words the right way round from the hall.
	var back: Label3D = _break_sign.duplicate()
	back.visible = true
	back.position = Vector3(0.02, 0, 0)
	back.rotation.y = PI
	_break_sign.add_child(back)
	back.position = Vector3(0, 0, -0.02)

	var booth: MeshInstance3D = _box(_at(0.4, 0.28, 0.02), Vector3(0.08, 0.04, 0.12), "#2b5fb0")
	var booth_text: Label3D = _flat("BOOTH A/B", _at(0.3, 0.28, 0.002), UIKit.INK, 26)
	_target("booth", "Switch between booth A and booth B", _at(0.4, 0.28, 0.05), Vector3(0.14, 0.12, 0.18), _switch_booth).nodes = [booth, booth_text]

	_visitor = Sprite3D.new()
	_visitor.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_visitor.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_visitor.pixel_size = PIXEL
	_visitor.rotation.y = -PI / 2
	_visitor.visible = false
	_root.add_child(_visitor)
	if Graphics.painter != null:
		Graphics.painter.light_desk(_root, _at(0.0, 0.0))


# ---------------------------------------------------------------- monitor

func _build_monitor() -> void:
	var desktop: WinyDesktop = office.desktop
	_frame = Panel.new()
	_frame.add_theme_stylebox_override("panel", UIKit.box(Color("#b8b2a0"), UIKit.INK, 3, 0))
	UIKit.place(_frame, DISPLAY.grow(6))
	_frame.visible = false
	_screen_holder = SubViewportContainer.new()
	_screen_holder.position = Vector2(-3000, DISPLAY.position.y)
	_screen_view = SubViewport.new()
	_screen_view.gui_embed_subwindows = true
	_screen_view.gui_disable_input = true
	_screen_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_screen_view.size_2d_override_stretch = true
	_screen_holder.add_child(_screen_view)
	desktop.get_parent().remove_child(desktop)
	_screen_view.add_child(desktop)
	desktop.theme = get_tree().root.theme
	desktop.position = Vector2.ZERO
	desktop.notified.connect(_toast)
	_layout_screen()
	get_viewport().size_changed.connect(_layout_screen)

	# A chunky CRT on the desk, turned a little toward the chair.
	var monitor: Node3D = Node3D.new()
	monitor.position = _at(0.3, -0.98)
	monitor.rotation.y = 0.45
	_root.add_child(monitor)
	_box(Vector3(0.08, 0.04, 0), Vector3(0.3, 0.08, 0.34), "#a39d8b", monitor)
	_box(Vector3(0.14, 0.34, 0), Vector3(0.36, 0.45, 0.74), "#b8b2a0", monitor)
	_box(Vector3(-0.05, 0.34, 0), Vector3(0.04, 0.47, 0.76), "#c9c3b0", monitor)
	var screen: MeshInstance3D = MeshInstance3D.new()
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.68, 0.365)
	screen.mesh = quad
	_screen_material = _material("#ffffff")
	_screen_material.albedo_texture = _screen_view.get_texture()
	_screen_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	screen.material_override = _screen_material
	screen.position = Vector3(-0.074, 0.36, 0)
	screen.rotation.y = -PI / 2
	monitor.add_child(screen)
	_box(Vector3(-0.07, 0.11, 0.26), Vector3(0.02, 0.04, 0.05), "#2f8f4e", monitor)
	var keyboard: MeshInstance3D = _box(_at(-0.08, -0.86, 0.015), Vector3(0.18, 0.03, 0.46), "#c9c3b0", null, 0.25)
	_box(_at(-0.08, -0.86, 0.033), Vector3(0.13, 0.008, 0.4), "#7d7768", null, 0.25)
	_box(_at(-0.14, -0.54, 0.02), Vector3(0.11, 0.035, 0.07), "#c9c3b0")

	_target("computer", "Computer: use WinyOS (%s)" % SettingsManager.binding_label("desk_computer"), _at(0.3, -0.98, 0.4), Vector3(0.42, 0.42, 0.78), open_computer).nodes = [keyboard]
	_target("power", "Monitor power button", _at(0.3, -0.72, 0.11), Vector3(0.14, 0.1, 0.12), toggle_power)


func toggle_power() -> void:
	monitor_on = not monitor_on
	AudioManager.sfx("click", 0.7)
	_screen_material.albedo_texture = _screen_view.get_texture() if monitor_on else null
	_screen_material.albedo_color = Color.WHITE if monitor_on else Color("#0a0d12")
	if not monitor_on:
		close_computer()


func open_computer() -> void:
	if not seated or computer_open:
		return
	unzoom(true)
	if not monitor_on:
		toggle_power()
	computer_open = true
	_toasts.visible = false
	_frame.visible = true
	_tooltip.visible = false
	_leave_computer.visible = true
	if _widen != null:
		_widen.visible = true
	_screen_view.gui_disable_input = false
	_layout_screen()
	office.papers.close_all()
	AudioManager.sfx("click", 1.1)


func close_computer() -> void:
	if not computer_open:
		return
	computer_open = false
	_toasts.visible = true
	_frame.visible = false
	_leave_computer.visible = false
	if _widen != null:
		_widen.visible = false
	_screen_view.gui_disable_input = true
	_screen_holder.position.x = -3000


func toggle_wide() -> void:
	_roomy = not _roomy
	_widen.text = "Bigger text" if _roomy else "More room"
	_layout_screen()


## WinyOS is laid out small, so it reads big, and drawn with as many pixels as
## the window really has, so it stays sharp at any size.
func _layout_screen() -> void:
	var sharpness: float = clampf(get_viewport().get_screen_transform().get_scale().x, 1.0, 4.0)
	var logical: Vector2i = Vector2i((DISPLAY.size / (1.0 if _roomy else ZOOM)).round())
	_screen_view.size = Vector2i((DISPLAY.size * sharpness).round())
	_screen_view.size_2d_override = logical
	_screen_holder.size = Vector2(_screen_view.size)
	_screen_holder.scale = DISPLAY.size / Vector2(_screen_view.size)
	_screen_holder.position = Vector2(DISPLAY.position.x if computer_open else -3000.0, DISPLAY.position.y)
	office.desktop.size = Vector2(logical)
	if _leave_computer != null:
		_leave_computer.position = Vector2(712, 4)


## Where a point of WinyOS is on the game's screen.
func screen_point(at: Vector2) -> Vector2:
	return DISPLAY.position + at * DISPLAY.size / Vector2(_screen_view.size_2d_override)


# ---------------------------------------------------------------- sitting

func seat_position() -> Vector3:
	return desk + SEAT_OFFSET


func sit() -> void:
	seated = true
	on_break = false
	_break_sign.visible = false
	office.process_mode = Node.PROCESS_MODE_INHERIT
	office.visible = true
	visible = true


func stand() -> void:
	unzoom(true)
	close_computer()
	office.papers.close_all()
	office.select_stamp("")
	seated = false
	hovered = ""
	_tooltip.visible = false
	office.visible = false
	visible = false
	# A paused booth does not count down, listen to keys or move its visitor along.
	office.process_mode = Node.PROCESS_MODE_DISABLED


func can_break() -> String:
	if office.modal != null or office.finished or office.incident != null:
		return "Not while something is waiting for your answer."
	# A shared desk is "busy" once its queue is empty too, with nobody there to finish with.
	if office.busy and not (Net.active and str(office.get("booth_state")) == "done"):
		return "Finish with this visitor first."
	if str(office.get("mode")) == "showdown":
		return "There are no breaks in a showdown."
	return ""


## Closes the booth. The visitor at the window stays exactly as they are.
func request_break() -> void:
	if not seated:
		return
	var problem: String = can_break()
	if not problem.is_empty():
		_toast("Desk", problem)
		return
	_was_busy = office.busy
	office.busy = true
	on_break = true
	_break_sign.visible = true
	AudioManager.sfx("notify", 0.8)
	if Net.active:
		Net.send("desk.break", {"on": true})
	stand()
	stand_requested.emit()


func return_to_work() -> void:
	if not on_break:
		sit()
		return
	# A colleague may have sent someone over while the booth was closed.
	office.busy = str(office.get("booth_state")) != "working" if Net.active else _was_busy
	sit()
	if Net.active:
		Net.send("desk.break", {"on": false})


func _switch_booth() -> void:
	if office.session.booths.size() > 1:
		office.switch_booth(1 - office.session.active)


# ---------------------------------------------------------------- input

func _ray(mouse: Vector2) -> Array:
	var scale: Vector2 = view_size.call() / Vector2(960, 540) if view_size.is_valid() else Vector2.ONE
	return [camera.project_ray_origin(mouse * scale), camera.project_ray_normal(mouse * scale)]


## The id under a screen position: a desk object, "visitor:<region>" or "".
func pick(mouse: Vector2) -> String:
	var ray: Array = _ray(mouse)
	var best: String = ""
	var nearest: float = INF
	for id: String in _order:
		var entry: Dictionary = _targets[id]
		if not entry["enabled"]:
			continue
		var hit: Variant = (entry["box"] as AABB).intersects_ray(ray[0], ray[1])
		if hit != null and (hit as Vector3).distance_to(ray[0]) < nearest:
			nearest = (hit as Vector3).distance_to(ray[0])
			best = id
	if best.is_empty():
		var region: String = _visitor_region(ray[0], ray[1])
		if not region.is_empty():
			best = "visitor:" + region
	return best


func _visitor_region(origin: Vector3, direction: Vector3) -> String:
	if not _visitor.visible or absf(direction.x) < 0.01:
		return ""
	var distance: float = (_visitor.global_position.x - origin.x) / direction.x
	if distance <= 0.0:
		return ""
	var hit: Vector3 = origin + direction * distance
	var pixel: Vector2 = Vector2(24.0 + (hit.z - _visitor.global_position.z) / PIXEL, 32.0 - (hit.y - _visitor.global_position.y) / PIXEL)
	for region: String in VisitorView.REGIONS:
		if _region_rect(region).has_point(pixel):
			return region
	# With the gun out, anywhere on them counts.
	if office.selected_stamp == "gun" and Rect2(0, 0, 48, 64).has_point(pixel):
		return "body"
	return ""


## Matches VisitorView's hotspots, including shorter visitors.
func _region_rect(region: String) -> Rect2:
	var rect: Rect2 = VisitorView.REGIONS[region][0]
	var visitor: Encounter = office.visitor_view.visitor
	var height: float = float(visitor.look.get("height", 1.0)) if visitor != null else 1.0
	if height >= 0.99:
		return rect
	var w: float = 48.0 * (0.45 + height * 0.55)
	var h: float = 64.0 * height
	var at: Vector2 = Vector2((48.0 - w) / 2 + rect.position.x * w / 48.0, 64.0 - h + rect.position.y * h / 64.0)
	return Rect2(at, rect.size * Vector2(w / 48.0, h / 64.0))


func label_of(id: String) -> String:
	if id.begins_with("visitor:"):
		return VisitorView.REGIONS[id.trim_prefix("visitor:")][1]
	return str(_targets[id]["label"]) if _targets.has(id) else ""


func use(id: String) -> void:
	if not seated or computer_open or office.modal != null:
		return
	if id.begins_with("visitor:"):
		AudioManager.sfx("click", 1.3)
		office.inspect(id.trim_prefix("visitor:"))
	elif _targets.has(id) and _targets[id]["enabled"]:
		AudioManager.sfx("click")
		var scanning: bool = (id == "scanner" or id == "thumb") and not office.busy and office.session.current() != null
		(_targets[id]["action"] as Callable).call()
		# The reading appears on the monitor, so look at it, as on the flat desk.
		if scanning:
			open_computer()


## Keyboard route around the desk and the visitor.
func cycle(step: int = 1) -> void:
	var list: Array[String] = []
	for id: String in _order:
		if _targets[id]["enabled"]:
			list.append(id)
	if _visitor.visible:
		for region: String in VisitorView.REGIONS:
			list.append("visitor:" + region)
	if list.is_empty():
		return
	hovered = list[posmod(list.find(hovered) + step, list.size())]
	var at: Vector3 = (_targets[hovered]["box"] as AABB).get_center() if _targets.has(hovered) else _visitor.global_position
	var scale: Vector2 = view_size.call() / Vector2(960, 540) if view_size.is_valid() else Vector2.ONE
	_show_tooltip(camera.unproject_position(at) / scale)


func _show_tooltip(at: Vector2) -> void:
	_tooltip.visible = not hovered.is_empty()
	if not _tooltip.visible:
		return
	_tooltip.text = label_of(hovered)
	_tooltip.reset_size()
	_tooltip.position = (at + Vector2(14, -28)).clamp(Vector2(4, 32), Vector2(956 - _tooltip.size.x, 516))


func _input(event: InputEvent) -> void:
	if not seated:
		return
	if not zoomed.is_empty() and event.is_action_pressed("pause"):
		unzoom()
		get_viewport().set_input_as_handled()
		return
	if computer_open and event.is_action_pressed("pause"):
		close_computer()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not seated or computer_open or office.modal != null or office.hunt != null:
		return
	if not zoomed.is_empty() and _zoom_input(event):
		return
	if event is InputEventMouseMotion:
		hovered = pick((event as InputEventMouseMotion).position)
		_show_tooltip((event as InputEventMouseMotion).position)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var id: String = pick((event as InputEventMouseButton).position)
		if not id.is_empty():
			use(id)
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("directory"):
		cycle(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact") and not hovered.is_empty():
		use(hovered)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("desk_computer"):
		open_computer()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("desk_break"):
		request_break()
		get_viewport().set_input_as_handled()


func _toast(title: String, message: String) -> void:
	if computer_open:
		return
	var panel: PanelContainer = UIKit.panel(Color(0.06, 0.09, 0.18, 0.92), Color("#ffe27a"), 6)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label: Label = UIKit.label("%s\n%s" % [title, message], 12, Color.WHITE, true)
	label.custom_minimum_size.x = 246
	panel.add_child(label)
	_toasts.add_child(panel)
	while _toasts.get_child_count() > 3:
		_toasts.get_child(0).free()
	var tween: Tween = panel.create_tween()
	tween.tween_interval(6.0)
	tween.tween_property(panel, "modulate:a", 0.0, 0.5)
	tween.tween_callback(panel.queue_free)


# ---------------------------------------------------------------- looking closer

## Leans in on one part of the visitor, with what you notice written underneath.
func zoom_on(region: String, text: String) -> void:
	if not _visitor.visible:
		return
	if _zoom_from.is_empty():
		_zoom_from = [camera.transform, camera.fov]
	zoomed = region
	_zoom_uid = office.visitor_view.visitor.uid
	var rect: Rect2 = _zoom_rect(region)
	var point: Vector3 = _pixel_point(rect.get_center())
	var away: float = camera.global_position.distance_to(point)
	# Leave the feature some face around it, and keep the caption off it.
	var height: float = maxf(rect.size.y, rect.size.x * 0.56) * PIXEL * (1.25 if region == "body" else 2.6)
	var lens: float = clampf(rad_to_deg(2.0 * atan(height * 0.5 / away)), 12.0, 46.0)
	# Aim a little low so the feature sits above the caption.
	var aim: Vector3 = point + Vector3(0, -height * 0.12, 0)
	var target: Transform3D = Transform3D(Basis.looking_at(aim - camera.global_position, Vector3.UP), camera.global_position)
	if _zoom_tween != null:
		_zoom_tween.kill()
	_zoom_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_zoom_tween.tween_property(camera, "global_transform", target, 0.3)
	_zoom_tween.tween_property(camera, "fov", lens, 0.3)
	_lens.fade(true)
	_caption_title.text = "Height" if region == "body" else str(VisitorView.REGIONS[region][1]).trim_prefix("Inspect ").capitalize()
	_caption_text.text = text
	_caption.visible = true
	_caption.reset_size()
	_tooltip.visible = false
	hovered = ""


func unzoom(instant: bool = false) -> void:
	if _zoom_from.is_empty():
		return
	zoomed = ""
	_caption.visible = false
	_lens.fade(false)
	if _zoom_tween != null:
		_zoom_tween.kill()
	if instant:
		camera.transform = _zoom_from[0]
		camera.fov = _zoom_from[1]
		_zoom_from = []
		return
	_zoom_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_zoom_tween.tween_property(camera, "transform", _zoom_from[0], 0.22)
	_zoom_tween.tween_property(camera, "fov", _zoom_from[1], 0.22)
	_zoom_tween.chain().tween_callback(func() -> void: _zoom_from = [])


## Height is judged from the whole visitor, everything else from its own patch.
func _zoom_rect(region: String) -> Rect2:
	return Rect2(0, 0, 48, 64) if region == "body" else _region_rect(region)


func _pixel_point(pixel: Vector2) -> Vector3:
	return _visitor.global_position + Vector3(0, (32.0 - pixel.y) * PIXEL, (pixel.x - 24.0) * PIXEL)


## While leaning in, only the face answers. True if the event is used up.
func _zoom_input(event: InputEvent) -> bool:
	var region: String = ""
	if event is InputEventMouseMotion:
		var ray: Array = _ray((event as InputEventMouseMotion).position)
		region = _visitor_region(ray[0], ray[1])
		hovered = "" if region.is_empty() or region == zoomed else "visitor:" + region
		_show_tooltip((event as InputEventMouseMotion).position)
		return true
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			var ray: Array = _ray((event as InputEventMouseButton).position)
			region = _visitor_region(ray[0], ray[1])
		if region.is_empty() or region == zoomed:
			unzoom()
		else:
			use("visitor:" + region)
	elif event.is_action_pressed("directory"):
		var regions: Array = VisitorView.REGIONS.keys()
		use("visitor:" + str(regions[posmod(regions.find(zoomed) + 1, regions.size())]))
	elif event.is_action_pressed("interact"):
		unzoom()
	else:
		return false
	get_viewport().set_input_as_handled()
	return true


func _watch_zoom() -> void:
	if zoomed.is_empty():
		return
	var visitor: Encounter = office.visitor_view.visitor
	# Anything else to deal with, or a stamp in hand, sits you back.
	if not seated or computer_open or office.busy or office.modal != null or office.hunt != null \
			or not office.selected_stamp.is_empty() or visitor == null or visitor.uid != _zoom_uid:
		unzoom()


## Where something is on screen, for the corner marks.
func _screen_rect(id: String) -> Rect2:
	var points: Array[Vector3] = []
	if id.begins_with("visitor:") and _visitor.visible:
		var region: String = id.trim_prefix("visitor:")
		var rect: Rect2 = _region_rect(region)
		# Judging height while leaning in frames all of them that the desk shows.
		if region == zoomed and region == "body":
			rect = Rect2(8, 0, 32, 44)
		for corner: Vector2 in [rect.position, rect.end, Vector2(rect.end.x, rect.position.y), Vector2(rect.position.x, rect.end.y)]:
			points.append(_pixel_point(corner))
	elif _targets.has(id):
		var box: AABB = _targets[id]["box"]
		for i: int in 8:
			points.append(box.get_endpoint(i))
	if points.is_empty() or not view_size.is_valid():
		return Rect2()
	var scale: Vector2 = view_size.call() / Vector2(960, 540)
	var out: Rect2 = Rect2(camera.unproject_position(points[0]) / scale, Vector2.ZERO)
	for point: Vector3 in points:
		out = out.expand(camera.unproject_position(point) / scale)
	return out


# ---------------------------------------------------------------- mirroring the office

func _process(delta: float) -> void:
	if office == null or not is_instance_valid(office):
		return
	_mirror_visitor()
	_watch_zoom()
	_lens.mark(Rect2() if computer_open or not seated or office.modal != null or office.hunt != null else _screen_rect(hovered if zoomed.is_empty() else "visitor:" + zoomed))
	_mirror_desk()
	_watch_office()
	_phantom_break(delta)


func _mirror_visitor() -> void:
	var view: VisitorView = office.visitor_view
	_visitor.visible = view.visitor != null and view._portrait.visible
	if _visitor.visible:
		_visitor.texture = view._portrait.texture
		# The flat window slides the portrait sideways; here that is a walk from the door.
		var shift: float = view._portrait.position.x - VisitorView.HOME.x
		var bob: float = (view._portrait.position.y - VisitorView.HOME.y) * 0.008
		var at: Vector3 = desk + Vector3(STAND_X, 64.0 * PIXEL * 0.5 - bob, 0)
		var animation: String = str(view._animator.current_animation)
		if animation == "enter":
			at.x = lerpf(desk.x + DOOR_X, desk.x + STAND_X, clampf(1.0 + shift / 330.0, 0.0, 1.0))
		elif animation == "leave_out":
			at.x = lerpf(desk.x + STAND_X, desk.x + DOOR_X, clampf(absf(shift) / 364.0, 0.0, 1.0))
		elif animation == "leave_in":
			# Admitted: they walk past the desk and into the building.
			at.z += shift / 364.0 * 6.0
		else:
			at.z += shift * 0.004
		_visitor.global_position = at
	_bubble.visible = view.visitor != null and view._bubble.visible and seated and not computer_open and zoomed.is_empty()
	if view.visitor != null:
		_speech.text = view._speech.text
		_speech.visible_characters = view._speech.visible_characters
		_patience.max_value = view.visitor.patience
		_patience.value = view.visitor.time_left


func _mirror_desk() -> void:
	var visitor: Encounter = office.visitor_view.visitor
	_set_enabled("card", office._card_button.visible)
	_set_enabled("thumb", office._day.features.has("thumb"))
	_set_enabled("sign", office._day.features.has("signature"))
	_set_enabled("intercom", office._day.features.has("questions"), false)
	for stamp: String in STAMP_COLORS:
		_set_enabled("stamp_" + stamp, office.stamp_allowed(stamp))
		var raised: float = 0.08 if office.selected_stamp == stamp else 0.0
		var nodes: Array = _targets["stamp_" + stamp]["nodes"]
		(nodes[0] as Node3D).position.y = desk.y + 0.925 + raised
		(nodes[1] as Node3D).position.y = desk.y + 1.0 + raised
	_set_enabled("gun", office.stamp_allowed("gun") and not office.busy)
	var held: float = 0.1 if office.selected_stamp == "gun" else 0.0
	(_targets["gun"]["nodes"][1] as Node3D).position.y = desk.y + 0.96 + held
	(_targets["gun"]["nodes"][2] as Node3D).position.y = desk.y + 0.992 + held
	_set_enabled("booth", office.session.day_def.two_booths)
	_mark.text = office._form_mark.text
	_mark.modulate = office._form_mark.get_theme_color("font_color")
	_mark.visible = visitor != null
	# A broken update makes the real desk fidget just like the flat one.
	var broken: bool = office.session.ui_broken
	_root.position = Vector3(0, 0, sin(Time.get_ticks_msec() * 0.004) * 0.02) if broken else Vector3.ZERO


func _set_enabled(id: String, value: bool, hide_nodes: bool = true) -> void:
	_targets[id]["enabled"] = value
	if hide_nodes:
		for node: Node3D in _targets[id]["nodes"]:
			node.visible = value


func _watch_office() -> void:
	if office.hunt != null:
		close_computer()
		return
	# Anything that wants an answer brings a wandering employee back to the desk.
	if not seated and not shift_over and (office.modal != null or office.incident != null or (office.report_panel != null and Net.active)):
		attention_needed.emit()
	if computer_open and office.modal != null:
		close_computer()
	var report: Control = office.report_panel
	if report != null and not _report_handled:
		_report_handled = true
		close_computer()
		_adapt_report(report)


## The daily report gains a way to leave on foot.
func _adapt_report(report: Control) -> void:
	var next: Button = report.find_child("NextDay", true, false) as Button
	if next == null or Net.active or next.text != "Next Day":
		return
	next.text = "Quick End Shift"
	var walk: Button = UIKit.button("Stand up and clock out", func() -> void:
		shift_over = true
		stand()
		clock_out_requested.emit(), Vector2(200, 32))
	walk.name = "WalkOut"
	next.get_parent().add_child(walk)
	next.get_parent().move_child(walk, next.get_index())
	walk.grab_focus.call_deferred()


## Day 15: the button presses itself. Nothing actually closes.
func _phantom_break(delta: float) -> void:
	if office._day.day != 15 or on_break or not seated:
		return
	if _phantom_left > 0.0:
		_phantom_left -= delta
		if _phantom_left <= 0.0:
			_break_sign.visible = false
		return
	_phantom -= delta
	if _phantom <= 0.0:
		_phantom = randf_range(35.0, 70.0)
		_phantom_left = 2.5
		_break_sign.visible = true
		AudioManager.sfx("notify", 0.5)
		_toast("Desk", "ON BREAK\nYou did not press that.")


## Removes the 3D desk when the shift is over.
func dispose() -> void:
	unzoom(true)
	close_computer()
	if _root != null and is_instance_valid(_root):
		_root.queue_free()
