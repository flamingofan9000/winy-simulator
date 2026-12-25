extends "res://tests/mp_bot.gd"
## Shared sessions with players in Immersive mode. Same harness as mp_bot.gd:
##   godot --headless --path . res://tests/mp_immersive.tscn -- --testmode --netprofile=host --role=host --scenario=immersive
## Add --presentation=classic to make an instance play the flat office, to
## check that the two can share a session.

var presentation: String = "immersive"
var _driven: int = 0
var _walking: bool = false
var _break_taken: bool = false


func _ready() -> void:
	presentation = _arg("presentation", "immersive")
	Presentation.choose(presentation)
	super()


func _play() -> void:
	var here: Node = scene()
	if here == null or SceneManager.busy or not Net.active:
		return
	if String(here.name) != "ImmersiveHQ":
		super()
		return
	if here.get("act") != "coop":
		return
	here.set("pace", 0.05)
	if _driven != here.get_instance_id():
		_driven = here.get_instance_id()
		_walk_to_work(here)
		return
	if _walking:
		return
	var office: Control = here.get("office")
	var booth: BoothView = here.get("booth")
	if office == null or booth == null:
		return
	if behaviour == "break" and not _break_taken and seen["results"] >= 1 and booth.seated and booth.can_break().is_empty() and (office.get("link") as CoopSession).current() != null:
		_break_taken = true
		_take_a_break(here)
		return
	if booth.seated:
		_play_office(office)


func _put(hq: Node, at: Vector3) -> void:
	hq.player.global_position = at
	hq.player.velocity = Vector3.ZERO


## Clock in, ride the shared elevator to Verification, sit down.
func _walk_to_work(hq: Node) -> void:
	_walking = true
	await wait(0.6)
	if not is_instance_valid(hq):
		return
	check(hq.floor_id == "G" and not hq.clocked_in(), "a shared day starts in reception, not yet clocked in")
	if Net.is_host:
		await _hit_menu()
		check(_menu() != null and not hq.player.active, "MENU opens on foot in a shared 3D shift and holds the host still")
		check(not get_tree().paused, "without pausing the others")
		await _hit_menu()
		await wait(0.2)
		check(_menu() == null and hq.player.active, "closing it gives the legs back")
	hq.use(hq.spot("clock"))
	check(hq.clocked_in(), "clocked in")
	await _ride(hq, "1")
	if not is_instance_valid(hq):
		return
	hq.use(hq.spot("desk"))
	await wait(0.5)
	check(hq.booth != null and hq.booth.seated, "sat down at booth %d" % (hq.my_booth() + 1))
	if hq.booth == null:
		return
	_check_desk(hq)
	if Net.is_host:
		await _hit_menu()
		check(_menu() != null and hq.booth.seated, "MENU opens at the 3D desk")
		await _hit_menu()
		await wait(0.2)
		check(_menu() == null and hq.booth.seated, "and closes onto the same chair")
	_walking = false


## Every tool today's rules call for is really on this player's desk.
func _check_desk(hq: Node) -> void:
	var day: DayDefinition = hq.office.get("link").day_def
	var on_desk: Callable = func(id: String) -> bool: return hq.booth._targets[id]["enabled"]
	check(on_desk.call("stamp_staff") == (day.day >= 3), "day %d: STAFF stamp %s" % [day.day, "on the desk" if on_desk.call("stamp_staff") else "not on the desk"])
	check(day.features.has("questions") and on_desk.call("intercom"), "the intercom is switched on")
	check(on_desk.call("thumb") == day.features.has("thumb") and on_desk.call("sign") == day.features.has("signature"), "thumb and signature pads match the day")
	check(day.day < 3 or (on_desk.call("thumb") and on_desk.call("sign")), "both pads are there from day 3")
	var was: String = hq.office.booth_state
	hq.office._set_booth("done")
	check(hq.booth.can_break() != "Finish with this visitor first.", "an empty queue is not a visitor to finish with")
	hq.office._set_booth(was)


