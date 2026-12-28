extends Node
## One automated player. Run several processes at once with tests/mp_run.sh:
##   godot --headless --path . res://tests/mp_bot.tscn -- --testmode --netprofile=host --role=host --scenario=flow
## Every instance uses its own test save folder; the player's files are never touched.

class ErrorCatcher extends Logger:
	var errors: Array[String] = []
	var _lock: Mutex = Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		_lock.lock()
		errors.append("%s:%d %s %s (%s)" % [file, line, code, rationale, function])
		_lock.unlock()


const PASSWORD: String = "teamwork1"

var catcher: ErrorCatcher = ErrorCatcher.new()
var role: String = "client"
var scenario: String = "flow"
var behaviour: String = ""
var method: String = "lan"
var expected: int = 2
var port: int = 24990
var passed: int = 0
var failed: int = 0
var autoplay: bool = true
var seen: Dictionary = {"money": 0, "day": 0, "board": 0, "results": 0, "right": 0, "upgrades": [], "screens": []}
var notices: Array[String] = []
var received: Dictionary = {}

var _scene_done: Dictionary = {}
var _did: Dictionary = {}
var _cool: float = 0.0


func _arg(name: String, fallback: String) -> String:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--%s=" % name):
			return argument.trim_prefix("--%s=" % name)
	return fallback


func _ready() -> void:
	if not OS.get_cmdline_user_args().has("--testmode"):
		printerr("Run with -- --testmode.")
		get_tree().quit(2)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	OS.add_logger(catcher)
	role = _arg("role", "client")
	scenario = _arg("scenario", "flow")
	behaviour = _arg("behaviour", "")
	method = _arg("method", "lan")
	expected = _arg("players", "2").to_int()
	port = _arg("port", "24990").to_int()
	_detach.call_deferred()


func _detach() -> void:
	var root: Window = get_tree().root
	get_parent().remove_child(self)
	root.add_child(self)
	get_tree().current_scene = null
	Net.message.connect(_on_message)
	SceneManager.scene_changed.connect(func() -> void:
		var scene: Node = get_tree().current_scene
		if scene != null:
			seen["screens"].append(scene.name))
	if role == "host":
		await _host_run()
	else:
		await _client_run()


func check(ok: bool, text: String) -> void:
	if ok:
		passed += 1
		print("  ok   ", text)
	else:
		failed += 1
		print("  FAIL ", text)


func wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func until(condition: Callable, seconds: float, what: String) -> bool:
	var deadline: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			check(false, "timed out waiting for " + what)
			return false
		await get_tree().process_frame
	return true


func scene() -> Node:
	return get_tree().current_scene


func scene_is(name: String) -> bool:
	return scene() != null and scene().name == name


func finish() -> void:
	var unique: Array[String] = []
	for error: String in catcher.errors:
		if not unique.has(error):
			unique.append(error)
	for error: String in unique:
		check(false, "engine error: " + error)
	print("BOT %s DONE passed=%d failed=%d" % [_arg("netprofile", role), passed, failed])
	AudioManager.stop_all()
	await wait(0.2)
	get_tree().quit(0 if failed == 0 else 1)


func _on_message(kind: String, data: Dictionary) -> void:
	received[kind] = int(received.get(kind, 0)) + 1
	match kind:
		"notice":
			notices.append(str(data["text"]))
		"file.requested":
			Net.send("file.send", {"owner": int(data["owner"])})
		"help.open":
			var theirs: Encounter = NetProtocol.unpack_visitor(data["visitor"])
			var advice: String = str(EncounterSolver.solve(theirs, Catalog.database())["verdict"])
			Net.send("help.suggest", {"owner": int(data["owner"]), "stamp": advice if advice != "unknown" else "winy"})
		"desk.result":
			seen["results"] += 1
			if bool(data["correct"]):
				seen["right"] += 1


func _process(delta: float) -> void:
	if Net.active and Net.online and GameManager.coop:
		seen["money"] = GameManager.money()
		seen["day"] = GameManager.day()
		seen["upgrades"] = (GameManager.campaign.get("upgrades", []) as Array).duplicate()
		seen["board"] = Net.board.size()
	_cool -= delta
	if autoplay and _cool <= 0.0:
		_cool = 0.1
		_play()


# ---------------------------------------------------------------- the autoplayer

func _press(root: Node, node_name: String) -> bool:
	var button: Button = root.find_child(node_name, true, false) as Button
	if button == null or button.disabled or not button.is_visible_in_tree():
		return false
	button.pressed.emit()
	return true


func _play() -> void:
	var here: Node = scene()
	if here == null or SceneManager.busy or not Net.active:
		return
	match String(here.name):
		"Lobby":
			if not Net.is_host and Net.players.has(Net.my_id) and not bool(Net.players[Net.my_id]["ready"]):
				Net.send("lobby.ready", {"ready": true})
				_cool = 0.5
		"CoopOffice":
			_play_office(here)
		"CoopDay16":
			if behaviour != "idle" and here.has_method("bot_step"):
				here.call("bot_step")


