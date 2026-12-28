extends Node
## Automated tests. Uses a separate save file, never the player's.
## Run: godot --headless --path . res://tests/test_runner.tscn -- --testmode
## One group: add --only=day16 (groups: data, save, menus, settings, update, office, desktop, events, incident, day16, clicks).

## Collects engine and script errors so they fail the run instead of scrolling past.
class ErrorCatcher extends Logger:
	var errors: Array[String] = []
	var _lock: Mutex = Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		_lock.lock()
		errors.append("%s:%d %s %s (%s)" % [file, line, code, rationale, function])
		_lock.unlock()


var catcher: ErrorCatcher = ErrorCatcher.new()
var passed: int = 0
var failures: Array[String] = []
var group: String = ""

## Scenes under test are swapped in as the "current scene" so goto() behaves as in game.
var _host: Node


func _ready() -> void:
	if not OS.get_cmdline_user_args().has("--testmode"):
		printerr("Run with -- --testmode so your save is left alone.")
		get_tree().quit(2)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	OS.add_logger(catcher)
	# Survive change_scene_to_file: move out of the current scene slot.
	_detach.call_deferred()


func _detach() -> void:
	var root: Window = get_tree().root
	get_parent().remove_child(self)
	root.add_child(self)
	get_tree().current_scene = null
	await _run()


func _run() -> void:
	var only: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--only="):
			only = argument.trim_prefix("--only=")
	for suffix: String in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute("user://test_winy_save.json" + suffix)
	SaveManager.data = SaveManager.default_data()
	for name: String in ["data", "save", "menus", "settings", "update", "office", "quota", "compat", "desktop", "events", "incident", "day16", "clicks"]:
		if only.is_empty() or only == name:
			group = name
			var before: int = failures.size()
			catcher.errors.clear()
			await call("test_" + name)
			var seen: Array[String] = []
			for error: String in catcher.errors:
				if not seen.has(error):
					seen.append(error)
			for error: String in seen:
				check(false, "engine error: " + error)
			print("[%s] %s" % [name, "ok" if failures.size() == before else "FAILED"])
	print("RESULT passed=%d failed=%d" % [passed, failures.size()])
	for line: String in failures:
		print("  FAIL ", line)
	AudioManager.stop_all()
	await _frames(3)
	get_tree().quit(0 if failures.is_empty() else 1)


# ---------------------------------------------------------------- helpers

func check(condition: bool, what: String) -> bool:
	if condition:
		passed += 1
	else:
		failures.append("%s: %s" % [group, what])
		print("  FAIL %s: %s" % [group, what])
	return condition


func _frames(count: int = 1) -> void:
	for i: int in count:
		await get_tree().process_frame


func _physics(count: int = 1) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _seconds(amount: float) -> void:
	await get_tree().create_timer(amount).timeout


## Waits until `condition` is true, up to `limit` seconds.
func _until(condition: Callable, limit: float = 8.0) -> bool:
	var spent: float = 0.0
	while spent < limit:
		if condition.call():
			return true
		await get_tree().process_frame
		spent += get_process_delta_time()
	return condition.call()


func _open(path: String, params: Dictionary = {}) -> Node:
	await _close()
	SceneManager.params = params
	var scene: Node = (load(path) as PackedScene).instantiate()
	get_tree().root.add_child(scene)
	get_tree().current_scene = scene
	await _frames(3)
	return scene


func _close() -> void:
	get_tree().paused = false
	await _until(func() -> bool: return not SceneManager.busy, 6.0)
	var scene: Node = get_tree().current_scene
	if scene != null and is_instance_valid(scene):
		get_tree().current_scene = null
		scene.queue_free()
	await _frames(2)


## The scene reached after a SceneManager.goto().
func _arrive(script_name: String, limit: float = 10.0) -> Node:
	await _until(func() -> bool:
		var scene: Node = get_tree().current_scene
		return not SceneManager.busy and scene != null and scene.get_script() != null and (scene.get_script() as Script).resource_path.ends_with(script_name), limit)
	return get_tree().current_scene


func _press(root: Node, node_name: String) -> bool:
	var button: BaseButton = root.find_child(node_name, true, false) as BaseButton
	if button == null:
		check(false, "button %s not found" % node_name)
		return false
	check(not button.disabled, "button %s is enabled" % node_name)
	button.pressed.emit()
	return true


func _fresh_campaign(difficulty: int = 1, day: int = 1) -> void:
	SaveManager.data = SaveManager.default_data()
	GameManager.replay = false
	SettingsManager.set_value("difficulty", difficulty, false)
	GameManager.campaign = GameManager.new_campaign(difficulty, 4343)
	GameManager.campaign["day"] = day
	GameManager.persist()


# ---------------------------------------------------------------- data

func test_data() -> void:
	for id: String in Catalog.CHARACTER_IDS:
		var definition: CharacterDefinition = Catalog.character(id)
		check(definition != null and definition.dialogue != null, "character %s loads with dialogue" % id)
	for day: int in range(1, 16):
		check(Catalog.day(day) != null and Catalog.day(day).day == day, "day %d definition" % day)
	for id: String in GameManager.UPGRADE_IDS:
		check(GameManager.upgrades.has(id), "upgrade %s loads" % id)
	for id: String in Catalog.EVENT_IDS:
		var event: EventDefinition = Catalog.event(id)
		check(event != null and not event.choices.is_empty(), "event %s has choices" % id)
	var database: Dictionary = Catalog.database()
	var total: int = 0
	var broken: Dictionary = {}
	var truths: Dictionary = {}
	for difficulty: int in 3:
		for day_number: int in range(1, 16):
			var day: DayDefinition = Catalog.day(day_number)
			for sample: int in 40:
				var rng: RandomNumberGenerator = RandomNumberGenerator.new()
				rng.seed = hash("%d-%d-%d" % [difficulty, day_number, sample])
				var learning: Dictionary = {"thumb": sample % 9, "signature": sample % 7, "card": sample % 5, "face": sample % 4}
				for character: String in EncounterGenerator.roster(day, rng):
					var visitor: Encounter = EncounterGenerator.generate(day, character, rng, {"difficulty": difficulty, "upgrades": [], "learning": learning, "history": []}, {"screenshot": sample % 11 == 0})
					total += 1
					truths[visitor.truth] = int(truths.get(visitor.truth, 0)) + 1
					var usable: bool = EncounterSolver.is_solvable(visitor, database) and EncounterSolver.decisive_count(visitor, database) >= 1
					# A trick question must never be the only way to the answer.
					visitor.trick["lie"] = bool(visitor.trick["would_lie"])
					usable = usable and EncounterSolver.is_solvable(visitor, database)
					if not usable:
						var key: String = "day %d diff %d %s truth=%s got=%s" % [day_number, difficulty, character, visitor.truth, EncounterSolver.solve(visitor, database)["verdict"]]
						broken[key] = int(broken.get(key, 0)) + 1
	print("  generated %d encounters, verdicts %s" % [total, str(truths)])
	for key: String in broken:
		check(false, "unsolvable x%d: %s" % [broken[key], key])
	check(broken.is_empty(), "all %d generated encounters are solvable" % total)


