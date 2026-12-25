extends "res://tests/test_runner.gd"
## Drives the multiplayer menu and lobby through their real buttons in a real
## window and captures what they look like. Needs one client bot beside it:
##   godot --path . --audio-driver Dummy res://tests/mp_screens.tscn -- --testmode --netprofile=ui --out=<folder> --port=N
##   godot --headless --path . res://tests/mp_bot.tscn -- --testmode --netprofile=c1 --role=client --scenario=flow --behaviour=idle --port=N

var out: String = "user://mp_shots"


func _run() -> void:
	var port: int = 25100
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
		if argument.begins_with("--port="):
			port = argument.trim_prefix("--port=").to_int()
	DirAccess.make_dir_recursive_absolute(out)
	for name: String in DirAccess.get_files_at(Net.data_folder):
		DirAccess.remove_absolute(Net.data_folder.path_join(name))
	SaveManager.data = SaveManager.default_data()
	SettingsManager.set_value("display_mode", "windowed", false)
	if OS.get_cmdline_user_args().has("--join"):
		await _join(port)
		_finish()
		return
	await _menus(port)
	await _lobby()
	await _office()
	await _headquarters()
	_finish()


func _finish() -> void:
	for line: String in catcher.errors:
		failures.append(line)
	Net.leave()
	for line: String in failures:
		print("FAIL ", line)
	print("SCREENS DONE passed=%d failed=%d" % [passed, failures.size()])
	AudioManager.stop_all()
	await _seconds(0.3)
	get_tree().quit(0 if failures.is_empty() else 1)


func _shot(name: String, settle: float = 0.7) -> void:
	await _seconds(settle)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("shot ", name)


## The second player, using only the menu and lobby buttons.
func _join(port: int) -> void:
	await _open(GameManager.MENU_SCENE)
	_press(_current(), "Multiplayer")
	var menu: Node = await _at("MultiplayerMenu")
	_press(menu, "Join")
	await _frames(3)
	_set_field(menu, "PlayerName", "Tiny")
	_set_field(menu, "Address", "127.0.0.1:%d" % port)
	_set_field(menu, "Password", "teamwork1")
	await _shot("30_join_form")
	await _hits(menu, "Connect")
	# The host is still walking through its own menus, so ask until it answers.
	for attempt: int in 8:
		_press(menu, "Connect")
		await _until(func() -> bool: return (_current() != null and _current().name == "Lobby") or (not Net.active), 20.0)
		if _current() != null and _current().name == "Lobby":
			break
		if menu.overlay != null:
			menu.overlay.queue_free()
			menu.overlay = null
		await _seconds(2.0)
	var lobby: Node = await _at("Lobby", 30.0)
	await _hits(lobby, "Ready")
	_press(lobby, "Ready")
	await _shot("31_join_lobby", 1.5)
	await _at("CoopOffice", 90.0)
	await _shot("32_join_office", 1.5)
	await _until(func() -> bool: return _current() != null and _current().name == "Lobby", 90.0)
	await _frames(10)
	_press(_current(), "Ready")
	# Stay until the host walks everyone through the rest and closes the session.
	await _until(func() -> bool: return _current() != null and _current().name == "CoopDay16", 120.0)
	check(_current().name == "CoopDay16", "the joiner followed the host into the headquarters")
	await _shot("33_join_headquarters", 2.0)
	# A fallen colleague is put into the lobby for the next round too.
	var here: Node = _current()
	await _until(func() -> bool: return here.state == "fight", 60.0)
	await _shot("34_join_boss", 1.0)
	await _until(func() -> bool: return not Net.active, 60.0)


func _current() -> Node:
	return get_tree().current_scene


func _at(name: String, limit: float = 30.0) -> Node:
	await _until(func() -> bool: return _current() != null and _current().name == name and not SceneManager.busy, limit)
	check(_current() != null and _current().name == name, "reached %s" % name)
	await _frames(3)
	return _current()


func _set_field(root: Node, name: String, value: String) -> void:
	var entry: LineEdit = root.find_child(name, true, false) as LineEdit
	if check(entry != null, "field %s exists" % name):
		entry.text = value


