extends "res://tests/test_runner.gd"
## The Hollow One and the chase it starts.
## Run: godot --headless --path . res://tests/hunt_runner.tscn -- --testmode


func _run() -> void:
	for suffix: String in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute("user://test_winy_save.json" + suffix)
	SaveManager.data = SaveManager.default_data()
	group = "hunt"
	_test_rules()
	_test_visitor()
	await _test_desk()
	_test_hold_rules()
	await _test_hold_desk()
	await _test_classic_menu()
	for error: String in catcher.errors:
		check(false, "engine error: " + error)
	print("RESULT passed=%d failed=%d" % [passed, failures.size()])
	for line: String in failures:
		print("  FAIL ", line)
	AudioManager.stop_all()
	await _frames(3)
	get_tree().quit(0 if failures.is_empty() else 1)


## `skill` 0 stands still; 1 watches it, saves the torch and steps aside.
func _play(seed_value: int, skill: int) -> Array:
	var sim: HuntSim = HuntSim.new(seed_value)
	var dodge: float = 0.0
	var side: float = 1.0
	while sim.over == "" and sim.time < 70.0:
		var delta: float = 1.0 / 30.0
		if skill > 0:
			var to: Vector2 = sim.monster - sim.player
			if sim.state != "wait":
				# A person takes a moment to turn around.
				var want: float = atan2(-to.x, -to.y)
				sim.yaw = rotate_toward(sim.yaw, want, 3.5 * delta)
			sim.wants_torch = sim.state == "stalk"
			if sim.state == "scream" or sim.state == "lunge":
				if dodge <= 0.0:
					side = 1.0 if HuntSim.walkable(sim.player + to.normalized().orthogonal() * 3.0).distance_to(sim.player) > 2.0 else -1.0
				dodge = 1.0
			if dodge > 0.0 and sim.state != "scream":
				dodge -= delta
				sim.player = HuntSim.walkable(sim.player + to.normalized().orthogonal() * side * HuntSim.RUN * delta)
		sim.step(delta)
	return [sim.over, sim.time, sim.health]


func _test_rules() -> void:
	var idle_caught: int = 0
	var played_survived: int = 0
	var shortest: float = 99.0
	for seed_value: int in range(1, 41):
		var idle: Array = _play(seed_value, 0)
		idle_caught += 1 if idle[0] == "caught" else 0
		shortest = minf(shortest, float(idle[1]))
		played_survived += 1 if _play(seed_value, 1)[0] == "survived" else 0
	print("  idle caught %d/40 (fastest %.0f s), careful player survives %d/40" % [idle_caught, shortest, played_survived])
	check(idle_caught >= 38, "standing still gets you caught")
	check(played_survived >= 28, "a careful player usually survives")
	check(shortest > 8.0, "nobody dies in the first few seconds")
	var sim: HuntSim = HuntSim.new(3)
	sim.state = "stalk"
	sim.monster = Vector2(0, -3)
	sim.yaw = 0.0
	check(sim.lit(), "the torch finds what is in front of you")
	sim.yaw = PI
	check(not sim.lit(), "and not what is behind you")
	sim.monster = Vector2(0, -8)
	sim.yaw = 0.0
	check(not sim.lit(), "a pillar blocks the light")
	check(HuntSim.walkable(Vector2(100, -100)).x <= HuntSim.HALF, "the walls hold")


