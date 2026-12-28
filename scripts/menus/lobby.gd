extends Control
## The waiting room: who is here, what they look like, what to play, and chat.

var _players: VBoxContainer
var _settings: VBoxContainer
var _invite: Label
var _copy: Button
var _start: Button
var _ready_button: Button
var _status: Label
var _chat: VBoxContainer
var _chat_scroll: ScrollContainer
var _chat_entry: LineEdit
var _preview: TextureRect
var _base: OptionButton
var _tie: OptionButton
var _hat: OptionButton
var _headset: CheckBox
var _settings_key: String = ""


func _ready() -> void:
	if not Net.active:
		SceneManager.goto.call_deferred(Net.MENU_SCENE)
		return
	SceneManager.place_subtitles()
	var background: ColorRect = ColorRect.new()
	background.color = Color("#123c4a")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var title: Label = UIKit.label("WinyOS — Corporate Networking Department  |  Lobby", 17, Color.WHITE)
	title.position = Vector2(12, 6)
	add_child(title)

	var players_box: VBoxContainer = _box(Rect2(8, 32, 300, 250), "Employees")
	_players = UIKit.vbox(3)
	players_box.add_child(_players)

	var look_box: VBoxContainer = _box(Rect2(8, 288, 300, 204), "Your appearance (cosmetic only)")
	var row: HBoxContainer = UIKit.hbox(8)
	look_box.add_child(row)
	_preview = UIKit.picture(null, Vector2(84, 112))
	row.add_child(_preview)
	var picks: VBoxContainer = UIKit.vbox(3)
	picks.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(picks)
	_base = _option(picks, "Base", Cosmetics.BASES)
	_tie = _option(picks, "Tie", Cosmetics.TIES)
	_hat = _option(picks, "Hat", Cosmetics.HATS)
	_headset = CheckBox.new()
	_headset.name = "Headset"
	_headset.text = "Headset"
	_headset.toggled.connect(func(_on: bool) -> void: _send_look())
	picks.add_child(_headset)
	_show_my_look()

	var settings_box: VBoxContainer = _box(Rect2(314, 32, 326, 370), "Session")
	var area: Array = UIKit.scroll_column(3)
	settings_box.add_child(area[0])
	_settings = area[1]

	var invite_box: VBoxContainer = _box(Rect2(314, 408, 326, 84), "Invite")
	_invite = UIKit.label("", 11, UIKit.INK, true)
	_invite.name = "Invite"
	_invite.custom_minimum_size.x = 300
	invite_box.add_child(_invite)
	_copy = UIKit.button("Copy Invite", func() -> void:
		DisplayServer.clipboard_set(Net.invite)
		_status.text = "Invite copied. Share the password separately.", Vector2(120, 22), 11)
	_copy.name = "CopyInvite"
	invite_box.add_child(_copy)

	var chat_box: VBoxContainer = _box(Rect2(646, 32, 306, 460), "Company chat")
	var chat_area: Array = UIKit.scroll_column(3)
	chat_box.add_child(chat_area[0])
	_chat_scroll = chat_area[0]
	_chat = chat_area[1]
	var chat_row: HBoxContainer = UIKit.hbox(4)
	chat_box.add_child(chat_row)
	_chat_entry = LineEdit.new()
	_chat_entry.name = "ChatEntry"
	_chat_entry.max_length = NetProtocol.MAX_TEXT
	_chat_entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_entry.placeholder_text = "Say something professional"
	_chat_entry.text_submitted.connect(func(_text: String) -> void: send_chat())
	chat_row.add_child(_chat_entry)
	var send: Button = UIKit.button("Send", send_chat, Vector2(50, 24), 11)
	send.name = "ChatSend"
	chat_row.add_child(send)

	var leave: Button = UIKit.button("Leave", leave_session, Vector2(100, 32))
	leave.name = "Leave"
	leave.position = Vector2(8, 500)
	add_child(leave)
	_status = UIKit.label("", 12, Color("#ffe27a"))
	_status.name = "Status"
	_status.position = Vector2(120, 508)
	add_child(_status)
	_ready_button = UIKit.button("I am ready", toggle_ready, Vector2(170, 32))
	_ready_button.name = "Ready"
	_ready_button.position = Vector2(606, 500)
	_ready_button.visible = not Net.is_host
	add_child(_ready_button)
	_start = UIKit.button("Start shift", start_game, Vector2(170, 32))
	_start.name = "Start"
	_start.position = Vector2(782, 500)
	_start.visible = Net.is_host
	add_child(_start)

	Net.roster_changed.connect(refresh)
	Net.chat_received.connect(_on_chat)
	Net.invite_changed.connect(refresh)
	Net.message.connect(_on_message)
	for entry: Dictionary in Net.chat_log:
		_on_chat(entry)
	AudioManager.play_music("menu")
	AudioManager.set_tension(0.0)
	refresh()