func _menus(port: int) -> void:
	await _open(GameManager.MENU_SCENE)
	await _shot("01_main_menu", 1.0)
	await _hits(_current(), "Multiplayer")
	_press(_current(), "Multiplayer")
	var menu: Node = await _at("MultiplayerMenu")
	await _shot("02_multiplayer_menu")
	for entry: Array in [["HostTailscale", "03_host_tailscale"], ["HostTunnel", "04_host_tunnel"], ["Join", "05_join"], ["Diagnostics", "06_diagnostics"]]:
		await _hits(menu, entry[0])
		_press(menu, entry[0])
		await _shot(entry[1], 3.0)
	_press(menu, "HostLan")
	await _frames(3)
	_set_field(menu, "PlayerName", "Winy")
	_set_field(menu, "Port", str(port))
	_set_field(menu, "Password", "teamwork1")
	await _shot("07_host_lan")
	await _hits(menu, "Create")
	_press(menu, "Create")


func _everyone_ready() -> bool:
	return Net.players.size() == 2 and Net.players.keys().all(func(id: int) -> bool: return id == 1 or bool(Net.players[id]["ready"]))


func _lobby() -> void:
	var lobby: Node = await _at("Lobby")
	await _until(_everyone_ready, 60.0)
	check(_everyone_ready(), "a colleague joined and readied")
	await _shot("08_lobby", 1.0)
	for name: String in ["CopyInvite", "ChatSend", "Leave", "Start"]:
		await _hits(lobby, name)
	_set_field(lobby, "ChatEntry", "Management has noticed this conversation.")
	_press(lobby, "ChatSend")
	await _shot("09_lobby_chat")
	_press(lobby, "Start")


func _office() -> void:
	var office: Node = await _at("CoopOffice")
	await _shot("10_coop_memo")
	if office.modal != null:
		_press(office.modal, "Choice0")
	await _seconds(1.5)
	office.end_tutorial()
	await _shot("11_coop_booth", 1.5)
	var index: int = 12
	for app: String in ["messenger", "board", "monitor", "transfers", "mplog", "store"]:
		office.desktop.windows.close_all()
		office.desktop.open_app(app)
		await _shot("%d_app_%s" % [index, app], 1.0)
		index += 1
	office.desktop.windows.close_all()


func _headquarters() -> void:
	Net.game.return_to_lobby()
	await _at("Lobby")
	var saved: Dictionary = CoopData.new_save(0)
	saved["campaign"]["day"] = 16
	CoopData.write(CoopData.slot_path(Net.data_folder, 1), saved)
	Net.update_lobby({"mode": "campaign", "difficulty": 0, "slot": 1, "new_campaign": false})
	await _until(_everyone_ready, 30.0)
	check(_everyone_ready(), "the colleague readied again")
	# The button follows the roster a frame or two later.
	await _frames(10)
	_press(_current(), "Start")
	var here: Node = await _at("CoopDay16")
	here.pace = 0.2
	await _until(func() -> bool: return here.actors.size() == 2 and here.state == "explore", 30.0)
	var other: int = 0
	for id: int in Net.players:
		if id != 1:
			other = id
	var mate: FpsPlayer = here.actors[other]
	# The joiner stays where they are; step back and turn to look at them.
	here.player.global_position = mate.global_position + Vector3(-2.6, 0.0, 0.0)
	here.player.rotation.y = -PI / 2
	await _shot("20_hq_colleague", 1.2)
	mate.take_damage(10000.0, mate.global_position + Vector3(1, 0, 0))
	await _shot("21_hq_downed", 1.2)
	here._revive(other, 1)
	here.start_intro()
	await _until(func() -> bool: return here.state == "fight", 20.0)
	for actor: FpsPlayer in here.actors.values():
		actor.damage_taken_scale = 0.05
	var riny: RinyBoss = here.boss
	here.player.global_position = riny.global_position + Vector3(-5.0, 0.0, 0.0)
	here.player.rotation.y = -PI / 2
	await _shot("22_hq_boss", 0.8)
	here._enter_phase(3)
	await _shot("23_hq_phase3", 3.5)