# ---------------------------------------------------------------- saving

func test_save() -> void:
	var path: String = "user://test_winy_save.json"
	var backup: String = "user://test_winy_save.bak"
	_fresh_campaign(2, 7)
	GameManager.campaign["money"] = 777
	GameManager.persist()
	GameManager.campaign["money"] = 888
	GameManager.persist()
	SaveManager.data = SaveManager.default_data()
	SaveManager.load_game()
	check(int(SaveManager.data["campaign"].get("money", 0)) == 888, "save round trip keeps money")
	check(SaveManager.data["campaign"]["day"] is int, "whole numbers come back as int")
	check(FileAccess.file_exists(backup), "a backup exists")

	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{ this is not a save")
	file.close()
	SaveManager.load_game()
	check(int(SaveManager.data["campaign"].get("money", 0)) == 777, "damaged save falls back to the backup")
	check(not SaveManager.load_warning.is_empty(), "the player is told about the damaged file")

	for suffix: String in [".json", ".bak"]:
		DirAccess.remove_absolute("user://test_winy_save" + suffix)
	file = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"day": 6, "cash": 321}))
	file.close()
	SaveManager.load_game()
	check(int(SaveManager.data.get("version", 0)) == SaveManager.CURRENT_VERSION, "v1 save migrates to the current version")
	check(int(SaveManager.data["campaign"].get("day", 0)) == 6, "v1 day survives migration")
	check(int(SaveManager.data["campaign"].get("money", 0)) == 321, "v1 money survives migration")
	GameManager.load_campaign()
	check(GameManager.campaign.has("learning") and GameManager.campaign.has("upgrades"), "migrated campaign gets missing fields")

	_fresh_campaign(1, 5)
	GameManager.start_replay(2)
	await _arrive("office.gd")
	check(GameManager.replay and GameManager.day() == 2, "replay opens the chosen day")
	GameManager.add_money(999)
	GameManager.advance_day()
	GameManager.end_replay()
	check(GameManager.day() == 5 and GameManager.money() == 100, "replay leaves the real run untouched")
	await _close()


# ---------------------------------------------------------------- menus

func test_menus() -> void:
	SaveManager.data = SaveManager.default_data()
	GameManager.campaign = {}
	var menu: Node = await _open(GameManager.MENU_SCENE)
	check((menu.find_child("Continue", true, false) as Button).disabled, "Continue is disabled without a save")
	check(menu.find_child("BossReplay", true, false) == null or not (menu.find_child("BossReplay", true, false) as Control).visible, "boss replay is hidden before completion")
	for name: String in ["Settings", "Gallery", "Credits", "DaySelect"]:
		if _press(menu, name):
			await _frames(3)
			check(menu.overlay != null, "%s opens a panel" % name)
			menu.close_overlay()
			await _frames(2)
			check(menu.overlay == null, "%s panel closes" % name)
	if _press(menu, "NewGame"):
		await _frames(2)
		if menu.overlay != null and menu.find_child("Choice1", true, false) != null:
			_press(menu, "Choice1")
		var office: Node = await _arrive("office.gd")
		check(office != null and GameManager.has_save() and GameManager.day() == 1, "New Game starts day 1")

	menu = await _open(GameManager.MENU_SCENE)
	check(not (menu.find_child("Continue", true, false) as Button).disabled, "Continue is enabled with a save")
	_press(menu, "Continue")
	await _arrive("office.gd")
	check((get_tree().current_scene.get_script() as Script).resource_path.ends_with("office.gd"), "Continue resumes the office")

	SaveManager.data["profile"]["day16_complete"] = true
	SaveManager.data["profile"]["day16_reached"] = true
	SaveManager.data["profile"]["furthest_day"] = 16
	menu = await _open(GameManager.MENU_SCENE)
	check(menu.find_child("BossReplay", true, false) != null, "boss replay unlocks after completion")
	if _press(menu, "BossReplay"):
		await _frames(2)
		(menu.find_child("caffeinated", true, false) as CheckBox).button_pressed = true
		_press(menu, "StartBoss")
		var day16: Node = await _arrive("day16.gd", 15.0)
		check(day16 != null and day16.boss_replay, "boss replay opens day 16")
		check(day16.modifiers.get("caffeinated", false), "boss replay keeps the chosen modifier")
	GameManager.end_replay()
	menu = await _open(GameManager.MENU_SCENE)
	_press(menu, "DaySelect")
	await _frames(2)
	_press(menu, "Day4")
	await _arrive("office.gd")
	check(GameManager.replay and GameManager.day() == 4, "Day Selection replays a day")
	GameManager.end_replay()

	for ending: String in Endings.ORDER:
		var screen: Node = await _open(GameManager.ENDING_SCENE, {"ending": ending, "then": "menu"})
		check(screen.find_child("Done", true, false) != null, "ending %s has a way out" % ending)
	_press(get_tree().current_scene, "Done")
	await _arrive("main_menu.gd")
	check((get_tree().current_scene.get_script() as Script).resource_path.ends_with("main_menu.gd"), "ending screen returns to the menu")
	await _close()


# ---------------------------------------------------------------- settings

func test_settings() -> void:
	SaveManager.data = SaveManager.default_data()
	GameManager.campaign = {}
	var holder: Node = Node.new()
	get_tree().root.add_child(holder)
	var early: SettingsPanel = SettingsPanel.new()
	holder.add_child(early)
	await _frames(2)
	check(early.find_child("Bind_interact", true, false) == null, "on-foot bindings are hidden before day 16")
	early.queue_free()
	SaveManager.data["profile"]["day16_reached"] = true
	var panel: SettingsPanel = SettingsPanel.new()
	holder.add_child(panel)
	await _frames(2)
	for child: Node in panel.find_children("*", "HSlider", true, false):
		var slider: HSlider = child
		var before: float = slider.value
		slider.value = slider.min_value
		slider.value = slider.max_value
		slider.value = before
	check(true, "sliders accept their range")
	for child: Node in panel.find_children("*", "CheckBox", true, false):
		(child as CheckBox).button_pressed = not (child as CheckBox).button_pressed
		(child as CheckBox).button_pressed = not (child as CheckBox).button_pressed
	var original: String = SettingsManager.binding("interact")
	panel.start_rebind("interact")
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = KEY_F
	event.keycode = KEY_F
	event.pressed = true
	Input.parse_input_event(event)
	await _frames(3)
	check(SettingsManager.binding("interact") == "key:%d" % KEY_F, "a key can be rebound (got %s)" % SettingsManager.binding("interact"))
	var pressed: InputEventKey = InputEventKey.new()
	pressed.physical_keycode = KEY_F
	pressed.pressed = true
	check(InputMap.event_is_action(pressed, "interact"), "the new key drives the action")
	SettingsManager.reset_keybinds()
	check(SettingsManager.binding("interact") == original, "reset restores the default key")
	SettingsManager.set_value("fov", 90.0)
	SaveManager.data["settings"] = SaveManager.data.get("settings", {})
	SaveManager.load_game()
	check(is_equal_approx(SettingsManager.number("fov"), 90.0), "settings persist after reload")
	SettingsManager.set_value("fov", 75.0)
	for bus: String in ["Master", "Music", "SFX", "Ambience", "Dialogue"]:
		check(AudioServer.get_bus_index(bus) >= 0, "audio bus %s" % bus)
	_press(panel, "Close")
	holder.queue_free()
	await _frames(2)