func _exit_tree() -> void:
	if Net.roster_changed.is_connected(refresh):
		Net.roster_changed.disconnect(refresh)
		Net.chat_received.disconnect(_on_chat)
		Net.invite_changed.disconnect(refresh)
		Net.message.disconnect(_on_message)


func _box(rect: Rect2, title: String) -> VBoxContainer:
	var frame: PanelContainer = UIKit.panel(UIKit.PAPER, UIKit.INK, 6)
	UIKit.place(frame, rect)
	frame.clip_contents = true
	add_child(frame)
	var column: VBoxContainer = UIKit.vbox(3)
	frame.add_child(column)
	column.add_child(UIKit.label(title, 12, UIKit.BLUE))
	return column


func _option(parent: Control, caption: String, rows: Array) -> OptionButton:
	var row: HBoxContainer = UIKit.hbox(4)
	parent.add_child(row)
	var label: Label = UIKit.label(caption, 11)
	label.custom_minimum_size.x = 34
	row.add_child(label)
	var pick: OptionButton = OptionButton.new()
	pick.name = caption
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.add_theme_font_size_override("font_size", 11)
	for entry: Array in rows:
		pick.add_item(entry[1])
	pick.item_selected.connect(func(_i: int) -> void: _send_look())
	row.add_child(pick)
	return pick


func _show_my_look() -> void:
	var choice: Dictionary = Net.my_choice
	_base.select(maxi(0, Cosmetics._ids(Cosmetics.BASES).find(choice.get("base", "winy"))))
	_tie.select(maxi(0, Cosmetics._ids(Cosmetics.TIES).find(choice.get("tie", ""))))
	_hat.select(maxi(0, Cosmetics._ids(Cosmetics.HATS).find(choice.get("hat", ""))))
	_headset.set_pressed_no_signal(bool(choice.get("headset", false)))
	_preview.texture = PortraitPainter.texture(Cosmetics.look(choice))


func _premium_locks() -> void:
	var owned: Array = Net.wallet.get("owned", [])
	for i: int in Cosmetics.TIES.size():
		var key: String = "tie:" + str(Cosmetics.TIES[i][0])
		_tie.set_item_disabled(i, Cosmetics.PREMIUM.has(key) and not owned.has(key))
	for i: int in Cosmetics.HATS.size():
		var key: String = "hat:" + str(Cosmetics.HATS[i][0])
		_hat.set_item_disabled(i, Cosmetics.PREMIUM.has(key) and not owned.has(key))


func _send_look() -> void:
	Net.my_choice = {"base": Cosmetics.BASES[_base.selected][0], "tie": Cosmetics.TIES[_tie.selected][0],
		"hat": Cosmetics.HATS[_hat.selected][0], "headset": _headset.button_pressed}
	Net.save_identity()
	_preview.texture = PortraitPainter.texture(Cosmetics.look(Net.my_choice))
	Net.send("lobby.look", {"look": Net.my_choice})


# ---------------------------------------------------------------- roster and settings

