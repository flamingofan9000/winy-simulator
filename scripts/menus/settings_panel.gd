class_name SettingsPanel
extends PanelContainer
## Game, video, audio and control options. Used from the menu and the pause screen.

signal closed

var tabs: TabContainer
var waiting_action: String = ""
var _key_buttons: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_theme_stylebox_override("panel", UIKit.box(UIKit.PAPER, UIKit.INK, 2, 10))
	custom_minimum_size = Vector2(560, 440)
	var column: VBoxContainer = UIKit.vbox(6)
	add_child(column)
	column.add_child(UIKit.label("SETTINGS", 18, UIKit.BLUE))
	tabs = TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_theme_color_override("font_selected_color", UIKit.INK)
	tabs.add_theme_color_override("font_unselected_color", Color(0.35, 0.35, 0.4))
	tabs.add_theme_color_override("font_hovered_color", UIKit.BLUE)
	tabs.add_theme_stylebox_override("tab_selected", UIKit.box(UIKit.CHROME, UIKit.INK, 1, 5))
	tabs.add_theme_stylebox_override("tab_unselected", UIKit.box(UIKit.CHROME.darkened(0.2), UIKit.INK, 1, 5))
	tabs.add_theme_stylebox_override("tab_hovered", UIKit.box(UIKit.CHROME.lightened(0.1), UIKit.INK, 1, 5))
	tabs.add_theme_stylebox_override("panel", UIKit.box(UIKit.PAPER, UIKit.INK, 1, 8))
	column.add_child(tabs)
	_game_tab(_tab("Game"))
	_video_tab(_tab("Video"))
	_audio_tab(_tab("Audio"))
	_controls_tab(_tab("Controls"))
	var close: Button = UIKit.button("Close", func() -> void: closed.emit(), Vector2(120, 28))
	close.name = "Close"
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	column.add_child(close)
	close.grab_focus.call_deferred()


func _tab(title: String) -> VBoxContainer:
	var area: Array = UIKit.scroll_column(5)
	(area[0] as ScrollContainer).name = title
	(area[0] as ScrollContainer).follow_focus = true
	tabs.add_child(area[0])
	return area[1]


func _row(parent: VBoxContainer, title: String, control: Control) -> void:
	var row: HBoxContainer = UIKit.hbox(8)
	var label: Label = UIKit.label(title, 12)
	label.custom_minimum_size.x = 210
	row.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	parent.add_child(row)


func _toggle(parent: VBoxContainer, title: String, key: String) -> void:
	var box: CheckButton = CheckButton.new()
	box.name = key
	box.button_pressed = SettingsManager.flag(key)
	box.toggled.connect(func(on: bool) -> void:
		AudioManager.sfx("click")
		SettingsManager.set_value(key, on))
	_row(parent, title, box)


func _slider(parent: VBoxContainer, title: String, key: String, low: float, high: float, step: float, percent: bool = false) -> void:
	var holder: HBoxContainer = UIKit.hbox(6)
	var slider: HSlider = HSlider.new()
	slider.name = key
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.value = SettingsManager.number(key)
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var readout: Label = UIKit.label("", 12)
	readout.custom_minimum_size.x = 44
	var show_value: Callable = func(value: float) -> void:
		readout.text = "%d%%" % roundi(value * 100.0) if percent else str(snappedf(value, step))
	show_value.call(slider.value)
	slider.value_changed.connect(func(value: float) -> void:
		show_value.call(value)
		SettingsManager.set_value(key, value, false))
	slider.drag_ended.connect(func(_changed: bool) -> void: SaveManager.save_game())
	slider.focus_exited.connect(func() -> void: SaveManager.save_game())
	holder.add_child(slider)
	holder.add_child(readout)
	_row(parent, title, holder)


func _option(parent: VBoxContainer, title: String, key: String, labels: Array, values: Array, current: Variant, apply: Callable = Callable()) -> void:
	var option: OptionButton = OptionButton.new()
	option.name = key
	for label: String in labels:
		option.add_item(label)
	option.select(maxi(0, values.find(current)))
	option.item_selected.connect(func(index: int) -> void:
		AudioManager.sfx("click")
		if apply.is_valid():
			apply.call(values[index])
		else:
			SettingsManager.set_value(key, values[index]))
	_row(parent, title, option)


func _game_tab(parent: VBoxContainer) -> void:
	_option(parent, "Difficulty", "difficulty", SettingsManager.DIFFICULTY_NAMES, [0, 1, 2], GameManager.difficulty(),
		func(level: int) -> void: GameManager.set_difficulty(level))
	_slider(parent, "Text speed", "text_speed", 0.5, 3.0, 0.25)
	_slider(parent, "UI text scale", "ui_scale", 0.8, 1.3, 0.05, true)
	_toggle(parent, "Subtitles", "subtitles")
	_toggle(parent, "Color-independent clues", "color_independent")
	_toggle(parent, "Reduced flashing", "reduced_flashing")
	_toggle(parent, "Reduced screen shake", "reduced_shake")
	_option(parent, "Presentation", "presentation", ["Ask at launch", "Classic (2D office)", "Immersive (first-person)"],
		["ask", "classic", "immersive"], str(SettingsManager.value("presentation")))


