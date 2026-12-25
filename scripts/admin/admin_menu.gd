class_name AdminMenu
extends CanvasLayer
## MENU: the admin panel. Everything here is done on this machine; no network
## message can ask for any of it. A solo game pauses behind it.

var _players: VBoxContainer
var _status: Label
var _company: Label
var _day: Label
var _text: LineEdit
var _boss_row: HBoxContainer
var _paused: bool = false
var _frozen: HuntView
var _mouse: Input.MouseMode = Input.MOUSE_MODE_VISIBLE
var _roster: String = ""
var _tick: float = 0.0


func _init() -> void:
	name = "AdminMenu"
	layer = 80
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("admin_menu")


func _ready() -> void:
	_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_paused = get_tree().paused
	if not Net.active:
		get_tree().paused = true
		_frozen = AdminSolo.chase_view()
		if _frozen != null:
			_frozen.process_mode = Node.PROCESS_MODE_DISABLED
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.theme = get_tree().root.theme
	add_child(shade)
	var box: PanelContainer = UIKit.panel(Color("#d8d4c8"), Color("#1c2440"), 10)
	box.name = "Panel"
	UIKit.place(box, Rect2(150, 40, 660, 460))
	shade.add_child(box)
	var column: VBoxContainer = UIKit.vbox(8)
	box.add_child(column)
	var title: Label = UIKit.label("MENU", 22, Color("#1c2440"))
	title.name = "Title"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)

	_company = _heading(column, "COMPANY")
	var money: HBoxContainer = _row(column)
	_button(money, "GiveMoney", "+ $500", func() -> void: _act(func() -> String: return _host().admin_company(500, 0)))
	_button(money, "TakeMoney", "- $500", func() -> void: _act(func() -> String: return _host().admin_company(-500, 0)))
	_button(money, "RepUp", "+10 reputation", func() -> void: _act(func() -> String: return _host().admin_company(0, 10)))
	_button(money, "RepDown", "-10 reputation", func() -> void: _act(func() -> String: return _host().admin_company(0, -10)))

	_day = _heading(column, "DAY")
	var days: HBoxContainer = _row(column)
	_button(days, "DayBack", "Go back a day", func() -> void: _act(func() -> String: return _host().admin_set_day(GameManager.day() - 1), true))
	_button(days, "FinishDay", "Finish this shift", func() -> void: _act(func() -> String: return _host().admin_finish_day(), true))
	_button(days, "DayForward", "Skip a day", func() -> void: _act(func() -> String: return _host().admin_set_day(GameManager.day() + 1), true))

	_heading(column, "PLAYERS")
	_players = UIKit.vbox(4)
	column.add_child(_players)

	_boss_row = _row(column)
	_button(_boss_row, "Revive", "Revive and heal everyone", _revive_all)
	_button(_boss_row, "HurtRiny", "Take a quarter off Riny", _hurt_riny)

	var heading: Label = _heading(column, "ANNOUNCEMENT")
	var speak: HBoxContainer = _row(column)
	heading.visible = Net.active
	speak.visible = Net.active
	_text = LineEdit.new()
	_text.name = "Text"
	_text.max_length = 120
	_text.placeholder_text = "Shown to everyone"
	_text.custom_minimum_size.x = 440
	_text.text_submitted.connect(func(_t: String) -> void: _announce())
	speak.add_child(_text)
	_button(speak, "Announce", "Send", _announce)

	_status = UIKit.label("", 12, UIKit.BLUE, true)
	_status.name = "Status"
	_status.custom_minimum_size.x = 620
	column.add_child(_status)
	_button(column, "Close", "Close (Esc)", close)
	_refresh()


func _heading(parent: Node, text: String) -> Label:
	var label: Label = UIKit.label(text, 12, Color("#7a4a1c"))
	parent.add_child(label)
	return label


func _row(parent: Node) -> HBoxContainer:
	var row: HBoxContainer = UIKit.hbox(6)
	parent.add_child(row)
	return row


func _button(parent: Node, node_name: String, text: String, action: Callable) -> Button:
	var button: Button = UIKit.button(text, action, Vector2(70, 24), 12)
	button.name = node_name
	parent.add_child(button)
	return button


## Who carries the buttons out: the host's game, or this solo one.
func _host() -> Variant:
	return Net.game if Net.active else AdminSolo.new()


## `leaves` marks what happens out in the world: solo, MENU gets out of the way
## first so the game is running again when it does.
func _act(action: Callable, leaves: bool = false) -> void:
	if leaves and not Net.active:
		close()
		action.call()
		return
	_say(action.call())


func _say(text: String) -> void:
	_status.text = text
	_refresh()


func _announce() -> void:
	_say(Net.game.admin_announce(_text.text))
	_text.text = ""


func _headquarters() -> Node:
	var scene: Node = get_tree().current_scene
	return scene if scene != null and str(scene.name).ends_with("Day16") else null