# ---------------------------------------------------------------- office

## Plays the current office day, stamping what the solver says (or `wrong`).
func _play_day(office: Node, wrong: bool = false) -> bool:
	office.pace = 0.02
	if office.modal != null:
		_press(office.modal, "Choice0")
	await _frames(2)
	office.end_tutorial()
	var guard: int = 0
	while not office.finished and office.incident == null and guard < 80:
		guard += 1
		if not await _until(func() -> bool: return office.finished or office.incident != null or office.modal != null or office.hunt != null or not office.busy, 8.0):
			return check(false, "day %d stalls" % office.session.day_def.day)
		if office.hunt != null:
			# The Hollow One. This run is about the desk, so survive it on the spot.
			office.hunt.screen = "escaped"
			office.hunt.closed.emit()
			await _until(func() -> bool: return office.hunt == null, 5.0)
			continue
		if office.finished or office.incident != null:
			break
		if office.modal != null:
			# A random event: take the first choice, then dismiss the result.
			_press(office.modal, "Choice0")
			await _frames(3)
			continue
		var visitor: Encounter = office.session.current()
		if visitor == null:
			return check(false, "no visitor but the day is not over")
		var day: DayDefinition = office.session.day_def
		var database: Dictionary = office.session.database
		if not office.session.corrupted.is_empty():
			for id: String in office.session.corrupted.duplicate():
				office.session.restore_record(id)
		var verdict: String = str(EncounterSolver.solve(visitor, database)["verdict"])
		if not check(verdict == visitor.truth, "day %d %s solvable in play (truth %s, got %s)" % [day.day, visitor.character_id, visitor.truth, verdict]):
			verdict = visitor.truth
		if wrong:
			verdict = "riny" if visitor.truth != "riny" else "winy"
		_clear_hold(office)
		office.decide(verdict)
		await _frames(1)
	return true


## What a player has to do before a held visitor can be stamped.
func _clear_hold(office: Node) -> void:
	var visitor: Encounter = office.session.current()
	if visitor == null or visitor.hold.is_empty():
		return
	office.session.note_check("lookup")
	office.session.ask("phrase")
	if visitor.thumb["available"]:
		office.session.perform_scan("thumb")


func test_update() -> void:
	check(Updater.newer("2.3.0", "2.2.0") and Updater.newer("v2.10", "2.9.5"), "a later version is newer")
	check(not Updater.newer("2.2.0", "2.2") and not Updater.newer("2.1.9", "2.2.0"), "the same or older one is not")
	var page: String = "https://github.com/%s/releases/download/v9/" % Updater.repo()
	var good: Dictionary = {"tag_name": "v9.0.0", "assets": [{"name": "WinySimulator.pck", "browser_download_url": page + "WinySimulator.pck", "digest": "sha256:ABC"}]}
	check(Updater.pick_asset(good).get("version") == "9.0.0", "a release from this game's page is accepted")
	var elsewhere: Dictionary = good.duplicate(true)
	elsewhere["assets"][0]["browser_download_url"] = "https://example.com/WinySimulator.pck"
	var unchecked: Dictionary = good.duplicate(true)
	unchecked["assets"][0].erase("digest")
	var odd: Dictionary = good.duplicate(true)
	odd["tag_name"] = "../../evil"
	check(Updater.pick_asset(elsewhere).is_empty() and Updater.pick_asset(unchecked).is_empty() and Updater.pick_asset(odd).is_empty(), "a file from elsewhere, without a checksum or with a path for a version is refused")
	check(not Updater.enabled(), "auto-update starts off")
	var menu: Node = await _open(GameManager.MENU_SCENE)
	_press(menu, "AutoUpdate")
	await _frames(3)
	check(menu.overlay is Modal and (menu.overlay as Modal).body_label.text == Updater.WARNING, "the button warns first")
	check(get_viewport().gui_get_focus_owner() == (menu.overlay as Modal).buttons[0], "Enter lands on No thanks")
	_press(menu.overlay, "Choice0")
	await _frames(2)
	check(not Updater.enabled() and menu.overlay == null, "No thanks leaves it off")
	_press(menu, "AutoUpdate")
	await _frames(2)
	_press(menu.overlay, "Choice1")
	await _frames(3)
	check(Updater.enabled(), "Enable turns it on")
	check((menu.find_child("AutoUpdate", true, false) as Button).text == "Auto-update: ON", "and the menu says so")
	_press(menu.overlay, "Choice1")
	await _frames(3)
	check(not Updater.enabled() and menu.overlay == null, "and it can be turned off again")


## WinyOS windows drag to any size, and the at-the-window app keeps up.
func _check_windows(office: Node) -> void:
	var desktop: WinyDesktop = office.desktop
	var window: WinyWindow = desktop.open_app("window")
	await _frames(3)
	check(window != null and window.content.find_child("*", true, false) != null, "At the Window opens")
	var start: Rect2 = Rect2(window.position, window.size)
	var host: Vector2 = (window.get_parent() as Control).size
	check(window.edge_at(window.size - Vector2(3, 3)) == Vector2i(1, 1) and window.edge_at(Vector2(2, 60)) == Vector2i(-1, 0), "the corner and sides can be taken hold of")
	check(window.edge_at(window.size * 0.5) == Vector2i.ZERO, "the middle cannot")
	window.resize_by(Vector2i(1, 1), Vector2(-2000, -2000), start)
	await _frames(2)
	check(window.size.x >= 180.0 and window.size.y >= 120.0 and window.size.x < start.size.x, "it shrinks, but not to nothing (%s)" % str(window.size))
	window.resize_by(Vector2i(1, 1), Vector2(2000, 2000), start)
	await _frames(2)
	check(is_equal_approx(window.end_position().x, host.x) and is_equal_approx(window.end_position().y, host.y), "and grows no further than the screen")
	var right: float = window.position.x + window.size.x
	window.resize_by(Vector2i(-1, 0), Vector2(-2000, 0), Rect2(window.position, window.size))
	check(window.position.x >= -0.5 and is_equal_approx(window.position.x + window.size.x, right), "dragging the left side leaves the right where it was")
	WinyWindow.remembered["window"] = Vector2(300, 220)
	desktop.windows.close("window")
	window = desktop.open_app("window")
	await _frames(2)
	check(window.size.is_equal_approx(Vector2(300, 220).max(window.get_combined_minimum_size())), "it reopens at the size it was left")
	WinyWindow.remembered.clear()
	desktop.windows.close("window")


