class_name AdminSolo
extends RefCounted
## MENU's side of a solo game in 3D. It answers to the same names as the host's,
## and the `_id` they take is always the one player.


static func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


static func _hq() -> Node:
	var scene: Node = _tree().current_scene
	return scene if scene != null and scene.name == "ImmersiveHQ" else null


static func _office() -> Node:
	var hq: Node = _hq()
	if hq == null or not is_instance_valid(hq.get("office")):
		return null
	return hq.get("office")


## Is there a game under way for the buttons to act on?
static func running() -> bool:
	if GameManager.campaign.is_empty():
		return false
	var hq: Node = _hq()
	if hq != null:
		return str(hq.get("act")) != "menu"
	var scene: Node = _tree().current_scene
	return scene != null and str(scene.name).ends_with("Day16")


## May the calendar be moved from here? Not in a replay or the Day 15 collapse.
static func can_change_day() -> bool:
	var hq: Node = _hq()
	return running() and not GameManager.replay and (hq == null or str(hq.get("act")) in ["day", "roam"])


static func can_finish() -> bool:
	var office: Node = _office()
	if office == null or not can_change_day():
		return false
	if office.get("finished") or office.get("incident") != null or office.get("hunt") != null:
		return false
	return not office.get("busy") or office.get("modal") != null


static func chase_view() -> HuntView:
	var office: Node = _office()
	if office != null and office.get("hunt") != null:
		return office.get("hunt")
	var view: Node = _tree().get_first_node_in_group("admin_hunt")
	return view as HuntView if view != null and not view.is_queued_for_deletion() else null


static func admin_company(money: int, reputation: int) -> String:
	GameManager.add_money(money)
	GameManager.add_reputation(reputation)
	GameManager.persist()
	return "Money $%d, reputation %d." % [GameManager.money(), int(GameManager.campaign["reputation"])]


static func admin_hollow(_id: int) -> String:
	GameManager.set_story_flag("hollow_next", 1)
	var office: Node = _office()
	var idle: bool = office != null and not office.get("finished") and office.get("incident") == null \
		and not office.get("busy") and office.get("modal") == null and office.get("hunt") == null
	if idle and office.session.current() != null:
		var session: OfficeSession = office.session
		# Whoever was there goes back in the queue.
		session.booths[session.active] = null
		session.booth_index[session.active] = -1
		session.fill_booths()
		office.papers.close_all()
		office.select_stamp("")
		office.show_current(true)
		GameManager.persist()
		return "It is at your window."
	GameManager.persist()
	return "It will be the next one at your window."


## A chase wherever you happen to be standing. The world waits for it.
static func admin_chase(_id: int) -> String:
	if chase_view() != null:
		return "It is already after you."
	var tree: SceneTree = _tree()
	var mouse: Input.MouseMode = Input.mouse_mode
	var paused: bool = tree.paused
	tree.paused = true
	var view: HuntView = HuntView.new()
	view.add_to_group("admin_hunt")
	view.died.connect(func() -> void:
		GameManager.add_money(-25)
		GameManager.persist())
	view.closed.connect(func() -> void:
		if view.screen == "escaped":
			GameManager.add_money(75)
		GameManager.persist()
		tree.paused = paused
		view.queue_free())
	view.tree_exited.connect(func() -> void: Input.mouse_mode = mouse)
	tree.root.add_child(view)
	return "It is coming."


static func admin_stop_chase(_id: int) -> String:
	var view: HuntView = chase_view()
	if view == null:
		return "Nothing is chasing you."
	view.closed.emit()
	return "Called off."


static func admin_finish_day() -> String:
	if not can_finish():
		return "Sit down at your desk during a shift first."
	var hq: Node = _hq()
	var office: Node = _office()
	if hq.get("booth") != null and not hq.booth.seated:
		hq.sit_down()
	office.close_modal()
	office.end_day()
	return "Shift over."


static func admin_set_day(number: int) -> String:
	if not can_change_day():
		return "Not right now."
	var day: int = clampi(number, 1, GameManager.BOSS_DAY)
	GameManager.set_story_flag("lockout_pending", 0)
	if day >= GameManager.BOSS_DAY:
		GameManager.reach_boss_day()
		GameManager.persist()
		SceneManager.goto(GameManager.DAY16_SCENE, {"awaken": false})
	else:
		GameManager.campaign["day"] = day
		GameManager.campaign["day_state"] = {}
		GameManager.persist()
		SceneManager.goto(GameManager.OFFICE_SCENE)
	return "It is now day %d." % day
