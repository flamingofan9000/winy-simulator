class_name CoopIncident
extends IncidentController
## Day 15 for a whole department. The host owns the step; this draws it.

var state: Dictionary = {}

var _shown: String = ""
var _votes_label: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	step = ""


func claimant_seed() -> int:
	return 15


## The host moves everyone to the last shift.
func _after_blackout() -> void:
	pass


func apply(new_state: Dictionary) -> void:
	state = new_state
	var next: String = str(state["step"])
	var entered: bool = next != _shown
	_shown = next
	match next:
		"collapse":
			if entered:
				_collapse()
		"ceo":
			if entered or int(state["denials"]) != ceo_denials:
				ceo_denials = int(state["denials"])
				step = "ceo"
				show_ceo()
		"denied":
			if entered:
				show_denied()
		"restore":
			if entered:
				start_restore()
			var app: WinyWindow = office.desktop.windows.window("recovery")
			if app != null:
				app.content.call("update_state", state)
		"claimants":
			if entered:
				show_claimants()
			if _votes_label != null:
				_votes_label.text = "Votes in: %d of %d" % [(state["votes"] as Array).size(), Net.players.size()]
		"blackout":
			if entered:
				office.close_modal()
				if panel != null:
					panel.queue_free()
					panel = null
				blackout()


func _collapse() -> void:
	step = "collapse"
	AudioManager.sfx("alarm")
	AudioManager.play_music("incident")
	AudioManager.set_tension(1.0)
	AudioManager.announce("ATTENTION. All employees are now Winy. Please act naturally.", 0.8, 5.0)
	office.desktop.set_corruption(5)
	office.desktop.windows.close_all()
	office.desktop.notify("WinyOS", "Every account in the department has been renamed 'Winy'. Including your colleagues.", 10.0)
	office.desktop.notify("Security", "Cameras are disconnecting one by one.", 10.0)
	var box: Modal = office.show_modal("THE WINY INCIDENT", "The verification system has collapsed.\n\nEvery employee identity is scrambled. Every employee is registered as Winy. Nobody can fix it alone.", ["Stay at the desk"], Color("#8c1d2c"))
	box.chosen.connect(func(_i: int) -> void:
		office.show_modal("THE WINY INCIDENT", "Waiting for your colleagues to stop screaming...", [], Color("#8c1d2c"))
		Net.send("incident.ready", {}))


func show_ceo() -> void:
	var texts: Array = [
		"NEW REGISTRATION REQUEST\n\nName: Riny\nPosition: Chief Executive Officer\nReason: 'vibes'",
		"NEW REGISTRATION REQUEST (resubmitted)\n\nName: Definitely Not Riny\nPosition: C.E.O.\nReason: 'please'",
		"NEW REGISTRATION REQUEST (final)\n\nName: Winy (the good one, trust me)\nPosition: CEO, king, admin\nReason: 'I already printed the mug'",
	]
	var box: Modal = office.show_modal("Riny is applying to be CEO", "%s\n\nSent to every desk. Denials so far: %d of 3." % [texts[clampi(ceo_denials, 0, 2)], ceo_denials], ["DENY", "Approve"], Color("#8c1d2c"))
	box.chosen.connect(func(index: int) -> void:
		if index == 0:
			AudioManager.sfx("stamp")
			Net.send("incident.deny", {})
		else:
			office.desktop.notify("WinyOS", "Approval failed: your hand refused. Try the other button."))


func show_denied() -> void:
	step = "denied"
	AudioManager.sfx("door_locked")
	AudioManager.announce("Gate: ACCESS DENIED. Winy, you are not authorised to be Winy.", 0.75, 5.0)
	var box: Modal = office.show_modal("ACCESS DENIED", "The real Winy is at the front gate. The building says he is one of 312 Winys and his number is up.\n\nThe only way back is to restore the original records, together.",
		["Open Record Recovery"], Color("#8c1d2c"), PortraitPainter.texture(Catalog.character("winy").look, "sweat"))
	box.chosen.connect(func(_i: int) -> void:
		office.close_modal()
		Net.send("incident.ready", {}))


func start_restore() -> void:
	step = "restore"
	office.close_modal()
	var desktop: WinyDesktop = office.desktop
	var recovery: WinyWindow = desktop.open_app("recovery")
	recovery.position = Vector2(0, 0)
	var board: WinyWindow = desktop.open_app("board")
	board.position = Vector2(150, 90)
	recovery.move_to_front()
	recovery.content.call("update_state", state)
	_banner = UIKit.button("THE INCIDENT: restore the records together (reopen Record Recovery)", func() -> void:
		desktop.open_app("recovery").content.call("update_state", state), Vector2(374, 40), 11)
	_banner.name = "IncidentBanner"
	_banner.position = Vector2(8, 80)
	add_child(_banner)


func show_claimants() -> void:
	if _banner != null:
		_banner.queue_free()
		_banner = null
	super()
	_votes_label = UIKit.label("Vote together. Ties go to the host.", 13, Color("#ffe27a"))
	_votes_label.position = Vector2(360, 512)
	panel.add_child(_votes_label)


func choose_claimant(index: int) -> void:
	if step != "claimants":
		return
	AudioManager.sfx("click")
	Net.send("incident.vote", {"index": index})


func wrong_claimant() -> void:
	AudioManager.sfx("wrong")
	var box: Modal = office.show_modal("Not him", "The department picked wrong. The claimant smiles far too widely.\n\nCompare the restored record: WHORL, clean, and an honest loop. Vote again.", ["Look again"], Color("#8c1d2c"))
	box.z_index = 100
	box.chosen.connect(func(_i: int) -> void: office.close_modal())