func test_office() -> void:
	_fresh_campaign(1, 1)
	var office: Node = await _open(GameManager.OFFICE_SCENE)
	for day: int in range(1, 15):
		check(office.session.day_def.day == day, "office shows day %d" % day)
		await _play_day(office)
		if not check(office.report_panel != null, "day %d ends with a report" % day):
			return
		check(int(office.session.report["wrong"]) == 0, "day %d perfect play has no mistakes" % day)
		if GameManager.money() > 200 and not GameManager.has_upgrade("decorations"):
			GameManager.buy_upgrade("decorations")
		_press(office.report_panel, "Store")
		await _frames(2)
		_press(office.report_panel, "CloseStore")
		await _frames(2)
		_press(office.report_panel, "NextDay")
		await _frames(1)
		office = await _arrive("office.gd")
	check(GameManager.day() == 15, "fourteen days lead to day 15")
	await _close()

	# Mid-day save and resume.
	_fresh_campaign(1, 3)
	office = await _open(GameManager.OFFICE_SCENE)
	office.pace = 0.02
	_press(office.modal, "Choice0")
	await _frames(2)
	office.end_tutorial()
	var before: int = office.session.visitors_left()
	_clear_hold(office)
	office.decide(office.session.current().truth)
	await _until(func() -> bool: return not office.busy or office.modal != null)
	await _close()
	SaveManager.load_game()
	GameManager.load_campaign()
	office = await _open(GameManager.OFFICE_SCENE)
	check(office.session.visitors_left() == before - 1, "an interrupted day resumes where it stopped")
	check(int(office.session.report["correct"]) == 1, "the day's report survives a restart")
	await _close()

	# A terrible day still lets the story continue.
	for difficulty: int in 3:
		_fresh_campaign(difficulty, 9)
		GameManager.campaign["money"] = -90
		office = await _open(GameManager.OFFICE_SCENE)
		await _play_day(office, true)
		check(office.report_panel != null, "failing every visitor still reaches the report")
		_press(office.report_panel, "NextDay")
		var screen: Node = await _arrive("ending_screen.gd")
		check(screen != null, "a ruinous day leads to a consequence screen")
		_press(screen, "Done")
		office = await _arrive("office.gd")
		check((office.get_script() as Script).resource_path.ends_with("office.gd"), "and the game carries on afterwards")
		await _close()

	# Waiting too long.
	_fresh_campaign(2, 4)
	office = await _open(GameManager.OFFICE_SCENE)
	office.pace = 0.02
	_press(office.modal, "Choice0")
	await _frames(2)
	office.end_tutorial()
	var queue: int = office.session.visitors_left()
	office.session.current().time_left = 0.01
	await _until(func() -> bool: return office.session.current() != null and office.session.current().complained)
	office.session.current().time_left = 0.01
	await _until(func() -> bool: return office.session.visitors_left() < queue)
	check(office.session.visitors_left() == queue - 1, "an ignored visitor eventually leaves")
	await _close()


# ---------------------------------------------------------------- desktop

## An older player in the session pauses what they cannot see; leaving restores it.
func test_compat() -> void:
	_fresh_campaign(1, 6)
	Quota.open(5, 6)
	Net.active = true
	Net.players = {1: {"name": "Boss", "version": NetProtocol.game_version()}, 2: {"name": "Old", "version": "1.0.0"}}
	Compat.tag(Net.players)
	Compat.tag(Net.players)
	check(Net.players[2]["name"] == "Old [LOW-VER]" and Net.players[1]["name"] == "Boss", "the older player is marked, once")
	check(not Compat.has("quotas") and "1.0.0" in Compat.note(), "1.0.0 has no quotas")
	Quota.open(6, 6)
	var money: int = GameManager.money()
	check(Quota.need() == 0 and Quota.settle(0).is_empty() and GameManager.money() == money, "no quota and no fine meanwhile")
	Net.players.erase(2)
	check(Compat.has("quotas") and Compat.note().is_empty() and Quota.need() == 4, "today's quota applies once they leave")
	Net.players = {1: {"name": "Boss", "version": "1.1.0"}, 2: {"name": "Me"}}
	Compat.tag(Net.players)
	check(Net.players[1]["name"] == "Boss [LOW-VER]" and Compat.has("quotas"), "an older host is marked too")
	Net.active = false
	Net.players.clear()


## The day's target, the fine for missing it, and what debt does.
func test_quota() -> void:
	_fresh_campaign(1, 6)
	Quota.open(6, 6)
	check(Quota.need() == 4, "Normal asks for seven in ten")
	Quota.count(3)
	Quota.open(6, 9)
	check(Quota.need() == 4 and Quota.got() == 3, "a resumed shift keeps its figure")
	var money: int = GameManager.money()
	var result: Dictionary = Quota.settle(2)
	check(int(result["fine"]) == 80 and GameManager.money() == money - 80, "two short costs two fines")
	Quota.settle(0)
	check(GameManager.money() == money - 80, "it is only charged once")
	check("MISSED" in Quota.verdict(Quota.state()), "the report says so")

	_fresh_campaign(1, 1)
	Quota.open(1, 4)
	money = GameManager.money()
	Quota.settle(0)
	check(GameManager.money() == money, "the first day is free")

	_fresh_campaign(1, GameManager.LAST_DAY)
	Quota.open(GameManager.LAST_DAY, 8)
	check(Quota.need() == 0 and Quota.memo().is_empty(), "no quota on the last day")

	_fresh_campaign(1, 6)
	GameManager.campaign["money"] = -55
	Quota.open(6, 6)
	check("IN DEBT" in Quota.memo() and Quota.cash(-55) == "-$55", "debt is spelled out")
	check(not Quota.bankrupt(), "a little debt is survivable")
	Quota.charge_interest()
	check(GameManager.money() == -61 and int(GameManager.campaign["interest"]) == 6, "debt grows overnight")
	GameManager.campaign["money"] = -201
	check(Quota.bankrupt(), "past the limit the company closes")

	_fresh_campaign(1, 6)
	var office: Node = await _open(GameManager.OFFICE_SCENE)
	check(Quota.need() > 0 and "QUOTA" in _modal_text(office.modal), "the morning memo names the quota")
	_press(office.modal, "Choice0")
	await _frames(3)
	check("Quota 0/%d" % Quota.need() in office._header.text, "the header counts towards it")
	money = GameManager.money()
	office.show_report()
	await _frames(2)
	var line: Label = office.report_panel.find_child("QuotaLine", true, false)
	check(line != null and "MISSED" in line.text and GameManager.money() < money, "the report charges the fine")


