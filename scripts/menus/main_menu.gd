extends Control
## The corporate training portal, which ages badly as the story goes on.

const LINES: Array = [
	["Welcome, trainee! Your future is Winy!", "Remember: smile with your whole identity!", "Tip: the Manual is always right.", "Have you backed up your face today?"],
	["Welcome back! Nothing unusual is happening!", "If you see a sword, it is a letter opener.", "Cameras are for decoration.", "Your desk missed you. It told us."],
	["Welcome back. Who did you say you were?", "Riny Company Ltd. Sorry. Winy. Winy.", "Please stop letting yourself in.", "The training video has been watching you."],
	["Shift complete. 43 absences pending.", "The building is quiet. You did that.", "Thank you for being who you are.", "Gary says hi."],
]

var stage: int = 0
var menu_column: VBoxContainer
var overlay: Control

var _speech: Label
var _logo: TextureRect
var _company: Label
var _timer: float = 6.0
var _time: float = 0.0
var _line: int = 0
var _backdrop: Control


func _ready() -> void:
	if GameManager.replay:
		GameManager.end_replay()
	var profile: Dictionary = GameManager.profile()
	if profile["day16_complete"]:
		stage = 3
	elif int(profile["furthest_day"]) >= 13:
		stage = 2
	elif int(profile["furthest_day"]) >= 7:
		stage = 1
	_backdrop = Control.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.draw.connect(_draw_backdrop)
	add_child(_backdrop)
	_logo = UIKit.picture(load("res://assets/sprites/logo_winy.png"), Vector2(72, 72))
	UIKit.place(_logo, Rect2(60, 40, 72, 72))
	add_child(_logo)
	var title: Label = UIKit.label("WINY SIMULATOR", 40, Color.WHITE)
	title.position = Vector2(150, 34)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	title.add_theme_constant_override("shadow_offset_x", 3)
	title.add_theme_constant_override("shadow_offset_y", 3)
	add_child(title)
	_company = UIKit.label("", 15, Color("#d8f0e0"))
	_company.position = Vector2(152, 90)
	add_child(_company)
	var frame: PanelContainer = UIKit.panel(UIKit.CHROME, UIKit.INK, 10)
	frame.position = Vector2(60, 132)
	frame.custom_minimum_size = Vector2(260, 0)
	add_child(frame)
	menu_column = UIKit.vbox(4)
	frame.add_child(menu_column)
	_menu_button("New Game", "NewGame", ask_new_game)
	var cont: Button = _menu_button("Continue", "Continue", GameManager.continue_game)
	cont.disabled = not GameManager.has_save()
	_menu_button("Day Selection", "DaySelect", open_day_select)
	_menu_button("Multiplayer", "Multiplayer", func() -> void: SceneManager.goto(Net.MENU_SCENE))
	_menu_button("Settings", "Settings", open_settings)
	_menu_button("Ending Gallery", "Gallery", open_gallery)
	_menu_button("Credits", "Credits", open_credits)
	_menu_button("Immersive 3D Mode", "Immersive", func() -> void:
		Presentation.choose("immersive")
		SceneManager.goto(GameManager.MENU_SCENE))
	if profile["day16_complete"]:
		_menu_button("Boss Replay", "BossReplay", open_boss_replay)
	if not OS.has_feature("web"):
		var auto: Button = _menu_button(update_label(), "AutoUpdate", open_update)
		var relabel: Callable = func() -> void: auto.text = update_label()
		Updater.changed.connect(relabel)
		tree_exiting.connect(func() -> void: Updater.changed.disconnect(relabel))
		_menu_button("Quit", "Quit", func() -> void: get_tree().quit())
	var portrait: TextureRect = UIKit.picture(PortraitPainter.texture(Catalog.character("winy").look, "happy" if stage < 2 else "sweat"), Vector2(240, 320))
	UIKit.place(portrait, Rect2(600, 180, 240, 320))
	add_child(portrait)
	var bubble: PanelContainer = UIKit.panel(Color("#fffdf0"), UIKit.INK, 10)
	bubble.position = Vector2(470, 140)
	bubble.custom_minimum_size = Vector2(380, 0)
	add_child(bubble)
	_speech = UIKit.label("", 14, UIKit.INK, true)
	_speech.custom_minimum_size.x = 360
	bubble.add_child(_speech)
	var footer: Label = UIKit.label("Corporate Training Portal v%d.0  -  Arrows/Tab and Enter, or click" % (stage + 1), 11, Color(1, 1, 1, 0.6))
	footer.position = Vector2(60, 512)
	add_child(footer)
	AudioManager.play_ambience("")
	AudioManager.set_tension(0.0)
	AudioManager.play_music("menu" if stage < 2 else "menu_off")
	_next_line()
	_focus_menu()
	if not SaveManager.load_warning.is_empty():
		var warning: Modal = _modal("Save recovery", SaveManager.load_warning, ["OK"])
		warning.chosen.connect(func(_i: int) -> void: close_overlay())
		SaveManager.load_warning = ""


func _menu_button(text: String, node_name: String, action: Callable) -> Button:
	var button: Button = UIKit.button(text, action, Vector2(240, 27), 14)
	button.name = node_name
	menu_column.add_child(button)
	return button


