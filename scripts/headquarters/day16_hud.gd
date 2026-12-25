class_name Day16Hud
extends Control
## Everything drawn over the first-person view on the last shift.

signal retry_requested
signal surrender_requested
signal menu_requested

var health_bar: ProgressBar
var stamina_bar: ProgressBar
var health_label: Label
var ammo_label: Label
var boss_box: VBoxContainer
var boss_name: Label
var boss_bar: ProgressBar
var prompt: Label
var message_label: Label
var objective: Label
var identity: Label
var warning: Label
var title: Label
var crosshair: Label
var weapon: TextureRect
var minimap: HQMinimap
var glitch: GlitchOverlay
var flash: ColorRect
var death: Control
var popup: PanelContainer
var bare: bool = false

var _status: Control
var _message_time: float = 0.0
var _warning_time: float = 0.0
var _popup_time: float = 0.0
var _swing_time: float = 0.0
var _title_tween: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	glitch = GlitchOverlay.new()
	glitch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(glitch)

	weapon = UIKit.picture(load("res://assets/sprites/view_stamp.png"), Vector2(230, 230))
	UIKit.place(weapon, Rect2(580, 330, 230, 230))
	add_child(weapon)

	flash = ColorRect.new()
	flash.color = Color(0.9, 0.1, 0.15, 0.0)
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash)

	crosshair = _text("+", 20, Color.WHITE, Rect2(470, 255, 20, 28))

	_status = Control.new()
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_status)
	health_label = _text("HEALTH 100", 13, Color.WHITE, Rect2(16, 458, 200, 18), HORIZONTAL_ALIGNMENT_LEFT, _status)
	health_bar = _bar(Rect2(16, 478, 220, 16), Color("#4cc26a"), _status)
	_text("STAMINA", 11, Color.WHITE, Rect2(16, 497, 100, 14), HORIZONTAL_ALIGNMENT_LEFT, _status)
	stamina_bar = _bar(Rect2(16, 514, 180, 10), Color("#e8c14a"), _status)
	ammo_label = _text("", 15, Color.WHITE, Rect2(730, 505, 214, 22), HORIZONTAL_ALIGNMENT_RIGHT, _status)
	objective = _text("", 13, Color(1, 1, 0.8), Rect2(14, 10, 260, 60), HORIZONTAL_ALIGNMENT_LEFT, _status)
	objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	identity = _text("IDENTITY: WINY", 12, Color(0.75, 1.0, 0.85), Rect2(680, 114, 266, 18), HORIZONTAL_ALIGNMENT_RIGHT, _status)
	minimap = HQMinimap.new()
	minimap.position = Vector2(818, 10)
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status.add_child(minimap)

	boss_box = UIKit.vbox(2)
	UIKit.place(boss_box, Rect2(290, 8, 380, 44))
	boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(boss_box)
	boss_name = UIKit.label("RINY", 16, Color.WHITE)
	boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_outline(boss_name)
	boss_box.add_child(boss_name)
	boss_bar = _bar(Rect2(0, 0, 380, 18), Color("#d8344f"), boss_box)
	boss_bar.custom_minimum_size = Vector2(380, 18)
	boss_box.visible = false

	warning = _text("", 22, Color("#ffd23a"), Rect2(180, 168, 600, 32))
	prompt = _text("", 15, Color.WHITE, Rect2(180, 322, 600, 24))
	message_label = _text("", 14, Color(0.85, 1.0, 1.0), Rect2(180, 350, 600, 60))
	message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title = _text("", 40, Color.WHITE, Rect2(40, 110, 880, 60))
	title.modulate.a = 0.0

	popup = UIKit.panel(UIKit.CHROME, UIKit.INK, 8)
	popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	popup.custom_minimum_size = Vector2(230, 0)
	var words: Label = UIKit.label("", 12, UIKit.INK, true)
	popup.add_child(words)
	popup.visible = false
	add_child(popup)


func _text(text: String, size_px: int, colour: Color, rect: Rect2, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER, parent: Control = null) -> Label:
	var node: Label = UIKit.label(text, size_px, colour)
	node.horizontal_alignment = align
	_outline(node)
	UIKit.place(node, rect)
	(self if parent == null else parent).add_child(node)
	return node


func _outline(node: Label) -> void:
	node.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	node.add_theme_constant_override("outline_size", 5)


func _bar(rect: Rect2, colour: Color, parent: Control) -> ProgressBar:
	var bar: ProgressBar = ProgressBar.new()
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_theme_stylebox_override("background", UIKit.box(Color(0.05, 0.05, 0.08, 0.85), Color.WHITE, 1, 0))
	bar.add_theme_stylebox_override("fill", UIKit.box(colour, Color(0, 0, 0, 0), 0, 0))
	UIKit.place(bar, rect)
	parent.add_child(bar)
	return bar


