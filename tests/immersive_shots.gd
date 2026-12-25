extends "res://tests/screenshots.gd"
## Captures Immersive mode from a real window.
## Run: godot --path . --audio-driver Dummy res://tests/immersive_shots.tscn -- --testmode --out=C:/somewhere


func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			out = argument.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	SaveManager.data = SaveManager.default_data()
	SettingsManager.set_value("display_mode", "windowed", false)
	await _immersive_shots()
	for line: String in catcher.errors:
		print("ERR ", line)
	print("SHOTS DONE")
	AudioManager.stop_all()
	get_tree().quit()


func _hq(act: String) -> Node:
	Presentation.choose("immersive")
	var hq: Node = await _open(Presentation.HQ_SCENE, {"act": act})
	await _physics(5)
	return hq


func _stand(hq: Node, cell: Vector2, toward: Vector2, pitch: float = 0.0) -> void:
	hq.player.global_position = Vector3(cell.x * 3.0, 0, cell.y * 3.0)
	hq.player.face(Vector3(toward.x * 3.0, 0, toward.y * 3.0))
	hq.player.camera.rotation.x = pitch


func _immersive_shots() -> void:
	var select: Node = await _open(Presentation.SELECT_SCENE, {"force": true})
	await _shot("i00_select", 0.8)

	GameManager.campaign = {}
	var hq: Node = await _hq("menu")
	await _shot("i01_reception_spawn", 1.5)
	_stand(hq, Vector2(7.5, 21.0), Vector2(3.0, 16.0))
	await _shot("i02_reception_desk")
	_stand(hq, Vector2(4.5, 19.0), Vector2(4.5, 15.0), 0.05)
	await _shot("i03_reception_north")
	_stand(hq, Vector2(2.5, 18.0), Vector2(1.0, 16.5))
	await _shot("i04_settings_terminal")
	_stand(hq, Vector2(14.0, 17.5), Vector2(15.0, 13.0), 0.08)
	await _shot("i05_museum")
	hq.open_directory()
	await _shot("i06_directory")
	hq.close_panel()

	_fresh_campaign(1, 2)
	hq = await _hq("day")
	await _shot("i07_exterior", 1.2)
	_stand(hq, Vector2(-5.0, 9.0), Vector2(1.0, -1.0), 0.25)
	await _shot("i08_exterior_wide")
	hq.load_floor("G")
	hq.elevator.park("G", true)
	_stand(hq, Vector2(9.3, 20.5), Vector2(12.0, 20.5))
	await _shot("i09_elevator_doors", 1.0)
	hq.player.global_position = Vector3(Elevator.DOOR_X + 0.6, 0, Elevator.Z0 + 0.7)
	hq.player.face(Vector3(Elevator.DOOR_X + 3.0, 0, Elevator.Z0 + 2.4))
	await _shot("i10_elevator_inside", 0.4)

	hq.load_floor("1")
	hq.elevator.park("1")
	_stand(hq, Vector2(9.5, 20.5), Vector2(4.0, 20.5))
	await _shot("i11_verification_hall", 0.8)
	hq.quick_start()
	await _seconds(0.5)
	await _shot("i12_desk_memo")
	_press(hq.office.modal, "Choice0")
	hq.office.end_tutorial()
	await _until(func() -> bool: return not hq.office.busy, 10.0)
	await _shot("i13_desk_visitor", 1.0)
	hq.booth.cycle(1)
	hq.booth.cycle(1)
	await _shot("i14_desk_keyboard_focus", 0.3)
	hq.booth.use("card")
	await _shot("i15_desk_id_card", 0.6)
	hq.office.papers.close_all()
	hq.booth.use("scanner")
	await _shot("i16_monitor_scanner", 2.0)
	hq.office.desktop.windows.close_all()
	hq.office.desktop.open_app("database")
	await _shot("i17_monitor_database")
	hq.booth.close_computer()
	await _shot("i18_desk_monitor_off_focus", 0.5)
	hq.booth.request_break()
	await _shot("i19_on_break", 0.6)
	_stand(hq, Vector2(7.5, 19.0), Vector2(5.5, 20.5), -0.15)
	await _shot("i20_on_break_from_hall", 0.4)

	for shot: Array in [["2", Vector2(9.5, 20.5), Vector2(3.0, 18.0), "i21_break_room"], ["3", Vector2(9.5, 20.5), Vector2(4.0, 12.0), "i22_security"],
			["4", Vector2(9.5, 20.5), Vector2(4.0, 16.0), "i23_research"], ["5", Vector2(9.5, 20.5), Vector2(3.0, 15.0), "i24_executive"], ["B", Vector2(9.5, 20.5), Vector2(3.0, 17.0), "i25_archives"]]:
		hq.load_floor(shot[0])
		hq.elevator.park(shot[0])
		_stand(hq, shot[1], shot[2])
		await _shot(shot[3], 0.8)
	hq.load_floor("2")
	var mirror: HQMirror = hq.mirror
	hq.player.global_position = mirror.global_position + Vector3(-1.5, -1.55, 0.15)
	hq.player.face(mirror.global_position)
	await _shot("i26_mirror", 1.5)
	await _shot("i27_mirror_thought", 7.0)

	_fresh_campaign(1, 14)
	hq = await _hq("day")
	await _shot("i28_day14_outside", 1.0)
	hq.load_floor("1")
	_stand(hq, Vector2(9.5, 20.5), Vector2(4.0, 20.5))
	await _shot("i29_day14_floor1", 1.0)

	_fresh_campaign(1, 16)
	GameManager.set_story_flag("lockout_pending", 1)
	hq = await _hq("lockout")
	hq.load_floor("G")
	_stand(hq, Vector2(7.5, 21.0), Vector2(3.0, 16.0))
	await _shot("i30_lockout_reception", 1.0)
	hq._lockout_summon()
	_stand(hq, Vector2(9.3, 20.5), Vector2(12.0, 20.5))
	await _shot("i31_management_elevator", 1.5)

	_fresh_campaign(1, 16)
	Presentation.choose("immersive")
	var day16: Node = await _open(Presentation.DAY16_SCENE, {"awaken": true})
	day16.pace = 0.05
	await _until(func() -> bool: return day16.state == "explore", 15.0)
	await _shot("i32_day16_desk", 0.8)
	day16.player.global_position = day16.map.cell_center(Vector2i(10, 14))
	day16.player.face(day16.map.cell_center(Vector2i(10, 2)))
	await _shot("i33_day16_hall", 0.8)
