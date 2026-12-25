extends Control
## Launch screen: Classic or Immersive. A remembered choice skips straight past.

var _remember: CheckBox


func _ready() -> void:
	Updater.booted_ok()
	var saved: String = str(SettingsManager.value("presentation"))
	var forced: bool = bool(SceneManager.params.get("force", false)) or Input.is_key_pressed(KEY_SHIFT)
	if saved != "ask" and not forced:
		Presentation.choose(saved)
		SceneManager.goto.call_deferred(GameManager.MENU_SCENE, {}, 0.0)
		return
	var back: ColorRect = ColorRect.new()
	back.color = Color("#14304a")
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var title: Label = UIKit.label("WINY SIMULATOR", 40, Color.WHITE)
	title.position = Vector2(280, 40)
	add_child(title)
	var sub: Label = UIKit.label("How would you like to come to work?", 16, Color("#d8f0e0"))
	sub.position = Vector2(340, 100)
	add_child(sub)
	_card("Classic", Rect2(90, 150, 370, 270), "classic",
		"The original presentation.\n\nThe 2D verification desk and WinyOS, with the first-person last shift at the end.")
	_card("Immersive", Rect2(500, 150, 370, 270), "immersive",
		"The whole campaign on foot.\n\nArrive, clock in, ride the elevator, sit at a real desk with a working computer, take breaks and go home.")
	_remember = CheckBox.new()
	_remember.name = "Remember"
	_remember.text = "Remember my choice (change it any time in Settings)"
	_remember.add_theme_color_override("font_color", Color.WHITE)
	_remember.add_theme_color_override("font_hover_color", Color.WHITE)
	_remember.add_theme_color_override("font_pressed_color", Color.WHITE)
	_remember.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
	_remember.add_theme_color_override("font_focus_color", Color.WHITE)
	_remember.button_pressed = saved != "ask"
	_remember.position = Vector2(300, 440)
	add_child(_remember)
	var note: Label = UIKit.label("Both use the same save file, visitors, money, story and endings.", 12, Color(1, 1, 1, 0.65))
	note.position = Vector2(292, 484)
	add_child(note)
	AudioManager.play_music("menu")


func _card(text: String, rect: Rect2, mode: String, body: String) -> void:
	var frame: PanelContainer = UIKit.panel(UIKit.PAPER, UIKit.INK, 14)
	UIKit.place(frame, rect)
	add_child(frame)
	var column: VBoxContainer = UIKit.vbox(10)
	frame.add_child(column)
	column.add_child(UIKit.label(text.to_upper(), 24, UIKit.BLUE))
	var label: Label = UIKit.label(body, 14, UIKit.INK, true)
	label.custom_minimum_size = Vector2(340, 150)
	column.add_child(label)
	var button: Button = UIKit.button("Play " + text, pick.bind(mode), Vector2(340, 36), 15)
	button.name = text
	column.add_child(button)
	if mode == "classic":
		button.grab_focus.call_deferred()


func pick(mode: String) -> void:
	SettingsManager.set_value("presentation", mode if _remember.button_pressed else "ask")
	Presentation.choose(mode)
	SceneManager.goto(GameManager.MENU_SCENE)
