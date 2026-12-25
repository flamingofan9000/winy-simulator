extends "res://tests/test_runner.gd"
## Captures the main screens from a real window for visual checking.
## Run: godot --path . --audio-driver Dummy res://tests/screenshots.tscn -- --testmode --out=C:/somewhere

var out: String = "user://shots"


func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	SaveManager.data = SaveManager.default_data()
	SettingsManager.set_value("display_mode", "windowed", false)
	await _office_shots()
	await _day16_shots()
	for line: String in catcher.errors:
		print("ERR ", line)
	print("SHOTS DONE")
	AudioManager.stop_all()
	get_tree().quit()


func _shot(name: String, settle: float = 0.6) -> void:
	await _seconds(settle)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("shot ", name)


func _office_shots() -> void:
	GameManager.campaign = {}
	var menu: Node = await _open(GameManager.MENU_SCENE)
	await _shot("01_menu", 1.0)
	_press(menu, "Settings")
	await _shot("02_settings")

	_fresh_campaign(1, 1)
	var office: Node = await _open(GameManager.OFFICE_SCENE)
	await _shot("03_day1_memo")
	_press(office.modal, "Choice0")
	await _shot("04_day1_tutorial", 1.5)
	office.end_tutorial()
	_press(office, "IdCard")
	office.desktop.open_app("database")
	await _shot("05_card_database")
	_press(office, "Manual")
	await _shot("06_manual")

	_fresh_campaign(1, 11)
	GameManager.campaign["money"] = 900
	office = await _open(GameManager.OFFICE_SCENE)
	_press(office.modal, "Choice0")
	await _seconds(1.0)
	office.end_tutorial()
	_press(office, "SignPad")
	office.desktop.open_app("cameras")
	await _shot("07_day11_signature_cameras", 1.5)
	office.desktop.windows.close_all()
	office.papers.close_all()
	_press(office, "Intercom")
	office.ask("lunch")
	office.inspect("tie")
	office.desktop.open_app("scanner").content.call("scan", "thumb")
	await _shot("08_intercom_scanner", 2.5)
	office.desktop.windows.close_all()
	office.papers.close_all()
	office.desktop.open_app("store")
	office.desktop.open_app("evidence")
	await _shot("09_store_evidence")
	office.desktop.windows.close_all()
	office.show_event(Catalog.event(Catalog.EVENT_IDS[0]))
	await _shot("10_event")

	_fresh_campaign(1, 2)
	office = await _open(GameManager.OFFICE_SCENE)
	await _play_day(office, true)
	await _shot("11_report", 1.0)

	_fresh_campaign(1, 15)
	office = await _open(GameManager.OFFICE_SCENE)
	await _play_day(office)
	await _shot("12_incident")
	office.incident.show_claimants()
	await _shot("13_claimants")
	office.close_modal()

	var ending: Node = await _open(GameManager.ENDING_SCENE, {"ending": "real_winy", "then": "menu"})
	await _shot("14_ending", 1.5)


func _day16_shots() -> void:
	_fresh_campaign(1, 16)
	var day16: Node = await _open_day16({"awaken": false})
	day16.pace = 1.0
	await _shot("20_office_3d", 1.5)
	var map: HeadquartersMap = day16.map
	var player: FpsPlayer = day16.player
	day16.start_intro()
	(map.doors["office_hall"] as HQDoor).open()
	player.global_position = map.cell_center(Vector2i(9, 18))
	player.face(map.cell_center(Vector2i(10, 9)))
	await _shot("21_intro", 1.0)
	player.max_health = 100000.0
	player.health = 100000.0
	day16.boss.state = RinyBoss.State.DORMANT
	day16.boss.global_position = player.global_position + player.forward() * 3.0
	day16.call("_give_stapler", 20)
	day16.boss.state = RinyBoss.State.CHASE
	day16.boss.begin_attack("slash")
	await _shot("22_windup", 0.35)
	day16.state = "fight"
	player.global_position = map.cell_center(Vector2i(10, 12))
	day16.boss.take_damage(100000.0)
	await _until(func() -> bool: return day16.state == "fight" and day16.boss.phase == 2, 12.0)
	day16.boss.state = RinyBoss.State.DORMANT
	player.global_position = map.cell_center(Vector2i(16, 18))
	player.face(map.cell_center(Vector2i(16, 12)))
	day16.boss.global_position = player.global_position + player.forward() * 5.0
	day16.call("_spawn_decoys")
	await _shot("23_phase2_cubicles", 0.8)
	day16.call("_clear_hostiles")
	player.global_position = map.cell_center(Vector2i(2, 6))
	player.face((map.terminals["security"] as HQTerminal).global_position)
	await _shot("24_terminal", 1.0)
	day16.boss.state = RinyBoss.State.CHASE
	day16.boss.take_damage(100000.0)
	await _until(func() -> bool: return day16.state == "fight" and day16.boss.phase == 3, 12.0)
	day16.boss.state = RinyBoss.State.DORMANT
	player.global_position = map.cell_center(Vector2i(16, 10))
	player.face(map.cell_center(Vector2i(16, 4)))
	day16.boss.global_position = player.global_position + player.forward() * 6.0
	await _shot("25_phase3_server", 1.0)
	player.global_position = map.cell_center(Vector2i(25, 14))
	player.face(map.cell_center(Vector2i(29, 12)))
	await _shot("26_lab", 1.0)
	player.damaged.disconnect(day16._on_damaged)
	player.max_health = 100.0
	player.health = 1.0
	player.take_damage(50.0, player.global_position + player.forward())
	await _shot("27_death", 1.0)

	_fresh_campaign(1, 16)
	day16 = await _open_day16({"awaken": true})
	day16.pace = 1.0
	await _shot("28_awaken", 3.0)
	day16.state = "victory"
	day16.pace = 0.1
	day16.start_finale()
	await _until(func() -> bool: return day16.finale.find_child("ClockOut", true, false) != null, 30.0)
	await _shot("29_finale")
