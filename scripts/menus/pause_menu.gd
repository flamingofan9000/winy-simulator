class_name PauseMenu
extends Control
## Pauses the tree and offers resume, save, settings and quit.

signal resumed
signal save_requested
signal quit_requested

var status: Label
var _menu: PanelContainer
var _settings: SettingsPanel


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0, 0, 0, 0.6)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	_menu = UIKit.panel(UIKit.CHROME, UIKit.INK, 16)
	_menu.position = Vector2(360, 150)
	_menu.custom_minimum_size = Vector2(240, 0)
	add_child(_menu)
	var column: VBoxContainer = UIKit.vbox(8)
	_menu.add_child(column)
	column.add_child(UIKit.label("PAUSED" if not Net.active else "MENU (shift continues)", 20 if not Net.active else 15, UIKit.BLUE))
	var resume: Button = UIKit.button("Resume", close, Vector2(208, 30))
	resume.name = "Resume"
	column.add_child(resume)
	var save: Button = UIKit.button("Save Game", func() -> void: save_requested.emit(), Vector2(208, 30))
	save.name = "Save"
	column.add_child(save)
	var settings: Button = UIKit.button("Settings", open_settings, Vector2(208, 30))
	settings.name = "Settings"
	column.add_child(settings)
	var quit: Button = UIKit.button("Main Menu", func() -> void:
		get_tree().paused = false
		quit_requested.emit(), Vector2(208, 30))
	quit.name = "Quit"
	column.add_child(quit)
	status = UIKit.label("", 12, UIKit.GOOD, true)
	column.add_child(status)
	visible = false


func open() -> void:
	status.text = ""
	visible = true
	move_to_front()
	_menu.visible = true
	get_tree().paused = not Net.active
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	(_menu.get_child(0).get_child(1) as Button).grab_focus()


func open_settings() -> void:
	_menu.visible = false
	_settings = SettingsPanel.new()
	_settings.position = Vector2(200, 50)
	add_child(_settings)
	_settings.closed.connect(close_settings)


func close_settings() -> void:
	if _settings != null:
		SaveManager.save_game()
		_settings.queue_free()
		_settings = null
	_menu.visible = true


func close() -> void:
	close_settings()
	visible = false
	get_tree().paused = false
	resumed.emit()


func _input(event: InputEvent) -> void:
	if not visible or not event.is_action_pressed("pause"):
		return
	if _settings != null:
		if _settings.waiting_action.is_empty():
			close_settings()
			get_viewport().set_input_as_handled()
		return
	get_viewport().set_input_as_handled()
	close()