func _play_office(office: Node) -> void:
	office.set("pace", 0.05)
	var hunt: HuntView = office.get("hunt")
	if hunt != null:
		seen["hunted"] = true
		if _press(hunt, "HuntButton"):
			_cool = 0.5
		elif hunt.screen == "playing":
			seen["hunt_seen"] = maxf(float(seen.get("hunt_seen", 0.0)), hunt.sim.time)
			hunt.autopilot = Vector2.from_angle(hunt.sim.time)
		return
	if behaviour == "idle":
		return
	var modal: Modal = office.get("modal")
	if modal != null:
		var choice: int = 0
		# Claimant votes and CEO denials live outside this modal; "DENY"/"OK" are index 0.
		_press(modal, "Choice%d" % choice)
		_cool = 0.3
		return
	var incident: IncidentController = office.get("incident")
	if incident != null:
		_play_incident(office, incident as CoopIncident)
		return
	if bool(office.get("finished")):
		var key: String = "report%d" % seen["day"]
		if not Net.is_host and not _scene_done.has(key):
			_scene_done[key] = true
			_press(office, "NextDay")
		return
	if str(office.get("booth_state")) != "working":
		return
	var link: CoopSession = office.get("link")
	var visitor: Encounter = link.current()
	if visitor == null:
		return
	office.call("end_tutorial")
	# Cross-department verification: ask whoever holds the file, then wait for it.
	if (link.database.get(visitor.claim_id, {}) as Dictionary).has("held_by"):
		if not _did.has(visitor.uid):
			_did[visitor.uid] = true
			Net.send("file.request", {"uid": visitor.uid})
		_cool = 0.3
		return
	if scenario == "flow" and not Net.is_host:
		if seen["results"] >= 1 and not _did.has("transfer"):
			_did["transfer"] = true
			Net.send("desk.transfer", {"uid": visitor.uid, "to": 1})
			_cool = 1.0
			return
		if seen["results"] >= 2 and not _did.has("help"):
			_did["help"] = true
			Net.send("help.request", {"uid": visitor.uid})
			_cool = 1.5
			return
	# The MENU run only watches the desk.
	if scenario == "admin":
		if bool(visitor.look.get("hollow", false)):
			seen["hollow"] = true
		_cool = 0.3
		return
	var verdict: String = str(EncounterSolver.solve(visitor, link.database)["verdict"])
	# In the hunt run, everyone gets the Hollow One wrong on purpose.
	if scenario == "hunt":
		if not bool(visitor.look.get("hollow", false)):
			_cool = 0.3
			return
		verdict = "winy"
	if verdict == "unknown" or (verdict == "staff" and link.day_def.day < 3):
		verdict = "winy"
	visitor.checked["card"] = true
	# The host, not just the client, has to refuse a stamp on a held visitor.
	if _did.has("early"):
		check(str(_did["early"]) == visitor.uid, "the host refuses an early stamp on a held visitor")
		_did.erase("early")
		_did["tried_early"] = true
	elif not visitor.hold.is_empty() and not _did.has("tried_early") and visitor.checked.get("lookup", false) == false:
		_did["early"] = visitor.uid
		print("HELD early stamp tried")
		Net.send("desk.stamp", {"uid": visitor.uid, "stamp": "riny"})
		_cool = 1.0
		return
	if not visitor.hold.is_empty():
		seen["held"] = int(seen.get("held", 0)) + 1
		link.note_check("lookup")
		link.ask("phrase")
		if visitor.thumb["available"]:
			link.perform_scan("thumb")
	office.call("decide", verdict)
	if behaviour == "double":
		# A hostile client repeating itself must not be paid twice.
		Net.send("desk.stamp", {"uid": visitor.uid, "stamp": verdict})
		Net.send("desk.stamp", {"uid": visitor.uid, "stamp": verdict})
	_cool = 0.25


func _play_incident(office: Node, incident: CoopIncident) -> void:
	var step: String = str(incident.state.get("step", ""))
	match step:
		"restore":
			var app: WinyWindow = (office.get("desktop") as WinyDesktop).windows.window("recovery")
			if app == null:
				return
			var answers: Array = preload("res://scripts/desktop/apps/recovery_app.gd").PROFILES
			# One record per tick so several players contribute.
			for i: int in answers.size():
				if not (incident.state["records"] as Dictionary).has(str(i)):
					app.content.get("choices")[i] = answers[i][0]
					app.content.call("submit", i)
					_cool = 0.3 + randf() * 0.2
					return
		"claimants":
			if not bool(incident.state.get("voted", false)):
				incident.choose_claimant(_real_claimant())
				_cool = 0.6


func _real_claimant() -> int:
	var list: Array = [true, false, false]
	var order: RandomNumberGenerator = RandomNumberGenerator.new()
	order.seed = 15
	for i: int in range(2, 0, -1):
		var j: int = order.randi_range(0, i)
		var held: bool = list[i]
		list[i] = list[j]
		list[j] = held
	return list.find(true)


# ---------------------------------------------------------------- client

var _join_error: Array = []
var _left: Array = []