func set_bare(value: bool) -> void:
	bare = value
	_status.visible = not value


func _process(delta: float) -> void:
	_message_time -= delta
	if _message_time <= 0.0:
		message_label.text = ""
	_warning_time -= delta
	if _warning_time <= 0.0:
		warning.text = ""
	_popup_time -= delta
	if _popup_time <= 0.0:
		popup.visible = false
	flash.color.a = move_toward(flash.color.a, 0.0, delta * 1.4)
	_swing_time = maxf(0.0, _swing_time - delta)
	weapon.position.y = 330.0 + sin(_swing_time / 0.25 * PI) * 55.0 if _swing_time > 0.0 else 330.0


func update_player(player: FpsPlayer) -> void:
	health_bar.max_value = player.max_health
	health_bar.value = player.health
	var extra: String = ""
	if player.shield_time > 0.0:
		extra += "  SHIELD %d" % ceili(player.shield_time)
	if player.overclock_time > 0.0:
		extra += "  OVERCLOCK %d" % ceili(player.overclock_time)
	health_label.text = "HEALTH %d%s" % [ceili(player.health), extra]
	stamina_bar.value = player.stamina
	ammo_label.text = ("STAPLES " + ("∞" if player.infinite_ammo else "%d / %d" % [player.ammo, player.max_ammo])) if player.has_stapler else "STAMP ONLY"
	if _swing_time <= 0.0:
		set_weapon("clipboard" if player.blocking else ("stapler" if player.has_stapler else "stamp"))


func set_weapon(kind: String) -> void:
	var path: String = "res://assets/sprites/view_%s.png" % kind
	if weapon.texture == null or weapon.texture.resource_path != path:
		weapon.texture = load(path)


func swing(kind: String) -> void:
	set_weapon(kind)
	_swing_time = 0.25


func update_boss(boss: RinyBoss) -> void:
	boss_bar.max_value = boss.max_health
	boss_bar.value = boss.health
	var note: String = ""
	if boss.phase == 3 and boss.terminals_restored < 3:
		note = "  -  PROTECTED (%d/3 terminals)" % boss.terminals_restored
	boss_name.text = boss.display_name() + note


func message(text: String, seconds: float = 4.0) -> void:
	message_label.text = text
	_message_time = seconds


func warn(text: String, seconds: float) -> void:
	warning.text = text
	_warning_time = seconds


func title_card(text: String, seconds: float = 2.4) -> void:
	title.text = text
	if _title_tween != null:
		_title_tween.kill()
	_title_tween = create_tween()
	_title_tween.tween_property(title, "modulate:a", 1.0, 0.25)
	_title_tween.tween_interval(seconds)
	_title_tween.tween_property(title, "modulate:a", 0.0, 0.6)


func hurt_flash() -> void:
	flash.color.a = 0.12 if SettingsManager.flag("reduced_flashing") else 0.38


func fake_popup(text: String) -> void:
	(popup.get_child(0) as Label).text = text
	popup.position = [Vector2(20, 90), Vector2(710, 180), Vector2(20, 300), Vector2(710, 330)][randi() % 4]
	popup.visible = true
	_popup_time = 2.6
	AudioManager.sfx("popup", 1.0, -6.0)


func show_death(can_surrender: bool) -> void:
	death = Control.new()
	death.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	death.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(death)
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0.08, 0.0, 0.02, 0.88)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	death.add_child(shade)
	var column: VBoxContainer = UIKit.vbox(12)
	UIKit.place(column, Rect2(330, 150, 300, 260))
	death.add_child(column)
	var heading: Label = UIKit.label("IDENTITY LOST", 30, Color("#ff7a8a"))
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(heading)
	var body: Label = UIKit.label("Riny is now wearing your lanyard. This is recoverable.", 13, Color.WHITE, true)
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(body)
	var retry: Button = UIKit.button("Retry from checkpoint", func() -> void: retry_requested.emit(), Vector2(300, 34))
	retry.name = "Retry"
	column.add_child(retry)
	if can_surrender:
		var give_up: Button = UIKit.button("Let Riny have the job", func() -> void: surrender_requested.emit(), Vector2(300, 34))
		give_up.name = "Surrender"
		column.add_child(give_up)
	var menu: Button = UIKit.button("Main Menu", func() -> void: menu_requested.emit(), Vector2(300, 34))
	menu.name = "DeathMenu"
	column.add_child(menu)
	UIKit.focus(retry)