func _ride(hq: Node, to: String) -> void:
	var lobby: Vector3 = Vector3(Elevator.DOOR_X - 1.5, 0, Elevator.Z0 + 1.5)
	var inside: Vector3 = Vector3(Elevator.DOOR_X + 1.6, 0, Elevator.Z0 + 1.5)
	var deadline: int = Time.get_ticks_msec() + 45000
	_put(hq, lobby)
	# A car already leaving with you inside has not delivered you yet.
	while is_instance_valid(hq) and (hq.floor_id != to or bool(hq.get("_riding"))) and Time.get_ticks_msec() < deadline:
		# Somebody else may be using the car: call it, step in when it is here.
		if not hq.in_car():
			if hq.elevator.door_open > 0.9:
				_put(hq, inside)
			else:
				_put(hq, lobby)
				hq.elevator.press(hq.floor_id)
		elif str(Net.game.lift["target"] if Net.is_host else hq.get("_lift").get("target", "")) != to:
			hq.elevator.press(to)
		await wait(0.4)
	if not is_instance_valid(hq):
		return
	check(hq.floor_id == to, "the shared elevator reached floor %s (at %s)" % [to, hq.floor_id])
	# Out at once: a colleague may call the car, and it takes whoever is in it.
	_put(hq, lobby)
	await wait(0.6)


func _take_a_break(hq: Node) -> void:
	_walking = true
	var booth: BoothView = hq.booth
	var office: Control = hq.office
	var visitor: Encounter = (office.get("link") as CoopSession).current()
	var uid: String = visitor.uid
	booth.request_break()
	check(booth.on_break and not booth.seated, "my booth is on break")
	await _ride(hq, "2")
	var money: int = GameManager.money()
	var toasts: int = int(received.get("hq.toast", 0))
	Net.send("hq.buy", {"id": "sandwich"})
	await until(func() -> bool: return int(received.get("hq.toast", 0)) > toasts, 10.0, "the sandwich")
	check(GameManager.money() < money + 1, "the sandwich came out of the shared funds (%d then %d)" % [money, GameManager.money()])
	await wait(2.0)
	await _ride(hq, "1")
	hq.use(hq.spot("desk"))
	await wait(0.8)
	check(booth.seated and not booth.on_break, "back at work")
	var after: Encounter = (office.get("link") as CoopSession).current()
	check(after != null and after.uid == uid, "the same visitor waited")
	_walking = false


func _client_extras() -> void:
	await until(func() -> bool: return scene_is("ImmersiveHQ" if presentation == "immersive" else "CoopOffice"), 60.0, "the building")
	if presentation != "immersive":
		return
	var peers: Callable = func() -> bool:
		var here: Node = scene()
		return here != null and here.name == "ImmersiveHQ" and (here.get("_peers") as Dictionary).has(1)
	await until(peers, 60.0, "the host's avatar")
	check(peers.call(), "the client has the host's avatar")
	await until(func() -> bool: return scene() != null and scene().name == "ImmersiveHQ" and (scene().get("_peer_looks") as Dictionary).has(1), 90.0, "the visitor at the host's booth")
	if behaviour == "doorway":
		# Stand in the elevator doorway, then drop off the network.
		await until(func() -> bool: return not _walking and scene().get("office") != null, 90.0, "arriving at work")
		autoplay = false
		var here: Node = scene()
		here.booth.request_break()
		await until(func() -> bool: return here.booth.on_break, 30.0, "a break")
		if here.booth.on_break:
			here.elevator.press(here.floor_id)
			await until(func() -> bool: return here.elevator.door_open > 0.9, 30.0, "open doors")
			_put(here, Vector3(Elevator.DOOR_X, 0, Elevator.Z0 + 1.5))
			await wait(3.0)
		Net.leave()
		print("BOT %s DONE passed=%d failed=%d" % [_arg("netprofile", role), passed, failed])
		get_tree().quit(0 if failed == 0 else 1)