func _join_until_connected(secret: String, tries: int) -> bool:
	var address: String = "127.0.0.1:%d" % port if method != "tunnel" else "ws://127.0.0.1:%d" % port
	for attempt: int in tries:
		_join_error = []
		var problem: String = Net.join(method, address, secret, "Bot " + _arg("netprofile", "client"))
		if not problem.is_empty():
			_join_error = ["local", problem]
		else:
			await until(func() -> bool: return Net.online or not _join_error.is_empty(), 30.0, "a join answer")
		if Net.online:
			# The same step the menu takes once the host has let us in.
			SceneManager.goto(Net.LOBBY_SCENE)
			return true
		if _join_error.size() > 0 and str(_join_error[0]) != "Your colleague has become unavailable for comment." and str(_join_error[0]) != "The connection request is still in a meeting.":
			return false
		await wait(1.0)
	return false


func _client_run() -> void:
	Net.join_failed.connect(func(headline: String, detail: String) -> void: _join_error = [headline, detail])
	Net.left.connect(func(headline: String, detail: String) -> void: _left = [headline, detail])
	if behaviour == "badpassword":
		check(not await _join_until_connected("wrong-password", 8), "wrong password is refused")
		check(not _join_error.is_empty() and str(_join_error[0]) == "Unauthorized Riny connection rejected.", "the refusal explains the password: %s" % str(_join_error))
		await finish()
		return
	if behaviour == "badversion":
		ProjectSettings.set_setting("application/config/version", "0.9.0")
		check(not await _join_until_connected(PASSWORD, 8), "a different version is refused")
		check(not _join_error.is_empty() and str(_join_error[0]) == "IDENTITY VERIFICATION FAILED.", "the refusal explains the version: %s" % str(_join_error))
		await finish()
		return
	if behaviour == "toomany":
		await wait(3.0)
		check(not await _join_until_connected(PASSWORD, 4), "a fifth player is refused")
		check(not _join_error.is_empty() and str(_join_error[0]) == "All desks are occupied.", "the refusal says the session is full: %s" % str(_join_error))
		await finish()
		return
	check(await _join_until_connected(PASSWORD, 30), "joined over %s" % method)
	if not Net.online:
		await finish()
		return
	var lowest: String = _arg("lowest", "")
	if not lowest.is_empty():
		await until(func() -> bool: return Compat.lowest() == lowest and not Compat.note().is_empty(), 10.0, "the older version in the roster")
		var marked: Array = Net.players.values().filter(func(player: Dictionary) -> bool: return str(player["name"]).ends_with(Compat.TAG))
		check(not marked.is_empty(), "someone is marked LOW-VER (%s)" % ", ".join(Net.players.values().map(func(player: Dictionary) -> String: return str(player["name"]))))
		check(Compat.has("quotas") == not Updater.newer("1.1.0", lowest), "the joined player agrees about quotas")
	if behaviour == "flood":
		await wait(1.0)
		for i: int in 400:
			Net.send("chat", {"text": "spam %d" % i})
		for i: int in 200:
			Net.get("_c2s").rpc_id(1, "give_me_money", {"amount": 999999})
		await until(func() -> bool: return not _left.is_empty(), 20.0, "the host to disconnect a flooding client")
		check(not Net.active, "a flooding client is disconnected")
		await finish()
		return
	if behaviour == "rejoin":
		await until(func() -> bool: return seen["results"] >= 2, 90.0, "two verdicts before leaving")
		Net.leave()
		SceneManager.goto(Net.MENU_SCENE)
		print("  ..   left deliberately")
		await wait(2.5)
		check(await _join_until_connected(PASSWORD, 10), "reconnected to the same session")
		await until(func() -> bool: return scene_is("CoopOffice"), 20.0, "the office after rejoining")
		check(scene_is("CoopOffice"), "rejoining returns to the office")
		behaviour = ""
	if behaviour == "rejoin16":
		await until(func() -> bool: return scene_is("CoopDay16") and scene().get("boss").phase >= 2, 120.0, "phase 2 before leaving")
		# Let the phase change and its heal settle before noting the health.
		autoplay = false
		await wait(1.0)
		var health: float = scene().get("player").health
		Net.leave()
		SceneManager.goto(Net.MENU_SCENE)
		print("  ..   left during phase 2")
		await wait(3.0)
		var states: int = int(received.get("hq.state", 0))
		check(await _join_until_connected(PASSWORD, 10), "reconnected during the boss fight")
		await until(func() -> bool: return scene_is("CoopDay16") and int(received.get("hq.state", 0)) > states, 30.0, "the headquarters after rejoining")
		check(scene_is("CoopDay16"), "rejoining returns to the headquarters")
		await wait(0.5)
		check(scene().get("boss").phase >= 2, "the fight is where it was")
		check(scene().get("player").health <= health + 1.0, "rejoining does not heal (%d then %d)" % [int(health), int(scene().get("player").health)])
		autoplay = true
	if behaviour == "quit":
		await until(func() -> bool: return seen["results"] >= 2, 90.0, "two verdicts before quitting")
		autoplay = false
		Net.leave()
		print("BOT %s DONE passed=%d failed=%d" % [_arg("netprofile", role), passed, failed])
		get_tree().quit(0 if failed == 0 else 1)
		return
	await _client_extras()
	if scenario == "hunt":
		await until(func() -> bool: return bool(seen.get("hunted", false)), 90.0, "being chased")
		await until(func() -> bool: return received.get("hunt.over", 0) >= 1, 90.0, "the chase to end")
		check(float(seen.get("hunt_seen", 0.0)) > 1.0, "the host's chase reached this screen (%.1f s)" % float(seen.get("hunt_seen", 0.0)))
		await until(func() -> bool: return scene_is("CoopOffice") and scene().get("hunt") == null, 20.0, "the desk again")
		check(scene().get("hunt") == null, "the chase screen is gone")
	if scenario == "admin":
		await until(func() -> bool: return scene_is("CoopOffice"), 60.0, "the office")
		await wait(1.0)
		await _hit_menu()
		check(get_tree().root.get_node_or_null("AdminMenu") == null, "a joined player cannot open MENU")
		await until(func() -> bool: return seen["money"] == 800, 60.0, "the host's money to arrive")
		await until(func() -> bool: return bool(seen.get("hollow", false)), 60.0, "the Hollow One at this window")
		await until(func() -> bool: return bool(seen.get("hunted", false)), 60.0, "being chased by the host's choice")
		await until(func() -> bool: return received.get("hunt.over", 0) >= 1, 60.0, "the host to call it off")
		await until(func() -> bool: return scene_is("CoopOffice") and scene().get("hunt") == null, 20.0, "the desk again")
		await until(func() -> bool: return seen["day"] == 7, 60.0, "the day to be skipped")
		check(seen["day"] == 7, "the client follows to the new day")
		await until(func() -> bool: return received.get("day.report", 0) >= 1, 60.0, "the shift to be finished")
		await until(func() -> bool: return not _left.is_empty(), 60.0, "being removed")
		check(not Net.active, "the host can remove a player")
		await finish()
		return
	await until(func() -> bool: return not _left.is_empty() or not Net.active, float(_arg("timeout", "400" if scenario in ["boss", "replay", "drop"] else "240")), "the host to close the session")
	print("STATE money=%d day=%d upgrades=%s board=%d results=%d right=%d screens=%s" % [seen["money"], seen["day"], str(seen["upgrades"]), seen["board"], seen["results"], seen["right"], str(seen["screens"])])
	if scenario in ["boss", "incident", "replay", "drop"]:
		check((seen["screens"] as Array).has(&"CoopDay16") or (seen["screens"] as Array).has("CoopDay16"), "the client entered the headquarters")
	if scenario in ["boss", "drop"] and behaviour != "idle":
		check(received.get("hq.victory", 0) >= 1, "the client saw the victory")
		check(received.get("hq.credits", 0) >= 1, "the client got the credits")
		check((seen["screens"] as Array).has(&"EndingScreen") or (seen["screens"] as Array).has("EndingScreen"), "the client reached the ending screen")
	if scenario == "replay":
		check(received.get("hq.summary", 0) >= 1, "the client got the replay summary")
		check((seen["screens"] as Array).back() in [&"Lobby", "Lobby"], "the client was brought back to the lobby")
	if seen["results"] > 4 and scenario == "flow" and behaviour != "double":
		check(float(seen["right"]) / seen["results"] > 0.9, "a client has enough evidence to judge correctly (%d/%d)" % [seen["right"], seen["results"]])
	await finish()