func _test_visitor() -> void:
	var database: Dictionary = Catalog.database()
	check(not database.has("hollow"), "it is not in the employee database")
	var list: Array = ["winy", "riny", "winy"]
	check(not EncounterGenerator.add_hollow(list, Catalog.day(3), 1, 0), "not before day four")
	check(EncounterGenerator.add_hollow(list, Catalog.day(6), 1, 0) and list == ["winy", "hollow", "winy"], "certain the first time, in place of a Riny")
	var days: int = 0
	for seed_value: int in 200:
		days += 1 if EncounterGenerator.add_hollow(["riny"], Catalog.day(9), seed_value, 6) else 0
	check(days > 50 and days < 110, "only some days afterwards (%d of 200)" % days)
	for day_number: int in range(4, 16):
		for difficulty: int in 3:
			var rng: RandomNumberGenerator = RandomNumberGenerator.new()
			rng.seed = day_number * 10 + difficulty
			var visitor: Encounter = EncounterGenerator.generate(Catalog.day(day_number), "hollow", rng, {"difficulty": difficulty, "upgrades": [], "learning": {}, "history": []})
			check(visitor.truth == "shoot" and EncounterSolver.solve(visitor, database)["verdict"] == "shoot", "day %d: the rules say shoot it" % day_number)
			check(bool(visitor.look.get("hollow", false)), "day %d: it looks wrong" % day_number)


func _show_hollow() -> Node:
	_fresh_campaign(1, 6)
	var office: Node = await _open(GameManager.OFFICE_SCENE)
	_press(office.modal, "Choice0")
	office.pace = 0.02
	office.end_tutorial()
	await _until(func() -> bool: return not office.busy and office.session.current() != null, 10.0)
	office.session.queued.append({"id": "hollow"})
	office.session.dismiss()
	office.next_visitor()
	await _frames(3)
	return office


func _test_desk() -> void:
	var office: Node = await _show_hollow()
	check(office.session.current().character_id == "hollow", "it is at the window")
	check((office.find_child("Gun", true, false) as Button).visible, "the gun is out for it")
	_press(office, "Gun")
	check(office.selected_stamp == "gun" and StampCursor.current == "gun", "the pointer becomes a sight")
	_press(office.visitor_view, "Spot_gun")
	await _seconds(0.5)
	check(office.hunt == null and int(office.session.report["correct"]) == 1, "shooting it ends it")
	check(StampCursor.current.is_empty(), "and the gun is put away")

	office = await _show_hollow()
	check(office.visitor_view.visitor.look.get("revealed", false) == false, "it arrives looking like Winy")
	office.session.queued.append({"id": "winy", "hold": false})
	office.session.dismiss()
	office.next_visitor()
	await _frames(3)
	check((office.find_child("Gun", true, false) as Button).visible, "the gun is there for an ordinary visitor too, so it gives nothing away")
	var funds: int = GameManager.money()
	office.decide("shoot")
	await _seconds(0.5)
	check(office.hunt == null and int(office.session.report["wrong"]) == 1 and GameManager.money() <= funds - 65, "shooting a real person costs dearly")

	office = await _show_hollow()
	office.decide("riny")
	check(await _until(func() -> bool: return office.hunt != null, 5.0), "a RINY stamp no longer works on it")

	office = await _show_hollow()
	var money: int = GameManager.money()
	office.decide("winy")
	check(await _until(func() -> bool: return office.hunt != null, 5.0), "any other stamp starts the chase")
	var hunt: HuntView = office.hunt
	await _frames(5)
	check(hunt.screen == "intro", "it explains itself first")
	_press(hunt, "HuntButton")
	await _frames(5)
	check(hunt.screen == "playing" and office.busy, "the desk waits")
	hunt.sim.health = 1
	hunt.sim.state = "lunge"
	hunt.sim.monster = hunt.sim.player + Vector2(0.3, 0)
	await _frames(5)
	check(hunt.screen == "dead", "one more hit and it has you")
	var after_death: int = GameManager.money()
	await _seconds(1.5)
	_press(hunt, "HuntButton")
	await _frames(3)
	check(hunt.screen == "playing" and hunt.sim.health == HuntSim.HEALTH, "you can get up and try again")
	check(after_death < money, "being caught costs money")
	hunt.sim.time = HuntSim.SURVIVE - 0.05
	check(await _until(func() -> bool: return office.hunt == null, 8.0), "surviving ends the chase")
	check(GameManager.money() == after_death + 75, "with hazard pay")
	check(await _until(func() -> bool: return not office.busy or office.modal != null, 8.0), "and the shift carries on")
	check(office.session.current() == null or office.session.current().character_id != "hollow", "with someone else at the window")