func _scenario_immersive() -> void:
	var first: int = int(_arg("day", "1"))
	if first > 1:
		var saved: Dictionary = CoopData.new_save(0)
		saved["campaign"]["day"] = first
		saved["campaign"]["money"] = 500
		CoopData.write(CoopData.slot_path(Net.data_folder, 3), saved)
	Net.update_lobby({"mode": "campaign", "difficulty": 0, "new_campaign": first <= 1, "slot": 3})
	_start()
	var game: CoopHost = Net.game
	await until(func() -> bool: return scene_is("ImmersiveHQ" if presentation == "immersive" else "CoopOffice"), 30.0, "the building")
	var other: int = 0
	for id: int in Net.players:
		if id != 1:
			other = id
	check(other != 0, "a colleague is in the session")
	if presentation == "immersive":
		await until(func() -> bool: return scene_is("ImmersiveHQ") and (scene().get("_peers") as Dictionary).has(other), 60.0, "the colleague's avatar")
		check((scene().get("_peers") as Dictionary).has(other), "the host has the colleague's avatar")
	var client_mode: String = _arg("client", "immersive")
	if client_mode == "immersive":
		await until(func() -> bool: return game.hq_poses.has(other) and int(game.hq_poses[other][3]) == FloorData.ORDER.find("1"), 90.0, "the colleague arriving on floor 1")
		if presentation == "immersive":
			await until(func() -> bool: return scene().floor_id == "1" and scene().get("_peers")[other].visible, 60.0, "seeing the colleague on floor 1")
			var avatar: RemoteAvatar = scene().get("_peers")[other]
			check(avatar.visible, "the colleague is visible on the same floor")
	elif presentation == "immersive":
		await until(func() -> bool: return scene().floor_id == "1", 90.0, "the host arriving")
		await wait(0.5)
		check(scene().get("_peers")[other].visible and not game.hq_poses.has(other), "a Classic colleague is shown at their desk")
	if behaviour_of_client() == "break":
		await until(func() -> bool: return game.on_break.has(other), 90.0, "the colleague's break")
		var desk: OfficeSession = game.desks[other]
		var visitor: Encounter = desk.current()
		await wait(0.3)
		var left: float = visitor.time_left if visitor != null else 0.0
		await wait(1.5)
		check(visitor != null and is_equal_approx(visitor.time_left, left), "their visitor's patience is paused")
		check(not game.on_break.has(1), "only their booth is closed")
		await until(func() -> bool: return not game.on_break.has(other), 90.0, "their return")
	if behaviour_of_client() == "doorway":
		await until(func() -> bool: return not Net.players.has(other), 120.0, "the colleague to drop")
		check(not game.hq_poses.has(other) and not game.on_break.has(other), "a dropped player leaves nothing behind")
		await until(func() -> bool: return float(game.lift["door"]) <= 0.0, 30.0, "the doors closing afterwards")
		check(float(game.lift["door"]) <= 0.0, "a dropped player cannot hold the elevator")
	for day: int in [first, first + 1]:
		if not await until(func() -> bool: return game.phase == "report", 220.0, "the day %d report" % day):
			return
		var total: Dictionary = game.last_report["total"]
		check(int(total["correct"]) + int(total["wrong"]) + int(total["unprocessed"]) == game._resolved.size(), "day %d verdicts match visitors" % day)
		print("STATE money=%d day=%d" % [GameManager.money(), day])
		await wait(1.0)
		if day == first:
			Net.send("report.ready", {})
			await until(func() -> bool: return game.phase == "office" and GameManager.day() == first + 1, 20.0, "the next day")
			check(GameManager.day() == first + 1, "everyone moved to the next day")
	await wait(1.0)


func behaviour_of_client() -> String:
	return _arg("colleague", "")