func _modal_text(box: Node) -> String:
	var text: String = ""
	for label: Node in box.find_children("*", "Label", true, false):
		text += (label as Label).text + "\n"
	for label: Node in box.find_children("*", "RichTextLabel", true, false):
		text += (label as RichTextLabel).text + "\n"
	return text


func test_desktop() -> void:
	_fresh_campaign(1, 12)
	GameManager.campaign["money"] = 5000
	var office: Node = await _open(GameManager.OFFICE_SCENE)
	office.pace = 0.02
	_press(office.modal, "Choice0")
	await _frames(2)
	office.end_tutorial()
	var desktop: WinyDesktop = office.desktop
	await _check_windows(office)
	for id: String in WinyDesktop.APPS:
		var window: WinyWindow = desktop.open_app(id)
		await _frames(2)
		if not check(window != null and window.content != null, "app %s opens" % id):
			continue
		window.toggle_maximize()
		await _frames(1)
		window.toggle_maximize()
		window.minimize()
		await _frames(1)
		window.restore()
		check(window.visible, "app %s restores after minimising" % id)
		window.close()
		await _frames(1)
		check(desktop.windows.window(id) == null, "app %s closes" % id)

	var database: WinyWindow = desktop.open_app("database")
	await _frames(2)
	for tab: int in 3:
		database.content.call("show_tab", tab)
		await _frames(1)
	var scanner: WinyWindow = desktop.open_app("scanner")
	await _frames(2)
	for kind: String in ["card", "thumb"]:
		scanner.content.call("scan", kind)
		scanner.content.call("finish", kind)
		await _frames(1)
	var email: WinyWindow = desktop.open_app("email")
	await _frames(2)
	for i: int in Story.emails(12).size():
		email.content.call("open_mail", i)
		await _frames(1)
		var headers: Button = email.content.find_child("Headers", true, false) as Button
		if headers != null:
			headers.pressed.emit()
			await _frames(1)
	check(GameManager.has_discovery("email_header"), "email headers discovery")
	var cameras: WinyWindow = desktop.open_app("cameras")
	await _frames(3)
	for i: int in 6:
		cameras.content.call("show_camera", i)
		await _frames(2)
		cameras.content.call("flag_anomaly")
		await _frames(1)
		if GameManager.has_discovery("camera_glimpse"):
			break
	check(GameManager.has_discovery("camera_glimpse"), "camera discovery is reachable")
	var calculator: WinyWindow = desktop.open_app("calculator")
	await _frames(2)
	for key: String in ["4", "3", "0", "0", "+", "4", "3", "="]:
		calculator.content.call("press", key)
	check(GameManager.story_flag("vault") == 1, "calculator: 4300+43 opens the vault")
	var files: WinyWindow = desktop.open_app("files")
	await _frames(2)
	files.content.call("open_folder", "4343")
	await _frames(1)
	check(GameManager.has_discovery("hidden_folder"), "hidden folder discovery")
	var recycle: WinyWindow = desktop.open_app("recycle")
	await _frames(2)
	recycle.content.call("open_file", "DO_NOT_OPEN.txt")
	check(GameManager.has_discovery("deleted_memo"), "deleted memo discovery")
	var about: WinyWindow = desktop.open_app("about")
	await _frames(2)
	for i: int in 12:
		about.content.call("tap")
	check(GameManager.has_discovery("about_log"), "about box discovery")
	var store: WinyWindow = desktop.open_app("store")
	await _frames(2)
	for id: String in GameManager.UPGRADE_IDS:
		_press(store.content, "Buy_" + id)
		await _frames(1)
		check(GameManager.has_upgrade(id), "upgrade %s can be bought" % id)
	var settings: WinyWindow = desktop.open_app("settings")
	await _frames(2)
	_press(settings.content, "Wall2")
	await _frames(1)
	_press(settings.content, "Accent1")
	await _frames(1)
	office.session.apply_effects(PackedStringArray(["ui_break", "db_swap"]))
	await _frames(2)
	check(not office.session.corrupted.is_empty(), "records can be swapped")
	database = desktop.open_app("database")
	await _frames(2)
	database.content.call("show_tab", 0)
	database.content.call("select", office.session.corrupted[0])
	await _frames(2)
	_press(database.content, "Restore")
	await _frames(1)
	check(office.session.corrupted.is_empty(), "records can be restored")
	var update: WinyWindow = desktop.open_app("update")
	await _frames(2)
	update.content.call("start")
	update.content.call("finish")
	check(not office.session.ui_broken, "the update can be rolled back")

	# Everything on the desk opens something.
	for name: String in ["IdCard", "Belongings", "Intercom", "Manual", "ThumbPad", "SignPad"]:
		_press(office, name)
		await _frames(3)
	office.ask("lunch")
	office.ask("number")
	office.ask_trick()
	for region: String in VisitorView.REGIONS:
		office.inspect(region)
		await _frames(1)
	_press(office, "PauseButton")
	check(get_tree().paused and office.pause_menu.visible, "pause stops the shift")
	_press(office.pause_menu, "Save")
	_press(office.pause_menu, "Settings")
	await _frames(2)
	office.pause_menu.close()
	check(not get_tree().paused, "resume continues the shift")
	await _close()


# ---------------------------------------------------------------- events

func test_events() -> void:
	_fresh_campaign(1, 12)
	var office: Node = await _open(GameManager.OFFICE_SCENE)
	office.pace = 0.02
	_press(office.modal, "Choice0")
	await _frames(2)
	for id: String in Catalog.EVENT_IDS:
		var event: EventDefinition = Catalog.event(id)
		for index: int in event.choices.size():
			office.show_event(event)
			await _frames(2)
			_press(office.modal, "Choice%d" % index)
			await _frames(2)
			if check(office.modal != null, "event %s choice %d shows a result" % [id, index]):
				_press(office.modal, "Choice0")
				await _frames(2)
			check(office.modal == null, "event %s choice %d closes" % [id, index])
			# Keep queued extras from piling up.
			office.session.queued.clear()
	await _close()


# ---------------------------------------------------------------- day 15