func _video_tab(parent: VBoxContainer) -> void:
	_option(parent, "Display mode", "display_mode", ["Windowed", "Maximized", "Borderless fullscreen", "Fullscreen"],
		SettingsManager.DISPLAY_MODES, str(SettingsManager.value("display_mode")))
	if Graphics.supported():
		_graphics_row(parent)
	_toggle(parent, "Vertical sync", "vsync")
	_option(parent, "Frame rate limit", "max_fps", ["Unlimited", "30", "60", "120"], [0, 30, 60, 120], int(SettingsManager.value("max_fps")))
	_option(parent, "3D resolution", "render_shrink", ["Full (sharp)", "Half", "Third (retro)", "Quarter (crunchy)"], [1, 2, 3, 4], int(SettingsManager.value("render_shrink")))
	_slider(parent, "Field of view", "fov", 60.0, 100.0, 1.0)
	_toggle(parent, "Head bob (first-person)", "head_bob")
	_slider(parent, "View distance (metres)", "view_distance", 30.0, 150.0, 10.0)


## Beautiful needs a different renderer, so it takes a restart to appear.
func _graphics_row(parent: VBoxContainer) -> void:
	var apply: Button = UIKit.button("Restart now", Graphics.restart, Vector2(150, 24), 12)
	apply.name = "RestartGraphics"
	var note: Label = UIKit.label("", 11, UIKit.TEAL, true)
	note.name = "GraphicsNote"
	var update: Callable = func() -> void:
		# Restarting would drop everyone out of a shared shift.
		apply.visible = Graphics.needs_restart() and not Net.active
		note.visible = Graphics.needs_restart()
		note.text = "Applies the next time you start the game." if Net.active else "Restart to see it. A shift in progress is saved."
	_option(parent, "3D graphics", "graphics", ["Classic", "Beautiful", "Beautiful: everything on"], Graphics.LEVELS,
		Graphics.level_wanted(), func(level: String) -> void:
			SettingsManager.set_value("graphics", level)
			update.call())
	parent.add_child(note)
	parent.add_child(apply)
	update.call()


func _audio_tab(parent: VBoxContainer) -> void:
	for row: Array in [["Master volume", "master"], ["Music volume", "music"], ["Sound effects", "sfx"], ["Ambience", "ambience"], ["Dialogue", "dialogue"]]:
		_slider(parent, row[0], row[1], 0.0, 1.0, 0.05, true)


func _controls_tab(parent: VBoxContainer) -> void:
	_slider(parent, "Mouse sensitivity", "mouse_sensitivity", 0.2, 3.0, 0.1)
	parent.add_child(UIKit.label("Click a binding, then press a key or mouse button.", 11, UIKit.TEAL))
	_key_buttons.clear()
	# On-foot bindings stay out of sight until the story gets that far.
	var on_foot: bool = bool(GameManager.profile()["day16_reached"]) or GameManager.day() >= GameManager.BOSS_DAY or Presentation.immersive()
	for action: String in SettingsManager.ACTIONS:
		if not on_foot and not (action == "pause" or action.begins_with("stamp_")):
			continue
		if not Presentation.immersive() and (action == "directory" or action.begins_with("desk_")):
			continue
		var button: Button = UIKit.button(SettingsManager.binding_label(action), start_rebind.bind(action), Vector2(150, 22), 12)
		button.name = "Bind_" + action
		_key_buttons[action] = button
		_row(parent, SettingsManager.ACTIONS[action][0], button)
	var reset: Button = UIKit.button("Reset controls", func() -> void:
		SettingsManager.reset_keybinds()
		_refresh_keys(), Vector2(150, 24), 12)
	reset.name = "ResetKeys"
	parent.add_child(reset)


func start_rebind(action: String) -> void:
	if not _key_buttons.has(action):
		return
	waiting_action = action
	(_key_buttons[action] as Button).text = "Press a key..."
	(_key_buttons[action] as Button).release_focus()


func _refresh_keys() -> void:
	for action: String in _key_buttons:
		(_key_buttons[action] as Button).text = SettingsManager.binding_label(action)


func _input(event: InputEvent) -> void:
	if waiting_action.is_empty():
		return
	var usable: bool = (event is InputEventKey and event.pressed and not event.echo) or (event is InputEventMouseButton and event.pressed)
	if not usable:
		return
	get_viewport().set_input_as_handled()
	var binding: String = SettingsManager.binding_from_event(event)
	var action: String = waiting_action
	waiting_action = ""
	# Escape cancels, except when binding the pause action itself.
	if event is InputEventKey and event.keycode == KEY_ESCAPE and action != "pause":
		_refresh_keys()
		return
	SettingsManager.rebind(action, binding)
	_refresh_keys()
