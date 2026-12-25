extends DesktopApp
## Live feeds rendered from the real headquarters, which is bigger than the job suggests.

var camera_index: int = 0
var subject: String = ""

var _viewport: SubViewport
var _map: HeadquartersMap
var _camera: Camera3D
var _sprite: Sprite3D
var _caption: Label
var _flag: Button
var _static: Control
var _offline: bool = false
var _noise_time: float = 0.0
var _points: Array[Dictionary] = []
var _sight_timer: float = 0.0


func _build() -> void:
	var holder: SubViewportContainer = SubViewportContainer.new()
	holder.stretch = true
	holder.stretch_shrink = 1 if GameManager.has_upgrade("better_cameras") else 2
	holder.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	holder.custom_minimum_size = Vector2(320, 200)
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	holder.add_child(_viewport)
	_map = HeadquartersMap.new()
	_map.camera_feed = true
	_viewport.add_child(_map)
	_map.build()
	_camera = Camera3D.new()
	_camera.fov = 72.0
	_viewport.add_child(_camera)
	_camera.make_current()
	_sprite = Sprite3D.new()
	_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_sprite.pixel_size = 0.03
	_viewport.add_child(_sprite)
	_static = Control.new()
	_static.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_static.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_static.draw.connect(_draw_static)
	holder.add_child(_static)
	_points = _map.camera_points()
	var row: HFlowContainer = HFlowContainer.new()
	add_child(row)
	for i: int in _points.size():
		var button: Button = UIKit.button("CAM %d" % (i + 1), show_camera.bind(i), Vector2(52, 20), 11)
		button.name = "Cam%d" % (i + 1)
		row.add_child(button)
	_flag = UIKit.button("FLAG ANOMALY", flag_anomaly, Vector2(100, 20), 11)
	_flag.name = "Flag"
	row.add_child(_flag)
	_caption = text("", 11)
	add_child(_caption)
	show_camera(0)


func show_camera(index: int) -> void:
	camera_index = index
	var point: Dictionary = _points[index]
	_camera.position = point["position"]
	_camera.look_at_from_position(point["position"], point["target"])
	var day: int = session().day_def.day if session() != null else 1
	_offline = day >= 14 and (index + day) % 3 == 0
	subject = Story.camera_subject(day, index)
	if GameManager.story_flag("other_you") == 1 and index == 0:
		subject = "you"
	_sprite.visible = not subject.is_empty() and not _offline
	if _sprite.visible:
		var look: Dictionary = Catalog.character("riny").look
		if subject == "you":
			look = {"hair_style": "flat", "hair": "#222222", "jacket": "#555555", "tie": "#999999", "eyes": "tired"}
		elif subject == "staff":
			look = Catalog.character("tiny").look
		_sprite.texture = PortraitPainter.texture(look)
		_sprite.position = (point["target"] as Vector3) * Vector3(1, 0, 1) + Vector3(0, 0.96, 0)
	var status: String = "NO SIGNAL" if _offline else "LIVE"
	_caption.text = "CAM %d - %s - %s" % [index + 1, point["name"], status]
	if GameManager.has_upgrade("better_cameras") and _sprite.visible:
		_caption.text += "   [ MOTION DETECTED ]"
	_static.queue_redraw()
	if session() != null:
		session().note_check("cameras")
	# Networked cameras share what they see with the whole department.
	if Net.active and subject == "riny" and _sprite.visible and GameManager.has_upgrade("multi_cameras"):
		Net.send("board.add", {"kind": "camera", "text": "CAM %d (%s): a tie where no tie should be, day %d." % [index + 1, point["name"], day]})


func flag_anomaly() -> void:
	if not _sprite.visible:
		desktop.notify("Security", "Nothing unusual on this feed. Security is disappointed.")
		return
	if subject == "riny":
		if GameManager.add_discovery("camera_glimpse"):
			desktop.notify("Security", "Anomaly logged: a tie where no tie should be.")
		else:
			desktop.notify("Security", "Logged again. He waved.")
	elif subject == "you":
		GameManager.set_story_flag("other_you", 2)
		desktop.notify("Security", "Flagged. The person in the feed flagged you back.")
	else:
		desktop.notify("Security", "That is Tiny. Tiny is allowed to stand there.")


func _process(delta: float) -> void:
	_noise_time -= delta
	if _noise_time <= 0.0:
		_noise_time = 0.5 if SettingsManager.flag("reduced_flashing") else 0.12
		_static.queue_redraw()


func _draw_static() -> void:
	var area: Vector2 = _static.size
	if _offline:
		_static.draw_rect(Rect2(Vector2.ZERO, area), Color(0.06, 0.06, 0.08))
	var grain: int = 260 if _offline else (30 if GameManager.has_upgrade("better_cameras") else 110)
	for i: int in grain:
		var shade: float = randf()
		_static.draw_rect(Rect2(randf() * area.x, randf() * area.y, 3, 2), Color(shade, shade, shade, 0.35))
	for y: int in range(0, int(area.y), 4):
		_static.draw_rect(Rect2(0, y, area.x, 1), Color(0, 0, 0, 0.18))
	var font: Font = get_theme_default_font()
	_static.draw_string(font, Vector2(6, 14), "REC ●", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 0.3, 0.3))
	if _offline:
		_static.draw_string(font, area * 0.5 - Vector2(40, 0), "NO SIGNAL", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
