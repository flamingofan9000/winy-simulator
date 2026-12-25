class_name IncidentController
extends Control
## Day 15: the verification system collapses, and the shift does not end normally.

## Step names, in order: collapse, ceo, denied, restore, claimants, blackout.
var step: String = "collapse"
var office: Control
var ceo_denials: int = 0
var claimants: Array[Dictionary] = []
var panel: Control
var screen_text: Label
var waiting_for_records: bool = false
var _banner: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_start_collapse()


func _start_collapse() -> void:
	step = "collapse"
	AudioManager.sfx("alarm")
	AudioManager.play_music("incident")
	AudioManager.set_tension(1.0)
	AudioManager.announce("ATTENTION. All employees are now Winy. Please act naturally.", 0.8, 5.0)
	var session: OfficeSession = office.session
	for id: String in session.database:
		session.database[id]["name"] = "Winy"
	session.database_changed.emit()
	office.desktop.set_corruption(5)
	office.desktop.windows.close_all()
	office.desktop.notify("WinyOS", "Every account has been renamed 'Winy'. Including this notification.", 10.0)
	office.desktop.notify("Security", "Cameras are disconnecting one by one.", 10.0)
	var box: Modal = office.show_modal("THE WINY INCIDENT", "The verification system has collapsed.\n\nEvery employee identity is scrambled. Every employee is registered as Winy. WinyOS is unwell.", ["Stay at the desk"], Color("#8c1d2c"))
	box.chosen.connect(func(_i: int) -> void: show_ceo())


func show_ceo() -> void:
	step = "ceo"
	var text: String = "NEW REGISTRATION REQUEST\n\nName: Riny\nPosition: Chief Executive Officer\nReason: 'vibes'"
	if ceo_denials == 1:
		text = "NEW REGISTRATION REQUEST (resubmitted)\n\nName: Definitely Not Riny\nPosition: C.E.O.\nReason: 'please'"
	elif ceo_denials == 2:
		text = "NEW REGISTRATION REQUEST (final)\n\nName: Winy (the good one, trust me)\nPosition: CEO, king, admin\nReason: 'I already printed the mug'"
	var box: Modal = office.show_modal("Riny is applying to be CEO", text, ["DENY", "Approve"], Color("#8c1d2c"))
	box.chosen.connect(func(index: int) -> void:
		if index == 0:
			AudioManager.sfx("stamp")
			ceo_denials += 1
			if ceo_denials >= 3:
				show_denied()
			else:
				show_ceo()
		else:
			office.desktop.notify("WinyOS", "Approval failed: your hand refused. Try the other button.")
			show_ceo())


func show_denied() -> void:
	step = "denied"
	AudioManager.sfx("door_locked")
	AudioManager.announce("Gate: ACCESS DENIED. Winy, you are not authorised to be Winy.", 0.75, 5.0)
	var box: Modal = office.show_modal("ACCESS DENIED", "The real Winy is at the front gate. The building says no. It says he is one of 312 Winys and his number is up.\n\nThe only way back is to restore the original records, using what you learned on your shifts.",
		["Open Record Recovery"], Color("#8c1d2c"), PortraitPainter.texture(Catalog.character("winy").look, "sweat"))
	box.chosen.connect(func(_i: int) -> void:
		office.close_modal()
		start_restore())


func start_restore() -> void:
	step = "restore"
	waiting_for_records = true
	var desktop: WinyDesktop = office.desktop
	var recovery: WinyWindow = desktop.open_app("recovery")
	recovery.position = Vector2(0, 0)
	var app: Node = recovery.content
	if not app.is_connected("restored", _on_restored):
		app.connect("restored", _on_restored)
	var board: WinyWindow = desktop.open_app("evidence")
	board.position = Vector2(150, 90)
	recovery.move_to_front()
	_banner = UIKit.button("THE INCIDENT: restore the records (reopen Record Recovery)", func() -> void:
		var again: WinyWindow = desktop.open_app("recovery")
		if not again.content.is_connected("restored", _on_restored):
			again.content.connect("restored", _on_restored), Vector2(374, 40), 11)
	_banner.name = "IncidentBanner"
	_banner.position = Vector2(8, 80)
	add_child(_banner)


func _on_restored() -> void:
	if not waiting_for_records:
		return
	waiting_for_records = false
	office.session.database = Catalog.database()
	office.session.database_changed.emit()
	_banner.queue_free()
	office.desktop.notify("Record Recovery", "Original records restored. Three people at the gate still claim to be Winy.", 8.0)
	get_tree().create_timer(1.2 * office.pace).timeout.connect(show_claimants)


func claimant_seed() -> int:
	return int(GameManager.campaign["seed"]) + 15


func _after_blackout() -> void:
	GameManager.reach_boss_day()
	SceneManager.goto(GameManager.DAY16_SCENE, {"awaken": true}, 0.0)


