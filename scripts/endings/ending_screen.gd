extends Control
## Presents one ending and sends the player back to work or to the menu.

var ending: String = "real_winy"


func _ready() -> void:
	ending = str(SceneManager.params.get("ending", ending))
	var then: String = str(SceneManager.params.get("then", "menu"))
	var data: Dictionary = Endings.DATA[ending]
	var backdrop: ColorRect = ColorRect.new()
	var colors: Dictionary = {"riny_takeover": "#4a0d14", "bankruptcy": "#2a2a2e", "never_registered": "#05050a", "restored": "#14496b"}
	backdrop.color = Color(str(colors.get(ending, "#1f4f5c")))
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	var heading: Label = UIKit.label("ENDING: %s" % str(data["title"]).to_upper(), 26, UIKit.GOLD)
	heading.position = Vector2(60, 50)
	add_child(heading)
	var frame: PanelContainer = UIKit.panel(UIKit.PAPER, UIKit.INK, 16)
	UIKit.place(frame, Rect2(60, 110, 540, 300))
	add_child(frame)
	var body: Label = UIKit.label(data["text"], 15, UIKit.INK, true)
	frame.add_child(body)
	var who: Dictionary = {"riny_takeover": "riny", "bankruptcy": "gary", "identity_crisis": "biny", "winy_enterprise": "winy_enterprise"}
	if ending != "never_registered":
		var picture: TextureRect = UIKit.picture(PortraitPainter.texture(Catalog.character(str(who.get(ending, "winy"))).look, "happy"), Vector2(264, 352))
		UIKit.place(picture, Rect2(640, 110, 264, 352))
		add_child(picture)
	else:
		var chair: Label = UIKit.label("0 results.\n\n[ CREATE ACCOUNT? ]", 24, Color("#35e0c8"))
		chair.position = Vector2(650, 220)
		add_child(chair)
	var label: String = "Keep working" if then == "continue" else "Main Menu"
	if then == "coop":
		label = "Continue" if Net.is_host else "Waiting for the host"
	var button: Button = UIKit.button(label, func() -> void:
		if then == "coop":
			if Net.is_host:
				Net.game.after_ending()
		elif then == "continue":
			GameManager.enter_current_day()
		else:
			GameManager.to_menu(), Vector2(180, 36))
	button.name = "Done"
	button.position = Vector2(60, 440)
	button.disabled = then == "coop" and not Net.is_host
	add_child(button)
	if then == "coop":
		var leave: Button = UIKit.button("Leave Session", func() -> void:
			Net.leave()
			SceneManager.goto(Net.MENU_SCENE), Vector2(160, 36))
		leave.name = "LeaveSession"
		leave.position = Vector2(260, 440)
		add_child(leave)
	button.grab_focus.call_deferred()
	AudioManager.stop_all()
	AudioManager.play_music("menu_off" if ending in ["riny_takeover", "bankruptcy", "never_registered", "identity_crisis"] else "credits")