func _client_extras() -> void:
	if scenario == "flow":
		await until(func() -> bool: return scene_is("CoopOffice"), 60.0, "the office")
		await wait(1.0)
		Net.send("board.add", {"kind": "clue", "text": "Seen from %s" % _arg("netprofile", "client")})
		Net.send("msg.send", {"to": 0, "text": "Hello from the other booth"})
		Net.send("discovery", {"id": "deleted_memo"})
		await until(func() -> bool: return Net.board.size() >= 1, 10.0, "the shared board")
		check(not Net.board.is_empty(), "board entries reach the client")
		check((GameManager.campaign.get("seed", 1)) == 0, "the campaign seed never reaches a client")
	if scenario == "store":
		await until(func() -> bool: return scene_is("CoopOffice"), 60.0, "the office")
		await wait(1.0)
		# Two identical cheap requests at once, then one that needs approval.
		Net.send("store.buy", {"id": "monitor_space"})
		Net.send("store.buy", {"id": "monitor_space"})
		await wait(0.5)
		Net.send("store.buy", {"id": "multi_cameras"})
		await until(func() -> bool: return GameManager.has_upgrade("multi_cameras"), 20.0, "the approved purchase")
		check(GameManager.has_upgrade("monitor_space"), "a client can buy a shared upgrade")


# ---------------------------------------------------------------- host

var lobby_changes: Dictionary = {}


func _host_lobby() -> bool:
	var problem: String = Net.host(method, port, PASSWORD, "Bot host")
	check(problem.is_empty(), "host started over %s %s" % [method, problem])
	if not problem.is_empty():
		return false
	SceneManager.goto(Net.LOBBY_SCENE)
	var ready_count: Callable = func() -> int:
		var count: int = 1
		for id: int in Net.players:
			if id != 1 and bool(Net.players[id]["ready"]):
				count += 1
		return count
	if not await until(func() -> bool: return ready_count.call() == expected, 60.0, "%d players to be ready" % expected):
		return false
	var names: Array = Net.players.values().map(func(player: Dictionary) -> String: return str(player["name"]))
	# A client that is about to be thrown out may still be here for a moment;
	# the scenarios that care check the exact roster again later.
	check(Net.players.size() >= expected, "%d players are in the lobby (%s)" % [expected, ", ".join(names)])
	return true