func show_claimants() -> void:
	step = "claimants"
	claimants = [
		{"real": true, "look": Catalog.character("winy").look, "thumb": "WHORL", "sign": "loop, honestly drawn", "lunch": "cheese sandwich", "note": "Sweating. Forgot his card. Again."},
		{"real": false, "look": {"mole": "l", "tie": "#2f8f4e", "eyes": "sly", "smudged": true}, "thumb": "WHORL, with latex residue", "sign": "loop, over traced guide lines", "lunch": "cheese sandwich", "note": "Very calm. Has a perfect card."},
		{"real": false, "look": Catalog.character("winy_exe").look, "thumb": "404", "sign": "a blinking cursor", "lunch": "RAM", "note": "Asks permission to make changes."},
	]
	var order: RandomNumberGenerator = RandomNumberGenerator.new()
	order.seed = claimant_seed()
	for i: int in range(claimants.size() - 1, 0, -1):
		var j: int = order.randi_range(0, i)
		var held: Dictionary = claimants[i]
		claimants[i] = claimants[j]
		claimants[j] = held
	office.close_modal()
	office.desktop.windows.close_all()
	panel = Control.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(panel)
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0.08, 0.02, 0.05, 0.94)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_child(shade)
	var title: Label = UIKit.label("WHICH ONE IS THE REAL WINY?", 22, Color.WHITE)
	title.position = Vector2(300, 40)
	panel.add_child(title)
	for i: int in claimants.size():
		var claimant: Dictionary = claimants[i]
		var card: PanelContainer = UIKit.panel(UIKit.PAPER, UIKit.INK, 8)
		UIKit.place(card, Rect2(40 + i * 300, 85, 280, 420))
		panel.add_child(card)
		var column: VBoxContainer = UIKit.vbox(5)
		card.add_child(column)
		column.add_child(UIKit.picture(PortraitPainter.texture(claimant["look"]), Vector2(260, 200)))
		for line: String in ["Thumb: %s" % claimant["thumb"], "Signature: %s" % claimant["sign"], "Lunch: %s" % claimant["lunch"], str(claimant["note"])]:
			var label: Label = UIKit.label(line, 12, UIKit.INK, true)
			label.custom_minimum_size.x = 250
			column.add_child(label)
		var button: Button = UIKit.button("THIS IS WINY", choose_claimant.bind(i), Vector2(200, 32))
		button.name = "Claim%d" % i
		column.add_child(button)
	office.pause_menu.move_to_front()


func choose_claimant(index: int) -> void:
	if step != "claimants":
		return
	if not bool(claimants[index]["real"]):
		AudioManager.sfx("wrong")
		var box: Modal = office.show_modal("Not him", "The claimant smiles far too widely. Compare thumbprint and signature with the restored record: WHORL, clean, and an honest loop.", ["Look again"], Color("#8c1d2c"))
		box.z_index = 100
		box.chosen.connect(func(_i: int) -> void: office.close_modal())
		return
	AudioManager.sfx("correct")
	panel.queue_free()
	var box: Modal = office.show_modal("Winy", "You found him. The real Winy takes a breath and reaches for the door.\n\nSomewhere above you, something very large clicks off.", ["..."], Color("#2f6b45"))
	box.chosen.connect(func(_i: int) -> void:
		office.close_modal()
		blackout())


## Lights out, the two lines on screen, silence, and then somewhere else.
func blackout() -> void:
	step = "blackout"
	var pace: float = office.pace
	office.pause_menu.visible = false
	AudioManager.set_tension(0.0)
	AudioManager.play_music("", 0.2)
	AudioManager.play_ambience("")
	AudioManager.sfx("power_down")
	SceneManager.clear_subtitle()
	var dark: ColorRect = ColorRect.new()
	dark.color = Color(0, 0, 0, 0)
	dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dark.mouse_filter = Control.MOUSE_FILTER_STOP
	dark.z_index = 90
	add_child(dark)
	# The desk falls apart while the lights die.
	var order: int = 0
	for child: Node in office.get_children():
		if child is Button:
			var fall: Tween = create_tween()
			fall.tween_interval(0.05 * order * pace)
			fall.tween_property(child, "position:y", 620.0, 0.7 * pace).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			fall.parallel().tween_property(child, "rotation", randf_range(-1.2, 1.2), 0.7 * pace)
			order += 1
	var dim: Tween = create_tween()
	dim.tween_property(dark, "color:a", 0.93, 1.6 * pace)
	await dim.finished
	screen_text = UIKit.label("", 26, Color("#ff5a5a"))
	screen_text.position = Vector2(200, 220)
	screen_text.z_index = 91
	add_child(screen_text)
	for line: String in ["IDENTITY VERIFICATION FAILED.", "\nUNAUTHORIZED RINY DETECTED."]:
		for letter: String in line:
			screen_text.text += letter
			AudioManager.sfx("type")
			await get_tree().create_timer(0.055 * pace).timeout
		await get_tree().create_timer(0.8 * pace).timeout
	await get_tree().create_timer(1.6 * pace).timeout
	screen_text.visible = false
	dark.color = Color.BLACK
	AudioManager.stop_all()
	await get_tree().create_timer(3.5 * pace).timeout
	AudioManager.sfx("heartbeat")
	await get_tree().create_timer(1.6 * pace).timeout
	_after_blackout()