func _focus_menu() -> void:
	(menu_column.get_child(0) as Button).grab_focus.call_deferred()


func _next_line() -> void:
	var lines: Array = LINES[stage]
	_speech.text = lines[_line % lines.size()]
	_line += 1


func _process(delta: float) -> void:
	_time += delta
	_timer -= delta
	if _timer <= 0.0:
		_timer = 6.0
		_next_line()
	var glitch: bool = stage == 2 and fmod(_time, 7.0) > 6.3 and not SettingsManager.flag("reduced_flashing")
	_logo.texture = load("res://assets/sprites/logo_%s.png" % ("riny" if glitch else "winy"))
	_company.text = "%s  -  Identity Verification Training" % ("Riny Company Ltd." if glitch else "Winy Company Ltd.")
	_backdrop.queue_redraw()


func _draw_backdrop() -> void:
	var sky: Color = [Color("#2a7f8a"), Color("#2a6a80"), Color("#2b3450"), Color("#1a1a22")][stage]
	_backdrop.draw_rect(Rect2(0, 0, 960, 540), sky)
	for i: int in 16:
		var x: float = fposmod(i * 72.0 + _time * 6.0, 1100.0) - 80.0
		_backdrop.draw_rect(Rect2(x, 0, 30, 540), Color(1, 1, 1, 0.035))
	_backdrop.draw_rect(Rect2(0, 470, 960, 70), sky.darkened(0.35))
	# An office tower; windows go dark as the weeks pass.
	_backdrop.draw_rect(Rect2(380, 250, 170, 220), sky.darkened(0.25))
	for row: int in 7:
		for column: int in 5:
			var lit: bool = (row * 7 + column * 3) % 11 > stage * 3
			_backdrop.draw_rect(Rect2(394 + column * 30, 264 + row * 28, 18, 16), Color("#ffe9a0") if lit else sky.darkened(0.5))
	if stage >= 1 and stage < 3 and fmod(_time, 11.0) > 8.0:
		var peek: Texture2D = PortraitPainter.texture(Catalog.character("riny").look)
		_backdrop.draw_texture_rect(peek, Rect2(454, 320, 36, 48), false, Color(1, 1, 1, 0.8))
	if stage == 3:
		_backdrop.draw_string(get_theme_default_font(), Vector2(388, 500), "CLOSED FOR REPAIRS", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#ff9a9a"))


# ---------------------------------------------------------------- overlays

func close_overlay() -> void:
	if overlay != null:
		overlay.queue_free()
		remove_child(overlay)
		overlay = null
		_focus_menu()


func _modal(title: String, body: String, choices: Array) -> Modal:
	close_overlay()
	var box: Modal = Modal.new()
	box.setup(title, body, choices)
	overlay = box
	add_child(box)
	return box


func _window(title: String, rect: Rect2) -> VBoxContainer:
	close_overlay()
	overlay = Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0, 0, 0, 0.6)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(shade)
	var frame: PanelContainer = UIKit.panel(UIKit.PAPER, UIKit.INK, 12)
	UIKit.place(frame, rect)
	overlay.add_child(frame)
	var column: VBoxContainer = UIKit.vbox(8)
	frame.add_child(column)
	column.add_child(UIKit.label(title, 18, UIKit.BLUE))
	var close: Button = UIKit.button("Back", close_overlay, Vector2(120, 28))
	close.name = "Back"
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	column.add_child(close)
	close.grab_focus.call_deferred()
	return column


func _add_above_back(column: VBoxContainer, node: Control) -> void:
	column.add_child(node)
	column.move_child(node, column.get_child_count() - 2)


func ask_new_game() -> void:
	if not GameManager.has_save():
		ask_difficulty()
		return
	var box: Modal = _modal("Start over?", "A shift is already in progress. Starting again keeps a dated copy of the old save, and your endings stay unlocked.", ["Start over", "Cancel"])
	box.chosen.connect(func(index: int) -> void:
		if index == 0:
			ask_difficulty()
		else:
			close_overlay())


func ask_difficulty() -> void:
	var box: Modal = _modal("Choose your workload", "EASY: clearer clues, patient visitors, gentle penalties.\nNORMAL: the intended job.\nHARD: better impostors, moody equipment, stranger days.\n\nYou can change this later in Settings.", ["Easy", "Normal", "Hard"])
	box.chosen.connect(func(level: int) -> void:
		SettingsManager.set_value("difficulty", level)
		GameManager.new_game()
		GameManager.enter_current_day())