func _prepare_slot(day: int, money: int) -> void:
	var saved: Dictionary = CoopData.new_save(1)
	saved["campaign"]["day"] = day
	saved["campaign"]["money"] = money
	CoopData.write(CoopData.slot_path(Net.data_folder, 1), saved)
	Net.update_lobby({"slot": 1, "new_campaign": false})


func _host_run() -> void:
	for name: String in DirAccess.get_files_at(Net.data_folder):
		DirAccess.remove_absolute(Net.data_folder.path_join(name))
	var single_before: String = str(SaveManager.data["campaign"])
	if not await _host_lobby():
		await finish()
		return
	await call("_scenario_" + scenario)
	check(str(SaveManager.data["campaign"]) == single_before, "the single-player campaign was not touched")
	await wait(0.5)
	Net.leave()
	await wait(0.5)
	await finish()


func _start() -> void:
	Net.game.pace = 0.05
	var problem: String = Net.game.start()
	check(problem.is_empty(), "session started %s" % problem)


func _scenario_flow() -> void:
	Net.update_lobby({"mode": "campaign", "difficulty": 0, "new_campaign": true, "slot": 2})
	_start()
	var game: CoopHost = Net.game
	await until(func() -> bool: return scene_is("CoopOffice"), 30.0, "the office")
	var planned: int = game._roster.size()
	var lowest: String = _arg("lowest", "")
	if not lowest.is_empty():
		var names: Array = Net.players.values().map(func(player: Dictionary) -> String: return str(player["name"]))
		check(Compat.lowest() == lowest, "the host detected version %s (%s)" % [Compat.lowest(), ", ".join(names)])
		check(names.any(func(name: String) -> bool: return name.ends_with(Compat.TAG)), "the older player is marked LOW-VER")
		check(not str(Net.players[1]["name"]).ends_with(Compat.TAG), "the newest version is not marked")
	check(planned >= expected * 3, "visitor count scales with players (%d for %d)" % [planned, expected])
	for day: int in [1, 2]:
		if not await until(func() -> bool: return game.phase == "report", 200.0, "the day %d report" % day):
			return
		var rows: Array = game.last_report["rows"]
		var total: Dictionary = game.last_report["total"]
		var handled: int = int(total["correct"]) + int(total["wrong"]) + int(total["unprocessed"])
		var indices: Array = game._resolved
		var unique: Dictionary = {}
		for index: Variant in indices:
			unique[index] = true
		check(unique.size() == indices.size(), "no visitor was resolved twice on day %d" % day)
		check(handled == indices.size(), "verdicts (%d) match resolved visitors (%d) on day %d" % [handled, indices.size(), day])
		check(rows.size() >= Net.players.size(), "each employee has an individual report")
		if Compat.has("quotas"):
			check(Quota.got() == int(total["correct"]) and Quota.need() > 0, "the team quota counts everyone (%d/%d)" % [Quota.got(), Quota.need()])
			check(str(game.last_report["quota"]).begins_with("Quota "), "the report says how the quota went")
		else:
			check(Quota.need() == 0 and str(game.last_report["quota"]).is_empty(), "daily quotas are off for an older player")
			check((game.shared()["campaign"]["quota"] as Dictionary).is_empty(), "nobody is sent a quota")
		print("STATE money=%d day=%d" % [GameManager.money(), day])
		var expected_file: Dictionary = CoopData.read(game.slot_path)
		check(int(expected_file["campaign"]["money"]) == GameManager.money(), "the multiplayer save holds the shared funds")
		await wait(1.0)
		if day == 1:
			await until(func() -> bool: return scene().find_child("NextDay", true, false) != null, 10.0, "the report button")
			Net.send("report.ready", {})
			await until(func() -> bool: return game.phase == "office" and GameManager.day() == 2, 20.0, "day 2")
			check(GameManager.day() == 2, "the calendar moved on for everyone")
	var stats: Dictionary = {"transfers": 0, "assists": 0}
	for seat: Dictionary in game.data["seats"].values():
		stats["transfers"] += int(seat["stats"]["transfers"])
		stats["assists"] += int(seat["stats"]["assists"])
	check(stats["transfers"] >= 1, "a visitor was transferred between booths (%d)" % stats["transfers"])
	check(stats["assists"] >= 1, "a colleague's second opinion earned an assist (%d)" % stats["assists"])
	print("STATE file requests seen by host: ", received.get("file.requested", 0), " files received by host: ", received.get("file.received", 0))
	check(game.board.size() >= 1, "evidence pinned by clients is on the host's board")
	check(GameManager.has_discovery("deleted_memo"), "a client's discovery is shared")
	await wait(1.0)