func _revive_all() -> void:
	var here: Node = _headquarters()
	if here == null:
		return
	if here.name == "CoopDay16":
		for id: int in (here.get("downed") as Dictionary).keys():
			here.call("_revive", id, 0)
		for actor: FpsPlayer in (here.get("actors") as Dictionary).values():
			actor.heal(actor.max_health)
	else:
		var player: FpsPlayer = here.get("player")
		player.heal(player.max_health)
	_say("Everyone is back on their feet.")


func _hurt_riny() -> void:
	var here: Node = _headquarters()
	if here == null:
		return
	var rinys: Array = here.get("bosses") if here.name == "CoopDay16" else [here.get("boss")]
	for riny: RinyBoss in rinys:
		if riny != null:
			riny.strip(0.25)
			riny.health_changed.emit()
	_say("Riny felt that.")


## What there is to act on, from whichever game is running.
func _state() -> Dictionary:
	if not Net.active:
		var going: bool = AdminSolo.running()
		var chased: bool = AdminSolo.chase_view() != null
		var days: bool = AdminSolo.can_change_day()
		return {"running": going, "days": days, "shift": AdminSolo.can_finish(), "players": [
			{"id": 1, "name": "You", "chased": chased, "hollow": days and not chased and GameManager.day() < GameManager.BOSS_DAY, "chase": going and not chased}]}
	var game: CoopHost = Net.game
	var shift: bool = game.phase == "office" and game.mode != "showdown"
	var ids: Array = Net.players.keys()
	ids.sort()
	var players: Array = []
	for id: int in ids:
		var hunted: bool = game.hunts.has(id)
		players.append({"id": id, "name": str(Net.players[id]["name"]) + (" (you)" if id == 1 else ""), "chased": hunted,
			"hollow": shift and not hunted, "chase": shift and not hunted})
	return {"running": not game.data.is_empty() and game.phase != "lobby",
		"days": game.mode == "campaign" and (game.phase == "office" or game.phase == "report"), "shift": shift, "players": players}


func _refresh() -> void:
	if Net.active and Net.game == null:
		return
	var state: Dictionary = _state()
	var running: bool = state["running"]
	_company.text = "COMPANY" + ("   $%d   reputation %d" % [GameManager.money(), int(GameManager.campaign["reputation"])] if running else "   (start or continue a game first)")
	_day.text = "DAY" + ("   %d" % GameManager.day() if running else "")
	for node_name: String in ["GiveMoney", "TakeMoney", "RepUp", "RepDown"]:
		_disable(node_name, not running)
	_disable("DayBack", not state["days"])
	_disable("DayForward", not state["days"])
	_disable("FinishDay", not state["shift"])
	_boss_row.visible = _headquarters() != null

	var roster: String = str((state["players"] as Array).map(func(entry: Dictionary) -> int: return entry["id"]))
	if roster != _roster:
		_roster = roster
		for child: Node in _players.get_children():
			_players.remove_child(child)
			child.queue_free()
		for entry: Dictionary in state["players"]:
			_add_player(int(entry["id"]))
	for entry: Dictionary in state["players"]:
		var id: int = entry["id"]
		var who: Label = _players.find_child("Who%d" % id, true, false) as Label
		if who != null:
			who.text = str(entry["name"]) + ("  - CHASED" if entry["chased"] else "")
		_disable("Hollow%d" % id, not entry["hollow"])
		_disable("Chase%d" % id, not entry["chase"])
		_disable("Stop%d" % id, not entry["chased"])


func _add_player(id: int) -> void:
	var row: HBoxContainer = _row(_players)
	var who: Label = UIKit.label("", 12, UIKit.INK)
	who.name = "Who%d" % id
	who.custom_minimum_size.x = 170
	who.clip_text = true
	row.add_child(who)
	_button(row, "Hollow%d" % id, "Hollow One at window", func() -> void: _act(func() -> String: return _host().admin_hollow(id), true))
	_button(row, "Chase%d" % id, "Chase now", func() -> void: _act(func() -> String: return _host().admin_chase(id), true))
	_button(row, "Stop%d" % id, "Call it off", func() -> void: _act(func() -> String: return _host().admin_stop_chase(id), true))
	if Net.active and id != 1:
		_button(row, "Kick%d" % id, "Kick", func() -> void:
			Net.kick(id)
			_say("Removed from the session."))


func _disable(node_name: String, off: bool) -> void:
	var button: Button = find_child(node_name, true, false) as Button
	if button != null:
		button.disabled = off


func _process(delta: float) -> void:
	if not AdminHotkey.allowed():
		close()
		return
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.3
		_refresh()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		close()
		get_viewport().set_input_as_handled()


func close() -> void:
	if is_queued_for_deletion():
		return
	Input.mouse_mode = _mouse
	if not Net.active:
		get_tree().paused = _paused
	if is_instance_valid(_frozen):
		_frozen.process_mode = Node.PROCESS_MODE_ALWAYS
	remove_from_group("admin_menu")
	queue_free()