func test_incident() -> void:
	_fresh_campaign(1, 15)
	var office: Node = await _open(GameManager.OFFICE_SCENE)
	await _play_day(office)
	if not check(office.incident != null, "day 15 triggers the incident"):
		return
	var incident: IncidentController = office.incident
	_press(office.modal, "Choice0")
	await _frames(2)
	check(incident.step == "ceo", "Riny applies to be CEO")
	_press(office.modal, "Choice1")
	await _frames(2)
	for i: int in 3:
		_press(office.modal, "Choice0")
		await _frames(2)
	check(incident.step == "denied", "the real Winy is denied")
	_press(office.modal, "Choice0")
	await _frames(3)
	check(incident.step == "restore", "record recovery opens")
	var recovery: WinyWindow = office.desktop.windows.window("recovery")
	if not check(recovery != null, "recovery window exists"):
		return
	recovery.close()
	await _frames(2)
	_press(incident, "IncidentBanner")
	await _frames(2)
	recovery = office.desktop.windows.window("recovery")
	if not check(recovery != null, "recovery can be reopened"):
		return
	recovery.content.call("submit")
	await _frames(1)
	check(incident.step == "restore", "wrong records are refused")
	var app: Node = recovery.content
	for i: int in app.PROFILES.size():
		app.choices[i] = str(app.PROFILES[i][0])
	app.call("submit")
	await _until(func() -> bool: return incident.step == "claimants", 6.0)
	if not check(incident.step == "claimants", "three claimants appear"):
		return
	await _frames(2)
	var real: int = 0
	var fake: int = 0
	for i: int in incident.claimants.size():
		if incident.claimants[i]["real"]:
			real = i
		else:
			fake = i
	_press(incident, "Claim%d" % fake)
	await _frames(2)
	check(incident.step == "claimants", "a wrong claimant does not end the day")
	_press(office.modal, "Choice0")
	await _frames(1)
	_press(incident, "Claim%d" % real)
	await _frames(2)
	_press(office.modal, "Choice0")
	await _frames(1)
	check(incident.step == "blackout", "lights go out")
	check(office.report_panel == null, "no end-of-day report after day 15")
	var day16: Node = await _arrive("day16.gd", 20.0)
	check(day16 != null and GameManager.day() == 16, "the night turns into day 16")
	check(bool(SaveManager.data["profile"]["day16_reached"]), "day 16 is remembered")
	await _close()


# ---------------------------------------------------------------- day 16

func _open_day16(params: Dictionary = {}) -> Node:
	var day16: Node = await _open(GameManager.DAY16_SCENE, params)
	day16.pace = 0.05
	await _physics(4)
	return day16


## Walks a physics body along the navigation mesh to see that a place can be reached.
func _path_reaches(day16: Node, from: Vector3, to: Vector3) -> bool:
	var navigation: RID = day16.viewport.find_world_3d().navigation_map
	var path: PackedVector3Array = NavigationServer3D.map_get_path(navigation, from, to, true)
	return not path.is_empty() and Vector2(path[-1].x - to.x, path[-1].z - to.z).length() < 2.2