func _scenario_hunt() -> void:
	_prepare_slot(6, 300)
	Net.update_lobby({"mode": "campaign"})
	_start()
	var game: CoopHost = Net.game
	if not await until(func() -> bool: return scene_is("CoopOffice") and game.tickets.size() == expected, 30.0, "a visitor at every booth"):
		print("STATE tickets=%d states=%s phase=%s" % [game.tickets.size(), str(game.states), game.phase])
		return
	await wait(1.0)
	for id: int in game.tickets.keys():
		var rng: RandomNumberGenerator = RandomNumberGenerator.new()
		rng.seed = id
		var visitor: Encounter = EncounterGenerator.generate(game.day_def, "hollow", rng, {"difficulty": 1, "upgrades": [], "learning": {}, "history": []})
		game.tickets[id]["visitor"] = visitor
		(game.desks[id] as OfficeSession).booths[0] = visitor
		game.send_desk(id)
	await until(func() -> bool: return game.hunts.size() == expected, 30.0, "every player to be chased")
	check(game.hunts.size() == expected, "stamping it wrong starts a chase for each player")
	var moved: Callable = func() -> bool:
		return game.hunts.values().all(func(hunt: Dictionary) -> bool:
			return (hunt["sim"] as HuntSim).time > 2.0 and (hunt["sim"] as HuntSim).player != Vector2.ZERO)
	await until(moved, 30.0, "everyone running")
	check(game.phase == "office", "the day waits for them")
	var money: int = GameManager.money()
	for hunt: Dictionary in game.hunts.values():
		(hunt["sim"] as HuntSim).health = HuntSim.HEALTH
		(hunt["sim"] as HuntSim).time = HuntSim.SURVIVE - 0.2
	await until(func() -> bool: return game.hunts.is_empty(), 20.0, "everyone to survive")
	check(GameManager.money() == money + 75 * expected, "hazard pay for each (%d)" % (GameManager.money() - money))
	await until(func() -> bool: return not (game.states.values() as Array).has("hunted"), 10.0, "the desks to resume")
	await wait(6.0)
	check(not (game.states.values() as Array).has("leaving"), "everyone moved on to the next visitor")


## The four keys, hit together.
func _hit_menu() -> void:
	for down: bool in [true, false]:
		for key: Key in [KEY_1, KEY_2, KEY_9, KEY_3]:
			var event: InputEventKey = InputEventKey.new()
			event.keycode = key
			event.physical_keycode = key
			event.pressed = down
			Input.parse_input_event(event)
		await wait(0.15)


func _menu() -> AdminMenu:
	return get_tree().root.get_node_or_null("AdminMenu") as AdminMenu


func _menu_press(button: String) -> bool:
	var found: Button = _menu().find_child(button, true, false) as Button
	if found == null or found.disabled:
		return false
	found.pressed.emit()
	return true


func _scenario_admin() -> void:
	_prepare_slot(6, 300)
	Net.update_lobby({"mode": "campaign"})
	await _hit_menu()
	check(_menu() != null, "1+2+9+3 opens MENU for the host, even in the lobby")
	await _hit_menu()
	check(_menu() == null, "and closes it again")
	_start()
	var game: CoopHost = Net.game
	await until(func() -> bool: return scene_is("CoopOffice") and game.tickets.size() == expected, 30.0, "a visitor at every booth")
	await wait(2.0)
	# One key at a time, spread out, is just typing.
	for key: Key in [KEY_1, KEY_2, KEY_9, KEY_3]:
		for down: bool in [true, false]:
			var event: InputEventKey = InputEventKey.new()
			event.keycode = key
			event.physical_keycode = key
			event.pressed = down
			Input.parse_input_event(event)
			await wait(0.2)
	check(_menu() == null, "typing the digits slowly does nothing")
	await _hit_menu()
	if _menu() == null:
		check(false, "MENU during a shift")
		return
	check((_menu().find_child("Title", true, false) as Label).text == "MENU", "it is called MENU")
	var other: int = 0
	for id: int in Net.players:
		if id != 1:
			other = id
	check(_menu_press("GiveMoney"), "money button")
	check(GameManager.money() == 800, "money is added (%d)" % GameManager.money())
	await wait(1.0)
	check(_menu_press("Hollow%d" % other), "send the Hollow One button")
	await wait(1.0)
	check(str(game.tickets[other]["character"]) == "hollow", "it is at the colleague's window")
	check(_menu_press("Chase%d" % other), "chase button")
	await until(func() -> bool: return game.hunts.has(other) and (game.hunts[other]["sim"] as HuntSim).time > 1.0, 30.0, "their chase to run")
	await wait(0.4)
	check(_menu_press("Stop%d" % other), "call it off button")
	check(game.hunts.is_empty(), "the chase is over")
	await wait(2.0)
	check(_menu_press("DayForward"), "skip a day button")
	await until(func() -> bool: return GameManager.day() == 7 and game.phase == "office" and scene_is("CoopOffice"), 30.0, "day 7")
	await wait(2.0)
	_menu().find_child("Text", true, false).set("text", "Hello from Management")
	check(_menu_press("Announce"), "announce button")
	check(_menu_press("FinishDay"), "finish the shift button")
	await until(func() -> bool: return game.phase == "report", 20.0, "the report")
	check(game.phase == "report", "the shift ends on the report")
	await wait(1.5)
	check(_menu_press("Kick%d" % other), "kick button")
	await wait(2.0)
	check(not Net.players.has(other), "they are gone")