func _test_hold_rules() -> void:
	var database: Dictionary = Catalog.database()
	var held: int = 0
	var fooled: int = 0
	var total: int = 0
	for seed_value: int in 200:
		for who: String in ["winy", "riny"]:
			var rng: RandomNumberGenerator = RandomNumberGenerator.new()
			rng.seed = seed_value * 7 + who.length()
			var day: DayDefinition = Catalog.day(2 + seed_value % 14)
			var visitor: Encounter = EncounterGenerator.generate(day, who, rng, {"difficulty": seed_value % 3, "upgrades": [], "learning": {}, "history": []})
			total += 1
			if visitor.hold.is_empty():
				continue
			held += 1
			if EncounterSolver.solve(visitor, database)["verdict"] != visitor.truth:
				fooled += 1
			if who == "riny" and (not EncounterSolver.forgeries(visitor, database).is_empty() or str(visitor.answers["phrase"]).contains(str(visitor.hold["phrase"]))):
				fooled += 1
			if who == "winy" and not str(visitor.answers["phrase"]).contains(str(visitor.hold["phrase"])):
				fooled += 1
	check(held > total / 5 and held < total / 2, "some Winys and Rinys are held, not all (%d of %d)" % [held, total])
	check(fooled == 0, "the pass-phrase alone settles every held case (%d wrong)" % fooled)
	var first: RandomNumberGenerator = RandomNumberGenerator.new()
	var none: bool = true
	for seed_value: int in 60:
		first.seed = seed_value
		none = none and EncounterGenerator.generate(Catalog.day(1), "riny", first, {"difficulty": 1, "upgrades": [], "learning": {}, "history": []}).hold.is_empty()
	check(none, "nobody is held on the first day")


func _test_hold_desk() -> void:
	_fresh_campaign(1, 6)
	var office: Node = await _open(GameManager.OFFICE_SCENE)
	_press(office.modal, "Choice0")
	office.pace = 0.02
	office.end_tutorial()
	await _until(func() -> bool: return not office.busy and office.session.current() != null, 10.0)
	office.session.queued.append({"id": "riny", "hold": true})
	office.session.dismiss()
	office.next_visitor()
	await _frames(3)
	var visitor: Encounter = office.session.current()
	check(not visitor.hold.is_empty() and office._form_mark.text == "HOLD", "the form says HOLD")
	office.decide("riny")
	await _frames(2)
	check(not office.busy and office.session.current() == visitor, "no stamp goes down yet")
	office.desktop.open_app("database")
	await _frames(3)
	_press(office.desktop, "Reveal")
	await _frames(2)
	check(visitor.checked.has("lookup"), "the computer shows the pass-phrase")
	office.decide("riny")
	check(not office.busy, "the intercom is still to do")
	office.open_intercom()
	await _frames(3)
	_press(office.papers, "Ask_phrase")
	await _frames(2)
	check(visitor.asked.has("phrase") and office.visitor_view._speech.text.contains(str(visitor.answers["phrase"])), "they answer on the intercom")
	office.open_manual()
	office.scan("thumb")
	check(await _until(func() -> bool: return visitor.checked.has("thumb") and not office.busy, 8.0), "the thumb is scanned")
	check(visitor.missing_checks().is_empty(), "everything asked for is done")
	office.decide("riny")
	await _frames(2)
	check(int(office.session.report["correct"]) == 1 and int(office.session.report["wrong"]) == 0, "then the stamp counts")


## MENU belongs to 3D and to hosts, not to the flat solo desk.
func _test_classic_menu() -> void:
	_fresh_campaign(1, 2)
	await _open(GameManager.OFFICE_SCENE)
	for down: bool in [true, false]:
		for keycode: Key in [KEY_1, KEY_2, KEY_9, KEY_3]:
			var event: InputEventKey = InputEventKey.new()
			event.keycode = keycode
			event.physical_keycode = keycode
			event.pressed = down
			Input.parse_input_event(event)
		await _seconds(0.1)
	check(get_tree().get_first_node_in_group("admin_menu") == null, "no MENU in a classic solo game")