func test_day16() -> void:
	_fresh_campaign(1, 16)
	var day16: Node = await _open_day16({"awaken": true})
	day16.pace = 0.05
	check(day16.state == "awaken" or day16.state == "explore", "day 16 starts at the desk")
	await _until(func() -> bool: return day16.state == "explore", 15.0)
	check(day16.state == "explore" and day16.player.active, "the player wakes and can move")
	var map: HeadquartersMap = day16.map
	await _physics(10)

	# Navigation: every room and terminal is reachable for Riny.
	var start: Vector3 = map.cell_center(Vector2i(9, 20))
	for room: String in HeadquartersMap.ROOMS:
		if room == "Closet 43" or room == "Maintenance":
			continue
		var goal: Vector3 = map.spawn_point(map.room_center(room), 0.0, 0.0)
		check(_path_reaches(day16, start, goal), "navigation reaches %s" % room)
	for id: String in map.terminals:
		var terminal: HQTerminal = map.terminals[id]
		check(_path_reaches(day16, start, terminal.global_position), "navigation reaches the %s terminal" % id)

	# Collision: walking into a wall does not leave the building.
	day16.player.global_position = map.cell_center(Vector2i(3, 20))
	day16.player.rotation.y = PI / 2
	Input.action_press("move_forward")
	await _physics(120)
	Input.action_release("move_forward")
	check(map.is_floor(map.world_to_cell(day16.player.global_position)), "walls stop the player")
	check(day16.player.global_position.x < map.cell_center(Vector2i(3, 20)).x - 1.0, "the player actually walks")

	# The office door opens and leads out; leaving triggers Riny.
	var door: HQDoor = map.doors["office_hall"]
	day16.player.global_position = map.cell_center(Vector2i(7, 20))
	day16.player.rotation.y = -PI / 2
	check(door.interact(day16.player.global_position).is_empty() and door.is_open, "the office door opens")
	await _physics(20)
	Input.action_press("move_forward")
	await _until(func() -> bool: return day16.state != "explore", 8.0)
	Input.action_release("move_forward")
	check(day16.state == "intro" or day16.state == "fight", "stepping into the hall starts the fight")
	await _until(func() -> bool: return day16.state == "fight", 8.0)
	var boss: RinyBoss = day16.boss
	check(boss.visible and boss.phase == 1 and boss.display_name() == "RINY", "phase 1 is RINY")

	# Riny hunts the player down from across the building.
	day16.player.global_position = map.cell_center(Vector2i(16, 17))
	day16.player.active = false
	day16.player.max_health = 100000.0
	day16.player.health = 100000.0
	boss.global_position = map.cell_center(Vector2i(3, 5))
	var reached: bool = await _until(func() -> bool: return boss.flat_distance() < 3.5, 30.0)
	check(reached, "Riny navigates from Security to the cubicles (ended %.1f m away)" % boss.flat_distance())
	var hurt: bool = await _until(func() -> bool: return day16.player.health < 100000.0, 10.0)
	check(hurt, "Riny's sword can hit")

	# ...and from every room to hiding places behind furniture, with every door in play.
	Engine.time_scale = 4.0
	var hideouts: Array[Vector2i] = [Vector2i(3, 20), Vector2i(15, 20), Vector2i(19, 5), Vector2i(2, 13), Vector2i(29, 20), Vector2i(29, 13), Vector2i(29, 7), Vector2i(28, 2), Vector2i(6, 5)]
	var index: int = 0
	for room: String in HeadquartersMap.ROOMS:
		if room == "Closet 43" or room == "Maintenance":
			continue
		var hideout: Vector2i = hideouts[index % hideouts.size()]
		index += 1
		if map.room_center(room).distance_to(map.cell_center(hideout)) < 12.0:
			hideout = hideouts[(index + 3) % hideouts.size()]
		boss.global_position = map.spawn_point(map.room_center(room), 0.0, 0.0)
		day16.player.global_position = map.cell_center(hideout)
		boss.state = RinyBoss.State.CHASE
		var found: bool = await _until(func() -> bool: return boss.flat_distance() < 3.5 and boss.can_see_target(), 60.0)
		check(found, "Riny gets from %s to %s (ended %.1f m away at %s)" % [room, str(hideout), boss.flat_distance(), str(map.world_to_cell(boss.global_position))])
	Engine.time_scale = 1.0

	# Blocking and parrying.
	day16.player.set_blocking(true)
	day16.player.block_age = 0.0
	day16.player.face(boss.global_position)
	check(day16.player.take_damage(10.0, boss.global_position) == "parried", "a fresh block parries")
	day16.player.block_age = 2.0
	check(day16.player.take_damage(10.0, boss.global_position) == "blocked", "a held block reduces damage")
	day16.player.set_blocking(false)

	# The stamp and stapler both damage him.
	boss.state = RinyBoss.State.CHASE
	day16.player.global_position = boss.global_position + Vector3(0, 0, 2.0)
	day16.player.face(boss.global_position)
	var health: float = boss.health
	day16.player.cooldown = 0.0
	day16.player.attack()
	check(boss.health < health, "the stamp damages Riny")
	day16.call("_give_stapler", 24)
	var spot: Vector3 = map.cell_center(Vector2i(9, 4))
	boss.global_position = spot + Vector3(1.5, 0, 0)
	day16.player.global_position = spot + Vector3(1.5, 0, 12.0)
	day16.player.face(boss.global_position)
	await _physics(2)
	health = boss.health
	day16.player.cooldown = 0.0
	day16.player.attack()
	check(boss.health < health, "the stapler hits at range")

	# Pickups.
	day16.player.health = 10.0
	day16.player.max_health = 100.0
	day16.player.active = true
	for pickup: HQPickup in day16.pickups:
		if pickup.kind == "coffee" and pickup.available:
			day16.player.global_position = pickup.position
			break
	await _physics(4)
	check(day16.player.health > 10.0, "coffee heals")
	for pickup: HQPickup in day16.pickups:
		day16.player.global_position = pickup.position
		await _physics(1)
	check(GameManager.has_discovery("lab_registry"), "the lab registry can be found")
	day16.player.max_health = 100000.0
	day16.player.health = 100000.0

	# Phase 2.
	boss.state = RinyBoss.State.CHASE
	day16.player.global_position = map.cell_center(Vector2i(10, 12))
	boss.take_damage(100000.0)
	await _until(func() -> bool: return day16.state == "fight" and boss.phase == 2, 10.0)
	if not check(boss.phase == 2 and day16.state == "fight", "phase 2 begins"):
		return
	check(boss.display_name() == "RINY PRO", "phase 2 is RINY PRO")
	check((map.doors["maint_exec"] as HQDoor).locked, "Riny Pro locks doors")
	for id: String in ["security", "cubicles", "break"]:
		check((map.terminals[id] as HQTerminal).state == "bad", "terminal %s is corrupted" % id)
	check(int(GameManager.campaign["boss"].get("phase", 0)) == 2, "phase 2 checkpoint")
	# New attacks fire and can be survived.
	boss.global_position = map.cell_center(Vector2i(10, 6))
	day16.player.global_position = map.cell_center(Vector2i(10, 10))
	await _physics(2)
	for attack: String in ["dash", "popups", "slash"]:
		boss.begin_attack(attack)
		await _until(func() -> bool: return boss.state == RinyBoss.State.CHASE or boss.state == RinyBoss.State.RECOVER, 6.0)
	day16.call("_spawn_decoys")
	await _physics(5)
	check(day16.call("_targets").size() >= 2, "decoys appear")

	# Restoring a terminal by holding interact.
	var terminal: HQTerminal = map.terminals["security"]
	boss.state = RinyBoss.State.DORMANT
	day16.player.global_position = terminal.global_position + Vector3(0, 0, 1.4)
	day16.player.face(terminal.global_position)
	await _physics(3)
	check(day16.call("corrupted_terminal_in_reach") == terminal, "the terminal can be targeted")
	health = boss.health
	Input.action_press("interact")
	await _until(func() -> bool: return terminal.state == "ok", 12.0)
	Input.action_release("interact")
	check(terminal.state == "ok", "holding interact restores the terminal")
	check(boss.health < health, "restoring it weakens Riny Pro")
	check(not (map.doors["maint_storage"] as HQDoor).locked, "and reopens its doors")

	# Die and retry from the checkpoint.
	day16.player.max_health = 100.0
	day16.player.health = 1.0
	day16.player.take_damage(50.0, day16.player.global_position + day16.player.forward())
	await _frames(3)
	check(day16.state == "dead", "running out of health ends the attempt")
	_press(day16.hud, "Retry")
	await _until(func() -> bool: return SceneManager.busy, 2.0)
	day16 = await _arrive("day16.gd", 15.0)
	day16.pace = 0.05
	await _until(func() -> bool: return day16.state == "fight", 10.0)
	boss = day16.boss
	map = day16.map
	check(boss.phase == 2 and day16.player.has_stapler, "retry restores the phase and the stapler")

	# Phase 3.
	day16.player.max_health = 100000.0
	day16.player.health = 100000.0
	day16.player.global_position = map.cell_center(Vector2i(10, 12))
	boss.take_damage(100000.0)
	await _until(func() -> bool: return day16.state == "fight" and boss.phase == 3, 10.0)
	if not check(boss.phase == 3, "phase 3 begins"):
		return
	check(boss.display_name() == "RINY ENTERPRISE EDITION", "phase 3 is the Enterprise Edition")
	for id: String in map.doors:
		check(not (map.doors[id] as HQDoor).locked, "door %s is unlocked for phase 3" % id)
	for i: int in 200:
		boss.state = RinyBoss.State.CHASE
		boss.take_damage(500.0)
	check(boss.health >= boss.max_health * 0.39 and day16.state == "fight", "protection stops an early kill")
	boss.begin_attack("slam")
	await _until(func() -> bool: return boss.state != RinyBoss.State.WINDUP, 6.0)
	day16.call("_swap_identity")
	check(day16.hud.identity.text != "IDENTITY: WINY", "Enterprise swaps the identity display")
	for id: String in ["server", "lab", "ceo", "cubicles", "break"]:
		var target: HQTerminal = map.terminals[id]
		if target.state == "bad":
			target.work(100.0, 1.0)
			await _frames(1)
	check(boss.terminals_restored == 3, "three terminals lift the protection")
	var guard: int = 0
	while boss.state != RinyBoss.State.DEFEATED and guard < 60:
		boss.state = RinyBoss.State.CHASE
		boss.take_damage(60.0)
		guard += 1
	check(boss.state == RinyBoss.State.DEFEATED, "Riny can be defeated")
	await _until(func() -> bool: return day16.state == "victory", 20.0)
	check(day16.state == "victory", "defeat animation leads to silence")
	check(day16.restored.size() == 6, "all six terminals counted")

	# Back to the desk.
	day16.player.active = true
	day16.player.global_position = map.cell_center(Vector2i(4, 20))
	day16.player.rotation.y = -PI / 2
	await _physics(3)
	check(day16.hud.prompt.text.contains("log in"), "the desk offers to log in (prompt: '%s')" % day16.hud.prompt.text)
	day16.start_finale()
	await _until(func() -> bool: return day16.finale.find_child("ClockOut", true, false) != null, 20.0)
	check(day16.finale.screen.text.contains("WELCOME BACK, WINY."), "the computer welcomes Winy back")
	check((day16.finale.notice.get_child(0) as Label).text.contains("43 unexcused absences"), "and reports 43 absences")
	_press(day16.finale, "ClockOut")
	await _frames(3)
	check(day16.credits != null, "credits roll")
	day16.credits.finish()
	var screen: Node = await _arrive("ending_screen.gd", 15.0)
	check(screen != null and SaveManager.data["profile"]["endings"].has("restored"), "the restored ending unlocks (%s)" % str(SaveManager.data["profile"]["endings"]))
	check(bool(SaveManager.data["profile"]["day16_complete"]), "day 16 completion is saved")
	await _close()

	# Every difficulty and modifier set loads and can start a fight.
	for difficulty: int in 3:
		GameManager.end_replay()
		GameManager.start_boss_replay({"difficulty": difficulty, "caffeinated": true, "glass": true, "bottomless": true, "tiny_riny": true, "no_hud": true})
		day16 = await _arrive("day16.gd", 15.0)
		day16.pace = 0.05
		day16.start_intro()
		await _until(func() -> bool: return day16.state == "fight", 8.0)
		check(day16.state == "fight" and day16.player.has_stapler, "boss replay fights at difficulty %d" % difficulty)
	GameManager.end_replay()
	await _close()