func refresh() -> void:
	if not is_inside_tree() or not Net.active:
		return
	UIKit.clear(_players)
	var ids: Array = Net.players.keys()
	ids.sort()
	var everyone_ready: bool = true
	for id: int in ids:
		var info: Dictionary = Net.players[id]
		if id != 1 and not bool(info["ready"]):
			everyone_ready = false
		var card: PanelContainer = UIKit.panel(Color.WHITE, UIKit.INK, 2)
		_players.add_child(card)
		var row: HBoxContainer = UIKit.hbox(5)
		card.add_child(row)
		row.add_child(UIKit.picture(PortraitPainter.texture(Cosmetics.look(info["choice"])), Vector2(30, 40)))
		var column: VBoxContainer = UIKit.vbox(0)
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(column)
		column.add_child(UIKit.label("%s%s" % [info["name"], " (you)" if id == Net.my_id else ""], 12, UIKit.BLUE))
		var state: String = "Host" if id == 1 else ("READY" if info["ready"] else "not ready")
		column.add_child(UIKit.label("%s   %s" % [state, "" if id == 1 else "%d ms" % int(info["ping"])], 11, UIKit.GOOD if info["ready"] or id == 1 else UIKit.INK))
		if Net.is_host and id != 1:
			var kick: Button = UIKit.button("Kick", Net.kick.bind(id), Vector2(40, 22), 10)
			kick.name = "Kick%d" % id
			row.add_child(kick)
	if not Compat.note().is_empty():
		var compat: Label = UIKit.label(Compat.note(), 11, UIKit.BAD, true)
		compat.name = "CompatNote"
		compat.custom_minimum_size.x = 200
		_players.add_child(compat)
	_invite.text = _invite_text()
	_copy.disabled = Net.invite.is_empty()
	_premium_locks()
	var mine: Dictionary = Net.players.get(Net.my_id, {})
	_ready_button.text = "Not ready" if bool(mine.get("ready", false)) else "I am ready"
	_start.disabled = not Net.is_host or ids.size() < 2 or not everyone_ready
	if Net.is_host:
		_status.text = "Waiting for at least one colleague." if ids.size() < 2 else ("" if everyone_ready else "Waiting for everyone to be ready.")
	_build_settings()


func _invite_text() -> String:
	var how: String = Net.METHOD_NAMES.get(Net.method, Net.method)
	if Net.invite.is_empty():
		if Net.method == "tunnel" and Net.is_host:
			return "%s: opening the tunnel, this can take half a minute..." % how if Net.tunnel.is_running() else "%s: the tunnel is not running." % how
		return "%s: no address to share. See Connection Diagnostics." % how
	return "%s:  %s" % [how, Net.invite]


## Rebuilt only when something in it changed, so open drop-downs stay open.
func _build_settings() -> void:
	var key: String = str(Net.lobby) + str(Net.is_host)
	if key == _settings_key:
		return
	_settings_key = key
	UIKit.clear(_settings)
	var lobby: Dictionary = Net.lobby
	var mode: String = str(lobby["mode"])
	var modes: Array = CoopData.MODES.duplicate(true)
	if Net.is_host and not Net.game.boss_unlocked(int(lobby["slot"])):
		modes[1][1] = "??? (locked)"
	_pick("Mode", "Mode", modes.map(func(row: Array) -> String: return row[1]), maxi(0, modes.map(func(row: Array) -> String: return row[0]).find(mode)),
		func(index: int) -> void:
			var chosen: String = CoopData.MODES[index][0]
			if chosen == "boss" and not Net.game.boss_unlocked(int(Net.lobby["slot"])):
				_status.text = "That opens once you have finished the last shift."
				_settings_key = ""
				_build_settings()
				return
			Net.update_lobby({"mode": chosen}))
	_pick("Difficulty", "Difficulty", Array(SettingsManager.DIFFICULTY_NAMES), int(lobby["difficulty"]),
		func(index: int) -> void: Net.update_lobby({"difficulty": index}))
	if mode != "showdown":
		var slots: Array = []
		for slot: int in range(1, CoopData.SLOTS + 1):
			slots.append(CoopData.summary(Net.data_folder, slot) if Net.is_host else "Slot %d" % slot)
		_pick("Save slot", "Slot", slots, int(lobby["slot"]) - 1, func(index: int) -> void:
			Net.update_lobby({"slot": index + 1})
			for id: int in Net.players:
				Net.game.send_lobby_wallet(id))
	if mode == "campaign":
		_check("Start this slot over (old file is kept as an archive)", "NewCampaign", bool(lobby["new_campaign"]),
			func(on: bool) -> void: Net.update_lobby({"new_campaign": on}))
	if mode == "showdown":
		_pick("Match length", "Minutes", ["1 minute", "3 minutes", "5 minutes", "10 minutes"], maxi(0, [1, 3, 5, 10].find(int(lobby["match_minutes"]))),
			func(index: int) -> void: Net.update_lobby({"match_minutes": [1, 3, 5, 10][index]}))
		_note("Everyone judges the same visitors in the same order. Campaign saves are not touched. Chat is muted during the match.")
	if mode == "boss":
		for row: Array in CoopData.BOSS_MODIFIERS:
			_check("%s - %s" % [row[1], row[2]], "Mod_" + str(row[0]), bool(lobby["modifiers"].get(row[0], false)),
				func(on: bool) -> void:
					var modifiers: Dictionary = (Net.lobby["modifiers"] as Dictionary).duplicate()
					modifiers[row[0]] = on
					Net.update_lobby({"modifiers": modifiers}))
	_pick("Sync rate", "Rate", ["10 per second (slow link)", "20 per second", "30 per second (LAN)"], maxi(0, [10, 20, 30].find(int(lobby["sync_rate"]))),
		func(index: int) -> void: Net.update_lobby({"sync_rate": [10, 20, 30][index]}))
	if not Net.is_host:
		_note("Only the host changes these.")