func open_day_select() -> void:
	var column: VBoxContainer = _window("DAY SELECTION", Rect2(200, 90, 560, 360))
	var note: Label = UIKit.label("Replays use a copy of your file. Your real progress is never overwritten.", 12, UIKit.TEAL, true)
	_add_above_back(column, note)
	var grid: GridContainer = GridContainer.new()
	grid.columns = 5
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_add_above_back(column, grid)
	var furthest: int = int(GameManager.profile()["furthest_day"])
	for day: int in range(1, GameManager.LAST_DAY + 1):
		var open: bool = day <= furthest
		var button: Button = UIKit.button("Day %d\n%s" % [day, Catalog.day(day).title if open else "locked"], GameManager.start_replay.bind(day), Vector2(102, 56), 11)
		button.name = "Day%d" % day
		button.disabled = not open
		button.clip_text = true
		grid.add_child(button)
	if GameManager.profile()["day16_reached"]:
		var extra: Button = UIKit.button("Day 16\nRINY", GameManager.start_replay.bind(GameManager.BOSS_DAY), Vector2(102, 56), 11)
		extra.name = "Day16"
		grid.add_child(extra)


func open_settings() -> void:
	close_overlay()
	overlay = Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0, 0, 0, 0.6)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(shade)
	var panel: SettingsPanel = SettingsPanel.new()
	panel.position = Vector2(200, 45)
	overlay.add_child(panel)
	panel.closed.connect(func() -> void:
		SaveManager.save_game()
		close_overlay())


func open_gallery() -> void:
	var column: VBoxContainer = _window("ENDING GALLERY", Rect2(150, 40, 660, 460))
	var unlocked: Array = GameManager.profile()["endings"]
	var area: Array = UIKit.scroll_column(6)
	_add_above_back(column, area[0])
	(area[1] as VBoxContainer).add_child(UIKit.label("%d of %d discovered" % [unlocked.size(), Endings.ORDER.size()], 12, UIKit.TEAL))
	for id: String in Endings.ORDER:
		var data: Dictionary = Endings.DATA[id]
		var found: bool = unlocked.has(id)
		var card: PanelContainer = UIKit.panel(Color.WHITE if found else Color("#d8d4c4"), UIKit.INK, 6)
		(area[1] as VBoxContainer).add_child(card)
		var text: VBoxContainer = UIKit.vbox(2)
		card.add_child(text)
		text.add_child(UIKit.label(data["title"] if found else "? ? ?", 14, UIKit.BLUE))
		var body: Label = UIKit.label(data["text"] if found else "Hint: " + str(data["hint"]), 12, UIKit.INK, true)
		body.custom_minimum_size.x = 580
		text.add_child(body)


func open_credits() -> void:
	close_overlay()
	var credits: CreditsRoll = CreditsRoll.new()
	overlay = credits
	add_child(credits)
	credits.finished.connect(close_overlay)


static func update_label() -> String:
	if not Updater.ready_version.is_empty():
		return "Update ready: restart"
	return "Auto-update: ON" if Updater.enabled() else "Auto-update: OFF"


## Turning it on always goes through the warning.
func open_update() -> void:
	if not Updater.enabled():
		var ask: Modal = _modal("Auto-update", Updater.WARNING, ["No thanks", "Enable"])
		ask.chosen.connect(func(index: int) -> void:
			if index == 1:
				Updater.set_enabled(true)
				open_update()
			else:
				close_overlay())
		return
	var restart: bool = not Updater.ready_version.is_empty()
	var box: Modal = _modal("Auto-update", "Auto-update is ON.\n\n%s" % Updater.status, ["Restart now" if restart else "Check now", "Turn it off", "Close"])
	var body: Callable = func() -> void:
		# The check finishes while this is open: show what it found.
		if overlay == box and Updater.enabled():
			open_update.call_deferred()
	Updater.changed.connect(body, CONNECT_ONE_SHOT)
	box.tree_exiting.connect(func() -> void:
		if Updater.changed.is_connected(body):
			Updater.changed.disconnect(body))
	box.chosen.connect(func(index: int) -> void:
		if index == 0:
			if restart:
				Updater.restart()
			else:
				Updater.check()
		elif index == 1:
			Updater.set_enabled(false)
			close_overlay()
		else:
			close_overlay())


func open_boss_replay() -> void:
	var column: VBoxContainer = _window("BOSS REPLAY - DAY 16", Rect2(260, 70, 440, 400))
	var pick: OptionButton = OptionButton.new()
	pick.name = "Difficulty"
	for level: String in SettingsManager.DIFFICULTY_NAMES:
		pick.add_item(level)
	pick.select(GameManager.difficulty_setting())
	_add_above_back(column, pick)
	var boxes: Dictionary = {}
	for row: Array in [["caffeinated", "Caffeinated Riny (he is faster)"], ["glass", "Glass Identity (you take double damage)"],
			["bottomless", "Bottomless Stapler (unlimited ammo)"], ["tiny_riny", "Riny 0.5 (smaller, somehow ruder)"], ["no_hud", "Unregistered Employee (no health bar)"]]:
		var box: CheckBox = CheckBox.new()
		box.text = row[1]
		box.name = row[0]
		boxes[row[0]] = box
		_add_above_back(column, box)
	var start: Button = UIKit.button("Start the encounter", func() -> void:
		var options: Dictionary = {"difficulty": pick.selected}
		for key: String in boxes:
			options[key] = (boxes[key] as CheckBox).button_pressed
		GameManager.start_boss_replay(options), Vector2(200, 34))
	start.name = "StartBoss"
	_add_above_back(column, start)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and overlay != null:
		close_overlay()
		get_viewport().set_input_as_handled()