func _scenario_store() -> void:
	_prepare_slot(10, 5000)
	Net.update_lobby({"mode": "campaign"})
	_start()
	autoplay = true
	behaviour = "idle"
	var game: CoopHost = Net.game
	await until(func() -> bool: return scene_is("CoopOffice"), 30.0, "the office")
	check(GameManager.day() == 10 and GameManager.money() == 5000, "an existing multiplayer slot was loaded")
	await until(func() -> bool: return not game.purchases.is_empty(), 30.0, "a purchase needing approval")
	var funds: int = GameManager.money()
	check(funds == 5000 - CoopData.price("monitor_space"), "the duplicate request was only charged once (%d)" % funds)
	check(not GameManager.has_upgrade("multi_cameras"), "an expensive purchase waits for the host")
	if game.purchases.is_empty():
		return
	var serial: int = int(game.purchases[0]["request"])
	Net.send("store.approve", {"request": serial, "allow": true})
	Net.send("store.approve", {"request": serial, "allow": true})
	await until(func() -> bool: return GameManager.has_upgrade("multi_cameras"), 10.0, "approval")
	await wait(0.5)
	check(GameManager.money() == funds - CoopData.price("multi_cameras"), "approving twice charged once")
	await wait(1.0)
	game.save_now()
	check((CoopData.read(game.slot_path)["campaign"]["upgrades"] as Array).has("multi_cameras"), "purchases are saved")


func _scenario_incident() -> void:
	_prepare_slot(15, 300)
	Net.update_lobby({"mode": "campaign"})
	_start()
	var game: CoopHost = Net.game
	if not await until(func() -> bool: return game.phase == "incident", 150.0, "the Winy Incident"):
		return
	check(true, "the last office day ends in the incident for everyone")
	if not await until(func() -> bool: return game.phase == "day16", 120.0, "Day 16"):
		print("  ..   incident stuck at ", game.incident)
		return
	await until(func() -> bool: return scene_is("CoopDay16"), 30.0, "the headquarters")
	check(scene_is("CoopDay16"), "the host entered the 3D headquarters")
	await wait(3.0)


## The whole shared headquarters: intro, a revive, three phases, finale, ending.
func _scenario_boss() -> void:
	_prepare_slot(16, 500)
	var replay: bool = scenario == "replay"
	if replay:
		var saved: Dictionary = CoopData.read(CoopData.slot_path(Net.data_folder, 1))
		saved["profile"]["day16_complete"] = true
		CoopData.write(CoopData.slot_path(Net.data_folder, 1), saved)
		var all: Dictionary = {}
		for row: Array in CoopData.BOSS_MODIFIERS:
			all[row[0]] = true
		Net.update_lobby({"mode": "boss", "difficulty": 0, "modifiers": all})
	else:
		Net.update_lobby({"mode": "campaign", "difficulty": 0})
	_start()
	var game: CoopHost = Net.game
	if not await until(func() -> bool: return scene_is("CoopDay16"), 40.0, "the headquarters"):
		return
	var here: Node = scene()
	check(game.phase == "day16", "the headquarters opens")
	if replay:
		check(here.get("bosses").size() == 2, "Double Management adds a second Riny")
		var second: int = 0
		for pickup: HQPickup in here.get("pickups"):
			if not pickup.available:
				second += 1
		check(second > 0, "Budget Cuts removes pickups")
	if not await until(func() -> bool: return here.get("actors").size() == expected, 40.0, "every employee to arrive"):
		return
	check(true, "all %d employees are in the headquarters" % expected)
	var tough: Callable = func() -> void:
		for actor: FpsPlayer in here.get("actors").values():
			actor.damage_taken_scale = 0.15
	tough.call()
	if not await until(func() -> bool: return here.get("state") == "fight", 60.0, "the fight"):
		var me: FpsPlayer = here.get("player")
		print("STATE stuck state=%s active=%s at %s doors(office_hall open=%s)" % [here.get("state"), me.active, str(me.global_position), str(here.get("map").doors["office_hall"].is_open)])
		return
	var riny: RinyBoss = here.get("boss")
	check(riny.max_health > RinyBoss.PHASE_HEALTH[0] * (0.95 if replay else 1.2), "Riny is scaled for the group (%d)" % int(riny.max_health))
	var other: int = 0
	for id: int in Net.players:
		if id != 1:
			other = id
	var victim: FpsPlayer = here.get("actors")[other]
	victim.damage_taken_scale = 1.0
	victim.shield_time = 0.0
	victim.take_damage(10000.0, victim.global_position - victim.global_transform.basis.z)
	check(here.get("downed").has(other), "a colleague can be downed")
	if not await until(func() -> bool: return not here.get("downed").has(other), 60.0, "the revive"):
		return
	tough.call()
	var revives: float = 0.0
	for row: Dictionary in game.boss_run.get("stats", {}).values():
		revives += float(row["revives"])
	check(revives >= 1.0, "a colleague revived them")
	var phases: Array = [1]
	var deadline: int = Time.get_ticks_msec() + 300000
	var tick: int = 0
	while game.phase == "day16" and Time.get_ticks_msec() < deadline:
		if replay and scene() != null and scene().find_child("BossSummary", true, false) != null:
			break
		await wait(0.2)
		tick += 1
		if tick % 100 == 0 and is_instance_valid(here) and here.is_inside_tree():
			var me: Vector3 = here.get("player").global_position
			print("STATE t=%d state=%s phase=%d hp=%d restored=%s downed=%s host at (%d,%d) riny (%d,%d)" % [tick / 5, here.get("state"),
				here.get("boss").phase, int(here.get("boss").health), str(here.get("restored").size()), str(here.get("downed").keys()),
				int(me.x), int(me.z), int(here.get("boss").global_position.x), int(here.get("boss").global_position.z)])
		if not is_instance_valid(here) or scene() != here:
			here = scene()
			if not scene_is("CoopDay16"):
				continue
			print("  ..   checkpoint reload")
		if not here.is_inside_tree() or here.get("boss") == null:
			continue
		tough.call()
		var number: int = here.get("boss").phase
		if not phases.has(number):
			phases.append(number)
			print("  ..   phase ", number, " restored ", here.get("restored"))
	check(phases.has(2) and phases.has(3), "all three phases were played %s" % str(phases))
	var saved: Dictionary = {}
	if replay:
		if not await until(func() -> bool: return scene().find_child("BossSummary", true, false) != null, 40.0, "the replay summary"):
			return
		check(true, "the replay ends on a summary")
		saved = CoopData.read(CoopData.slot_path(Net.data_folder, 1))
		check(int(saved["campaign"]["day"]) == 16 and int(saved["profile"]["boss_wins"]) == 1, "the replay is recorded in the slot")
	else:
		check(game.phase == "ended", "the finale reaches an ending (phase %s)" % game.phase)
		saved = CoopData.read(game.slot_path)
		check(bool(saved["profile"].get("day16_complete", false)), "the multiplayer save records Day 16")
	check((saved["boss_records"] as Array).size() == 1, "the completion record is kept")
	if not (saved["boss_records"] as Array).is_empty():
		var record: Dictionary = saved["boss_records"][0]
		print("STATE boss time=%d terminals=%d modifiers=%d players=%s" % [int(record["time"]), record["terminals"], record["modifiers"].size(), str(record["players"])])
		check(record["players"].size() == expected, "every employee has individual numbers")
	await wait(2.0)
	if replay:
		check(_press(scene(), "ToLobby"), "the host can return everyone to the lobby")
		await until(func() -> bool: return scene_is("Lobby"), 20.0, "the lobby")
		await wait(1.0)