# ---------------------------------------------------------------- mouse hit testing

## True when the mouse over the middle of the named button actually lands on it.
func _hits(root: Node, node_name: String) -> void:
	var button: Control = root.find_child(node_name, true, false) as Control
	if not check(button != null and button.is_visible_in_tree(), "%s is on screen" % node_name):
		return
	var window: Window = get_tree().root
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = window.get_final_transform() * button.get_global_rect().get_center()
	motion.global_position = motion.position
	window.push_input(motion)
	await _frames(1)
	var hovered: Control = window.gui_get_hovered_control()
	check(hovered != null and (hovered == button or button.is_ancestor_of(hovered)),
		"%s can be clicked at window size %s (under the mouse: %s)" % [node_name, str(window.size), str(hovered.get_path()) if hovered != null else "nothing"])
	check(Rect2(Vector2.ZERO, Vector2(960, 540)).encloses(button.get_global_rect()), "%s is fully on screen %s" % [node_name, str(button.get_global_rect())])


func test_clicks() -> void:
	var sizes: Array[Vector2i] = [Vector2i(1280, 720)]
	if DisplayServer.get_name() != "headless":
		sizes = [Vector2i(1280, 720), Vector2i(960, 540), Vector2i(1600, 800), Vector2i(1000, 900)]
	# Every screen at normal text, then again at the largest UI scale.
	var passes: Array = []
	for window_size: Vector2i in sizes:
		passes.append([window_size, 1.0])
	passes.append([Vector2i(1280, 720), 1.35])
	for pass_info: Array in passes:
		var window_size: Vector2i = pass_info[0]
		SettingsManager.set_value("ui_scale", pass_info[1], false)
		if DisplayServer.get_name() != "headless":
			get_tree().root.size = window_size
			await _frames(4)
		SaveManager.data = SaveManager.default_data()
		GameManager.campaign = {}
		var menu: Node = await _open(GameManager.MENU_SCENE)
		for name: String in ["NewGame", "DaySelect", "Settings", "Gallery", "Credits", "AutoUpdate", "Quit"]:
			await _hits(menu, name)

		_fresh_campaign(1, 11)
		var office: Node = await _open(GameManager.OFFICE_SCENE)
		await _hits(office, "Choice0")
		_press(office.modal, "Choice0")
		await _seconds(1.0)
		office.end_tutorial()
		if not office.session.current().card.is_empty():
			await _hits(office, "IdCard")
		for name: String in ["EntryForm", "ScannerTray", "ThumbPad", "SignPad", "Belongings", "Intercom", "Manual",
				"Stamp_winy", "Stamp_riny", "Stamp_staff", "Stamp_reject", "PauseButton", "Booth1"]:
			await _hits(office, name)
		for id: String in ["database", "calculator"]:
			await _hits(office.desktop, str(WinyDesktop.APPS[id][0]).validate_node_name())
		office.desktop.open_app("calculator")
		await _frames(3)
		await _hits(office.desktop, "Key_0")
		_press(office, "PauseButton")
		await _frames(2)
		for name: String in ["Resume", "Save", "Settings", "Quit"]:
			await _hits(office.pause_menu, name)
		office.pause_menu.close()

		_fresh_campaign(1, 2)
		office = await _open(GameManager.OFFICE_SCENE)
		await _play_day(office)
		for name: String in ["Store", "NextDay", "ReportMenu"]:
			await _hits(office.report_panel, name)

		_fresh_campaign(1, 15)
		office = await _open(GameManager.OFFICE_SCENE)
		await _play_day(office)
		await _hits(office, "Choice0")
		office.close_modal()
		office.incident.show_claimants()
		await _frames(3)
		for i: int in 3:
			await _hits(office.incident, "Claim%d" % i)

		_fresh_campaign(1, 16)
		var day16: Node = await _open_day16()
		day16.pause_menu.open()
		await _frames(2)
		for name: String in ["Resume", "Settings", "Quit"]:
			await _hits(day16.pause_menu, name)
		day16.pause_menu.close()
		day16.player.take_damage(100000.0, day16.player.global_position)
		await _frames(3)
		for name: String in ["Retry", "Surrender", "DeathMenu"]:
			await _hits(day16.hud, name)

		_fresh_campaign(1, 16)
		day16 = await _open_day16()
		day16.pace = 0.02
		day16.state = "victory"
		day16.start_finale()
		await _until(func() -> bool: return day16.finale.find_child("ClockOut", true, false) != null, 10.0)
		await _frames(2)
		await _hits(day16.finale, "ClockOut")

		var screen: Node = await _open(GameManager.ENDING_SCENE, {"ending": "restored", "then": "menu"})
		await _frames(2)
		await _hits(screen, "Done")
	SettingsManager.set_value("ui_scale", 1.0, false)
	await _close()