func _note(text: String) -> void:
	var label: Label = UIKit.label(text, 11, UIKit.TEAL, true)
	label.custom_minimum_size.x = 290
	_settings.add_child(label)


func _pick(caption: String, node_name: String, items: Array, selected: int, action: Callable) -> void:
	var row: HBoxContainer = UIKit.hbox(4)
	_settings.add_child(row)
	var label: Label = UIKit.label(caption, 11)
	label.custom_minimum_size.x = 76
	row.add_child(label)
	var pick: OptionButton = OptionButton.new()
	pick.name = node_name
	pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.add_theme_font_size_override("font_size", 11)
	pick.fit_to_longest_item = false
	pick.clip_text = true
	for item: String in items:
		pick.add_item(item)
	pick.select(selected)
	pick.disabled = not Net.is_host
	pick.item_selected.connect(action)
	row.add_child(pick)


func _check(caption: String, node_name: String, pressed: bool, action: Callable) -> void:
	var box: CheckBox = CheckBox.new()
	box.name = node_name
	box.text = caption
	box.clip_text = true
	box.custom_minimum_size.x = 290
	box.tooltip_text = caption
	box.add_theme_font_size_override("font_size", 11)
	box.set_pressed_no_signal(pressed)
	box.disabled = not Net.is_host
	box.toggled.connect(action)
	_settings.add_child(box)


# ---------------------------------------------------------------- actions

func toggle_ready() -> void:
	var mine: Dictionary = Net.players.get(Net.my_id, {})
	Net.send("lobby.ready", {"ready": not bool(mine.get("ready", false))})


func start_game() -> void:
	if not Net.is_host or Net.players.size() < 2:
		return
	var problem: String = Net.game.start()
	if not problem.is_empty():
		_status.text = problem


func send_chat() -> void:
	if not _chat_entry.text.strip_edges().is_empty():
		Net.send("chat", {"text": _chat_entry.text})
		_chat_entry.clear()


func _on_chat(entry: Dictionary) -> void:
	var label: Label = UIKit.label("%s: %s" % [entry["name"], entry["text"]], 11, UIKit.TEAL if int(entry["from"]) == 0 else UIKit.INK, true)
	label.custom_minimum_size.x = 276
	_chat.add_child(label)
	while _chat.get_child_count() > 60:
		var oldest: Node = _chat.get_child(0)
		_chat.remove_child(oldest)
		oldest.queue_free()
	_chat_scroll.set_deferred("scroll_vertical", 100000)


func _on_message(kind: String, _data: Dictionary) -> void:
	if kind == "wallet":
		_premium_locks()


func leave_session() -> void:
	Net.leave()
	SceneManager.goto(Net.MENU_SCENE)