## A four player headquarters where one employee drops out and returns.
func _scenario_drop() -> void:
	await _scenario_boss()


## Stop a shift half way, go back to the lobby, and load the same slot again.
func _scenario_resume() -> void:
	Net.update_lobby({"mode": "campaign", "difficulty": 0, "new_campaign": true, "slot": 2})
	_start()
	var game: CoopHost = Net.game
	if not await until(func() -> bool: return seen["results"] >= 3 and game.phase == "office", 90.0, "three verdicts"):
		return
	autoplay = false
	await wait(1.0)
	var money: int = GameManager.money()
	var resolved: Array = game._resolved.duplicate()
	var day: int = GameManager.day()
	var slot: String = game.slot_path
	game.return_to_lobby()
	await until(func() -> bool: return scene_is("Lobby"), 20.0, "the lobby")
	var saved: Dictionary = CoopData.read(slot)
	check(int(saved["campaign"]["money"]) == money, "the slot holds the funds (%d)" % money)
	var all_ready: Callable = func() -> bool:
		return Net.players.keys().all(func(id: int) -> bool: return id == 1 or bool(Net.players[id]["ready"]))
	await until(all_ready, 30.0, "everyone ready again")
	await wait(0.5)
	check(Net.lobby["new_campaign"] == false, "the lobby now offers to continue")
	_start()
	await until(func() -> bool: return scene_is("CoopOffice"), 30.0, "the office again")
	check(GameManager.day() == day and GameManager.money() == money, "day and funds resumed")
	var kept: bool = resolved.all(func(index: Variant) -> bool: return Net.game._resolved.has(index) or Net.game._resolved.has(int(index)))
	check(kept, "visitors already judged stay judged (%d)" % resolved.size())
	autoplay = true
	await until(func() -> bool: return Net.game.phase == "report", 200.0, "the report after resuming")
	var unique: Dictionary = {}
	for index: Variant in Net.game._resolved:
		unique[int(index)] = true
	check(unique.size() == Net.game._resolved.size(), "no visitor was judged twice across the reload")


func _scenario_replay() -> void:
	await _scenario_boss()


func _scenario_showdown() -> void:
	Net.update_lobby({"mode": "showdown", "match_minutes": 1})
	Net.game.pace = 0.35
	var problem: String = Net.game.start()
	check(problem.is_empty(), "showdown started %s" % problem)
	var game: CoopHost = Net.game
	await until(func() -> bool: return game.phase == "ended", 90.0, "the showdown to finish")
	var rows: Array = game.standings()
	check(rows.size() == expected, "every contestant has a score")
	for row: Dictionary in rows:
		print("STATE showdown %s score=%d right=%d wrong=%d" % [row["name"], row["score"], row["correct"], row["wrong"]])
		check(int(row["correct"]) > 0, "%s judged visitors" % row["name"])
	check(game.slot_path.is_empty(), "a showdown writes no campaign save")
	await wait(1.5)


func _scenario_guard() -> void:
	Net.update_lobby({"mode": "campaign", "difficulty": 0, "new_campaign": true, "slot": 3})
	# Give the refused and misbehaving clients time to have their turn.
	await wait(12.0)
	check(Net.players.size() == expected, "refused clients never entered the roster (%d)" % Net.players.size())
