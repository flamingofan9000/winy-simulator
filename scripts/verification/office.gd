extends Control
## The verification office: booth, desk, paperwork and the WinyOS monitor.

const VISITOR_SCENE: PackedScene = preload("res://scenes/characters/visitor_view.tscn")
const STAMPS: Array = [["winy", "APPROVE\nWINY", "#2f8f4e"], ["riny", "IDENTIFY\nRINY", "#b0302c"], ["staff", "STAFF\nPASS", "#2b5fb0"], ["reject", "REJECT", "#565b66"]]
const NAGS: Array[String] = [
	"Back up your computer to a Winy account! Your files miss the cloud.",
	"Your Winy account is 0% complete. It is also 0% existent.",
	"Sign in to Winy to sync your thumbprints across all your thumbs.",
	"Last chance to back up! (There will be 43 more last chances.)",
]

var session: OfficeSession
var desktop: WinyDesktop
var papers: WindowManager
var visitor_view: VisitorView
var pause_menu: PauseMenu
var incident: IncidentController
var modal: Modal
var report_panel: Control
var busy: bool = true
var finished: bool = false
var selected_stamp: String = ""
## Seconds of dramatic pause after a stamp; tests shorten it.
var pace: float = 1.0
var tutorial_step: int = -1

var _header: Label
var _patience: ProgressBar
var _form: Button
var _form_mark: Label
var _card_button: Button
var _cursor: Label
## Not a stamp, but picked up and put down like one.
const GUN: String = "gun"
## From this day something can pass for Winy, so the gun is always on the desk:
## taking it out only for the monster would give the monster away.
const HOLLOW_DAY: int = 4
var _warned: bool = false
var _gun_button: Button
var _desk_items: Array[Control] = []
var _desk_home: Array[Vector2] = []
## The chase, while there is one.
var hunt: HuntView
## Set by a view that shows an inspection its own way: (region, description).
var inspect_view: Callable
var _stamp_buttons: Dictionary = {}
var _booth_tabs: Array[Button] = []
var _scanner_tray: Button
var _monitor: Panel
var _hint: PanelContainer
var _hint_label: Label
var _announce_timer: float = 25.0
var _nag_timer: float = 40.0
var _wide: bool = false
var _day: DayDefinition


func _ready() -> void:
	if GameManager.campaign.is_empty():
		GameManager.load_campaign()
	session = OfficeSession.new()
	session.setup(mini(GameManager.day(), GameManager.LAST_DAY))
	_day = session.day_def
	Quota.open(_day.day, session.roster.size())
	# Subtitles sit over the monitor so they never hide the stamps.
	SceneManager.place_subtitles(420.0, 508.0, 510.0)
	_build_booth()
	_build_desk()
	_build_monitor()
	_build_header()
	papers = WindowManager.new()
	UIKit.place(papers, Rect2(0, 28, 960, 512))
	add_child(papers)
	_build_overlays()
	session.database_changed.connect(func() -> void:
		desktop.windows.refresh("database"))
	var mood: String = "office" if _day.corruption < 2 else "office_uneasy"
	if _day.corruption >= 5:
		mood = "incident"
	AudioManager.play_music(mood)
	AudioManager.set_tension(clampf((_day.corruption - 2) * 0.3, 0.0, 1.0))
	AudioManager.play_ambience("amb_office")
	var resumed: bool = int((GameManager.campaign.get("day_state", {}) as Dictionary).get("day", 0)) == _day.day
	if resumed:
		start_shift()
	else:
		session.save_state()
		var choice: Modal = show_modal("DAY %d - %s" % [_day.day, _day.title], (_day.memo + "\n\n" + Quota.memo()).strip_edges(), ["Clock in"],
			UIKit.BLUE, load("res://assets/sprites/logo_%s.png" % ("riny" if _day.corruption >= 4 else "winy")))
		choice.chosen.connect(func(_index: int) -> void:
			close_modal()
			start_shift())


# ---------------------------------------------------------------- layout

func _build_booth() -> void:
	visitor_view = VISITOR_SCENE.instantiate()
	UIKit.place(visitor_view, Rect2(0, 28, 390, 330))
	add_child(visitor_view)
	visitor_view.corruption = _day.corruption
	visitor_view.inspected.connect(inspect)
	_patience = ProgressBar.new()
	_patience.show_percentage = false
	UIKit.place(_patience, Rect2(120, 348, 150, 8))
	_patience.tooltip_text = "Visitor patience"
	add_child(_patience)
	if _day.two_booths:
		for i: int in 2:
			var tab: Button = UIKit.button("BOOTH %s" % ["A", "B"][i], switch_booth.bind(i), Vector2(70, 22), 11)
			tab.name = "Booth%d" % i
			tab.position = Vector2(4 if i == 0 else 312, 44)
			add_child(tab)
			_booth_tabs.append(tab)


func _desk_button(text: String, rect: Rect2, action: Callable, color: Color, node_name: String) -> Button:
	var button: Button = UIKit.button(text, action, rect.size, 11)
	button.name = node_name
	button.add_theme_stylebox_override("normal", UIKit.bevel(color))
	button.add_theme_stylebox_override("hover", UIKit.bevel(color.lightened(0.15)))
	button.add_theme_stylebox_override("pressed", UIKit.bevel(color.darkened(0.15), true))
	if color.get_luminance() < 0.45:
		for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			button.add_theme_color_override(state, Color.WHITE)
	# Sized once it is in the tree, so the game theme (not the default) measures the text.
	add_child(button)
	UIKit.place(button, rect)
	_desk_items.append(button)
	_desk_home.append(rect.position)
	return button


func _build_desk() -> void:
	var wood: TextureRect = TextureRect.new()
	wood.texture = load("res://assets/textures/floor_wood.png")
	wood.stretch_mode = TextureRect.STRETCH_TILE
	UIKit.place(wood, Rect2(0, 358, 390, 182))
	wood.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wood)
	_form = _desk_button("ENTRY FORM\n\n\n\n\n(stamp here)", Rect2(8, 364, 108, 130), stamp_form, Color("#f4f0e0"), "EntryForm")
	_form_mark = UIKit.label("", 24, UIKit.BAD)
	_form_mark.position = Vector2(18, 410)
	_form_mark.rotation = -0.2
	add_child(_form_mark)
	_card_button = _desk_button("ID CARD\n[ photo ]\n(pick up)", Rect2(122, 364, 112, 74), open_card, Color("#dfe6f4"), "IdCard")
	_scanner_tray = _desk_button("SCANNER\nDrag card here", Rect2(240, 364, 142, 40), scan.bind("card"), Color("#555b66"), "ScannerTray")
	var thumb: Button = _desk_button("THUMB\nPAD", Rect2(240, 408, 68, 52), scan.bind("thumb"), Color("#3f6f68"), "ThumbPad")
	thumb.visible = _day.features.has("thumb")
	var sign_pad: Button = _desk_button("SIGN\nPAD", Rect2(314, 408, 68, 52), open_signature, Color("#6a5a86"), "SignPad")
	sign_pad.visible = _day.features.has("signature")
	_desk_button("BAGS", Rect2(122, 442, 54, 46), open_belongings, Color("#a9784a"), "Belongings")
	_desk_button("INTER-\nCOM", Rect2(180, 442, 54, 46), open_intercom, Color("#c2554d"), "Intercom")
	_desk_button("MANUAL", Rect2(240, 464, 68, 28), open_manual, Color("#d9c24a"), "Manual")
	var x: float = 8.0
	for row: Array in STAMPS:
		var stamp: Button = _desk_button(row[1], Rect2(x, 492, 91, 42), select_stamp.bind(row[0]), Color(str(row[2])), "Stamp_" + str(row[0]))
		stamp.add_theme_font_size_override("font_size", 11)
		stamp.tooltip_text = "Hotkey: %s" % SettingsManager.binding_label("stamp_" + str(row[0]))
		_stamp_buttons[row[0]] = stamp
		x += 94.0
	(_stamp_buttons["staff"] as Button).visible = _day.day >= 3
	_gun_button = _desk_button("GUN (G)", Rect2(314, 464, 68, 28), select_stamp.bind(GUN), Color("#3a3f4a"), "Gun")
	_gun_button.tooltip_text = "Pick it up, then click whoever is not Winy. Be sure."
	_gun_button.visible = false
	if GameManager.has_upgrade("decorations"):
		var plant: TextureRect = UIKit.picture(load("res://assets/sprites/plant.png"), Vector2(34, 52))
		UIKit.place(plant, Rect2(356, 310, 34, 52))
		add_child(plant)


func _build_monitor() -> void:
	_monitor = Panel.new()
	_monitor.add_theme_stylebox_override("panel", UIKit.box(Color("#b8b2a0"), UIKit.INK, 2, 0))
	UIKit.place(_monitor, Rect2(390, 28, 570, 512))
	add_child(_monitor)
	desktop = WinyDesktop.new()
	desktop.session = session
	desktop.corruption = _day.corruption
	UIKit.place(desktop, Rect2(6, 6, 558, 500))
	_monitor.add_child(desktop)
	desktop.app_opened.connect(func(id: String) -> void:
		if id == "database":
			session.note_check("database")
			_advance_tutorial("database"))
	if GameManager.has_upgrade("monitor_space"):
		var widen: Button = UIKit.button("<>", toggle_wide, Vector2(26, 20), 10)
		widen.name = "Widen"
		widen.tooltip_text = "Second monitor"
		widen.position = Vector2(540, 478)
		_monitor.add_child(widen)


func toggle_wide() -> void:
	_wide = not _wide
	_monitor.position.x = 0.0 if _wide else 390.0
	_monitor.size.x = 960.0 if _wide else 570.0
	desktop.size.x = _monitor.size.x - 12.0
	_monitor.move_to_front()
	papers.move_to_front()
	_monitor.get_child(_monitor.get_child_count() - 1).position.x = _monitor.size.x - 30.0


func _build_header() -> void:
	var bar: PanelContainer = UIKit.panel(UIKit.INK, UIKit.INK, 3)
	UIKit.place(bar, Rect2(0, 0, 960, 28))
	add_child(bar)
	var row: HBoxContainer = UIKit.hbox(8)
	bar.add_child(row)
	_header = UIKit.label("", 13, Color.WHITE)
	_header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_header)
	var pause_button: Button = UIKit.button("Pause", func() -> void: pause_menu.open(), Vector2(60, 20), 11)
	pause_button.name = "PauseButton"
	row.add_child(pause_button)


func _build_overlays() -> void:
	_hint = UIKit.panel(Color("#fff7c8"), UIKit.INK, 6)
	_hint.position = Vector2(398, 396)
	_hint.custom_minimum_size = Vector2(330, 0)
	_hint.visible = false
	add_child(_hint)
	var column: VBoxContainer = UIKit.vbox(3)
	_hint.add_child(column)
	column.add_child(UIKit.label("TRAINING", 11, UIKit.BLUE))
	_hint_label = UIKit.label("", 12, UIKit.INK, true)
	_hint_label.custom_minimum_size.x = 316
	column.add_child(_hint_label)
	var row: HBoxContainer = UIKit.hbox(4)
	column.add_child(row)
	var next: Button = UIKit.button("Next tip", next_tip, Vector2(80, 20), 11)
	next.name = "NextTip"
	row.add_child(next)
	var skip: Button = UIKit.button("Skip training", end_tutorial, Vector2(90, 20), 11)
	skip.name = "SkipTips"
	row.add_child(skip)
	_cursor = UIKit.label("", 16, Color.WHITE)
	_cursor.add_theme_stylebox_override("normal", UIKit.box(Color(0, 0, 0, 0.8), Color.WHITE, 2, 5))
	_cursor.visible = false
	_cursor.z_index = 50
	add_child(_cursor)
	pause_menu = PauseMenu.new()
	pause_menu.z_index = 80
	add_child(pause_menu)
	pause_menu.save_requested.connect(func() -> void:
		session.save_state()
		pause_menu.status.text = "Shift saved.")
	pause_menu.quit_requested.connect(func() -> void:
		session.save_state()
		GameManager.to_menu())


# ---------------------------------------------------------------- flow

func start_shift() -> void:
	busy = false
	session.fill_booths()
	if session.is_day_complete():
		end_day()
		return
	show_current(true)
	if not _day.tutorial.is_empty() and not (GameManager.campaign["tutorials"] as Array).has(_day.day):
		tutorial_step = 0
		_show_tip()


func show_current(walk_in: bool) -> void:
	papers.close_all()
	select_stamp("")
	_form_mark.text = ""
	var visitor: Encounter = session.current()
	visitor_view.present(visitor, walk_in)
	_card_button.visible = visitor != null and not visitor.card.is_empty()
	_gun_button.visible = stamp_allowed(GUN)
	desktop.windows.refresh()
	for i: int in _booth_tabs.size():
		_booth_tabs[i].text = "BOOTH %s%s" % [["A", "B"][i], " <" if i == session.active else ""]
		_booth_tabs[i].disabled = session.booths[i] == null
	if visitor != null:
		visitor_view.say(visitor.greeting)
		if _day.day >= HOLLOW_DAY and not _warned:
			_warned = true
			desktop.notify("SECURITY", "Something has been passing for Winy. A gun has been left on your desk. Read the manual, and shoot nobody else.", 9.0)
		if not visitor.hold.is_empty():
			_form_mark.text = "HOLD"
			_form_mark.add_theme_color_override("font_color", Color("#d0781a"))
			_form_mark.scale = Vector2.ONE
			_form_mark.move_to_front()
			desktop.notify("SECURITY HOLD", "Computer: reveal the pass-phrase on Winy's file. Intercom: ask them for it. A match is WINY, anything else is RINY.", 9.0)


func switch_booth(index: int) -> void:
	if busy or session.booths[index] == null or index == session.active:
		return
	session.active = index
	show_current(false)


func show_modal(title: String, body: String, choices: Array, accent: Color = UIKit.BLUE, picture: Texture2D = null) -> Modal:
	# A card to answer is not something to stamp.
	select_stamp("")
	close_modal()
	modal = Modal.new()
	modal.setup(title, body, choices, accent, picture)
	modal.z_index = 60
	add_child(modal)
	pause_menu.move_to_front()
	return modal


func close_modal() -> void:
	if modal != null:
		remove_child(modal)
		modal.queue_free()
		modal = null


func _process(delta: float) -> void:
	_cursor.position = get_local_mouse_position() + Vector2(10, 8)
	var clock: int = 9 * 60 + int((session.roster.size() - session.visitors_left()) * 480.0 / maxf(1.0, session.roster.size()))
	desktop.set_clock("%d:%02d" % [clock / 60, clock % 60])
	Quota.count(int(session.report["correct"]))
	_header.text = "DAY %d  %s   |   %s   |   %s   |   %s  Wrong %d   |   Waiting: %d" % [
		_day.day, _day.title, Story.company_name(_company_day()), Quota.cash(GameManager.money()),
		"Right %d" % int(session.report["correct"]) if Quota.need() <= 0 else "Quota %d/%d" % [Quota.got(), Quota.need()],
		int(session.report["wrong"]), session.visitors_left()]
	if finished or modal != null:
		return
	_ambient(delta)
	if busy:
		return
	var visitor: Encounter = session.current()
	if visitor == null:
		return
	_patience.max_value = visitor.patience
	_patience.value = visitor.time_left
	if tutorial_step >= 0:
		return
	match session.tick(delta):
		"complain":
			visitor_view.say(visitor.definition().dialogue.pick("waiting", session.rng), "angry")
		"leave":
			busy = true
			visitor_view.say("That's it. I'm leaving.", "angry")
			session.timeout_leave()
			if visitor.character_id == "hollow":
				_hunt_then_depart()
			else:
				_depart(false)


func _hunt_then_depart() -> void:
	await _run_hunt()
	_depart(false)


## Late in the story the logo cannot make up its mind.
func _company_day() -> int:
	if _day.day >= 13 and int(Time.get_ticks_msec() / 2600.0) % 3 == 0:
		return 15
	return mini(_day.day, 14)


func _ambient(delta: float) -> void:
	_announce_timer -= delta
	if _announce_timer <= 0.0 and not _day.announcements.is_empty():
		_announce_timer = randf_range(45.0, 80.0)
		AudioManager.announce("PA: " + _day.announcements[randi() % _day.announcements.size()], 1.0 - _day.corruption * 0.05)
	_nag_timer -= delta
	if _nag_timer <= 0.0:
		_nag_timer = randf_range(55.0, 90.0)
		if not GameManager.has_upgrade("premium_license") and tutorial_step < 0:
			desktop.notify("Winy Account", NAGS[randi() % NAGS.size()])
	_apply_interface(session.ui_broken)


## KB-WINY-404 makes the desk drift until the update is rolled back.
func _apply_interface(broken: bool) -> void:
	desktop.ui_broken = broken
	for i: int in _desk_items.size():
		var shift: Vector2 = Vector2.ZERO
		if broken:
			shift = Vector2(((i * 37) % 9) - 4, ((i * 53) % 7) - 3)
		_desk_items[i].position = _desk_home[i] + shift
		_desk_items[i].rotation = 0.035 * ((i % 3) - 1) if broken else 0.0


# ---------------------------------------------------------------- tutorial

func _show_tip() -> void:
	_hint.visible = true
	_hint_label.text = _day.tutorial[tutorial_step]
	_hint.move_to_front()
	pause_menu.move_to_front()


func next_tip() -> void:
	if tutorial_step < 0:
		return
	tutorial_step += 1
	if tutorial_step >= _day.tutorial.size():
		end_tutorial()
	else:
		_show_tip()


func end_tutorial() -> void:
	tutorial_step = -1
	_hint.visible = false
	if not (GameManager.campaign["tutorials"] as Array).has(_day.day):
		(GameManager.campaign["tutorials"] as Array).append(_day.day)


## The staff stamp arrives on day three. The 3D desk hides the flat buttons, so
## this asks the calendar rather than looking at them.
func stamp_allowed(id: String) -> bool:
	if id == GUN:
		var visitor: Encounter = session.current()
		return visitor != null and (_day.day >= HOLLOW_DAY or bool(visitor.look.get("hollow", false)))
	return id != "staff" or _day.day >= 3


## Day one tips move on when the player does what they describe.
func _advance_tutorial(action: String) -> void:
	var expected: Array[String] = ["card", "database", "inspect", "stamp"]
	if _day.day == 1 and tutorial_step >= 0 and expected[tutorial_step] == action:
		next_tip()


# ---------------------------------------------------------------- paperwork

func _paper(id: String, title: String, body: Control, rect: Rect2) -> WinyWindow:
	papers.close(id)
	AudioManager.sfx("paper")
	var window: WinyWindow = papers.open(id, title, func() -> Control: return body, rect, {"paper": true})
	papers.move_to_front()
	pause_menu.move_to_front()
	if modal != null:
		modal.move_to_front()
	return window


func open_card() -> void:
	if session.current() == null or session.current().card.is_empty():
		return
	session.note_check("card")
	var view: IdCardView = IdCardView.new()
	view.show_card(session.current())
	var window: WinyWindow = _paper("card", "Identification Card", view, Rect2(60, 100, 312, 214))
	window.drag_released.connect(_on_card_dropped)
	_advance_tutorial("card")


func _on_card_dropped(window: WinyWindow, mouse: Vector2) -> void:
	if _scanner_tray.get_global_rect().has_point(mouse):
		papers.close(window.app_id)
		scan("card")


func scan(kind: String) -> void:
	var visitor: Encounter = session.current()
	if visitor == null or busy:
		return
	var window: WinyWindow = desktop.open_app("scanner")
	if kind == "thumb":
		if not visitor.thumb["available"]:
			visitor_view.say(str(visitor.thumb["excuse"]), "sweat")
		else:
			visitor_view.say(visitor.definition().dialogue.pick("thumb", session.rng))
	window.content.call("scan", kind)


func open_signature() -> void:
	var visitor: Encounter = session.current()
	if visitor == null or busy:
		return
	if not session.request_signature():
		visitor_view.say(str(visitor.signature["excuse"]), "sweat")
		return
	visitor_view.say(visitor.definition().dialogue.pick("sign", session.rng))
	var column: VBoxContainer = UIKit.vbox(3)
	column.add_child(UIKit.label("Signed just now:", 12))
	var live: SignatureView = SignatureView.new()
	live.name = "Live"
	live.custom_minimum_size = Vector2(290, 70)
	live.show_signature(str(visitor.signature["style"]), true, bool(visitor.signature["traced"]))
	column.add_child(live)
	var record: Dictionary = session.database.get(visitor.claim_id, {})
	column.add_child(UIKit.label("On file for %s:" % visitor.claim_name, 12))
	if record.is_empty():
		column.add_child(UIKit.label("Nothing on file under this identity.", 12, UIKit.BAD))
	else:
		var file: SignatureView = SignatureView.new()
		file.custom_minimum_size = Vector2(290, 70)
		file.show_signature(str(record["signature"]), false, false)
		column.add_child(file)
	if bool(visitor.signature["traced"]):
		column.add_child(UIKit.label("Faint dashed guide lines run beneath the ink.", 11, UIKit.BAD, true))
	if GameManager.has_upgrade("auto_signature") and not record.is_empty():
		var verdict: String = "COMPARATOR: match 96%"
		if bool(visitor.signature["traced"]):
			verdict = "COMPARATOR: match 100% - suspiciously perfect, likely traced"
		elif str(visitor.signature["style"]) != str(record["signature"]):
			verdict = "COMPARATOR: match 31% - mismatch"
		column.add_child(UIKit.label(verdict, 12, UIKit.BLUE, true))
	_paper("signature", "Signature Comparison", column, Rect2(50, 60, 310, 250))


func open_belongings() -> void:
	var visitor: Encounter = session.current()
	if visitor == null:
		return
	session.note_check("belongings")
	var column: VBoxContainer = UIKit.vbox(4)
	if visitor.belongings.is_empty():
		column.add_child(UIKit.label("Nothing but pocket lint.", 12))
	var detail: Label = UIKit.label("Choose an item to examine it.", 12, UIKit.TEAL, true)
	detail.name = "Detail"
	detail.custom_minimum_size.x = 260
	for i: int in visitor.belongings.size():
		var item: Dictionary = visitor.belongings[i]
		var button: Button = UIKit.button(str(item["name"]), func() -> void:
			detail.text = str(item["note"]), Vector2(260, 24), 12)
		button.name = "Item%d" % i
		column.add_child(button)
	column.add_child(detail)
	_paper("belongings", "Belongings Tray", column, Rect2(60, 80, 290, 220))


func open_intercom() -> void:
	var visitor: Encounter = session.current()
	if visitor == null or not _day.features.has("questions"):
		return
	var column: VBoxContainer = UIKit.vbox(3)
	var order: Array = EncounterGenerator.QUESTIONS.keys()
	var shuffle: RandomNumberGenerator = RandomNumberGenerator.new()
	shuffle.seed = hash(visitor.uid)
	while order.size() > 4:
		order.remove_at(shuffle.randi_range(0, order.size() - 1))
	if not visitor.hold.is_empty():
		var phrase: Button = UIKit.button("What is today's pass-phrase?", ask.bind("phrase"), Vector2(290, 24), 12)
		phrase.name = "Ask_phrase"
		column.add_child(phrase)
	for question: String in order:
		var button: Button = UIKit.button(EncounterGenerator.QUESTIONS[question], ask.bind(question), Vector2(290, 24), 12)
		button.name = "Ask_" + question
		column.add_child(button)
	if GameManager.has_upgrade("questions"):
		var trick: Button = UIKit.button("TRICK: " + session.trick_question(), ask_trick, Vector2(290, 24), 11)
		trick.name = "Trick"
		trick.clip_text = true
		column.add_child(trick)
	var accuse: Button = UIKit.button("\"Are you Riny?\"", func() -> void:
		if session.current() != null and not busy:
			visitor_view.say(session.accuse(), "angry"), Vector2(290, 24), 12)
	accuse.name = "Accuse"
	column.add_child(accuse)
	_paper("intercom", "Intercom", column, Rect2(40, 100, 316, 210 if visitor.hold.is_empty() else 240))


func ask(question: String) -> void:
	if session.current() == null or busy:
		return
	var answer: Dictionary = session.ask(question)
	visitor_view.say(str(answer["text"]), "angry" if answer["annoyed"] else "neutral")
	_advance_tutorial("inspect")


func ask_trick() -> void:
	if session.current() == null or busy:
		return
	visitor_view.say(session.ask_trick(), "neutral")


func open_manual() -> void:
	var rules: PackedStringArray = [
		"RULES THAT ARE ALWAYS TRUE",
		"1. Only Riny fakes things. Latex on a thumb, a traced signature, an ink mole or a seal without SIX points means: stamp RINY.",
		"2. A clean thumbprint or live signature cannot lie. Riny's thumb is ARCH; his signature HOOKS.",
		"3. Winy: thumb WHORL, signature LOOPS. Winy may forget his card, wear a hat or bandage, borrow a tie, sweat, or give old answers.",
		"4. Clothes, lunches, answers and belongings can mislead. Proof cannot.",
		"5. Registered staff who are not Winy get the STAFF PASS, if their own rule is met.",
		"6. No record, or a record that does not match: REJECT.",
		"",
		"STAFF RULES",
	]
	if _day.day >= 4:
		rules.insert(7, "7. THE HOLLOW ONE passes for Winy. Its eyes have no shine, its smile is a little too wide and its thumb has no ridges. No stamp works on it: SHOOT it. Stamp it, or keep it waiting, and it comes for you. Shoot anyone else and it is on you.")
	for id: String in Catalog.CHARACTER_IDS:
		var definition: CharacterDefinition = Catalog.character(id)
		if id != "winy" and id != "riny" and not definition.record.is_empty() and definition.first_day <= _day.day:
			rules.append("- %s: %s" % [definition.display_name, definition.rule_text])
	if _day.day >= 2:
		rules = PackedStringArray(["SECURITY HOLD (the form says HOLD)",
			"A good forger can fool the card, the face and both pads. No stamp goes down until you have revealed the pass-phrase on Winy's file (computer), asked for it (intercom) and scanned the thumb if one is offered.",
			"The same phrase means WINY. Any other means RINY.", ""]) + rules
	var area: Array = UIKit.scroll_column(4)
	for line: String in rules:
		var label: Label = UIKit.label(line, 12, UIKit.BLUE if line == line.to_upper() else UIKit.INK, true)
		label.custom_minimum_size.x = 300
		(area[1] as VBoxContainer).add_child(label)
	_paper("manual", "Verification Manual", area[0], Rect2(30, 30, 344, 330))


func inspect(region: String) -> void:
	var visitor: Encounter = session.current()
	if visitor == null or busy:
		return
	# With the gun in hand, pointing at them is not for looking.
	if selected_stamp == GUN:
		decide("shoot")
		return
	session.note_check("face")
	if inspect_view.is_valid():
		# The 3D desk looks closer instead of opening a window.
		inspect_view.call(region, describe(visitor, region))
		_advance_tutorial("inspect")
		return
	var rect: Rect2 = VisitorView.REGIONS[region][0]
	if region == "body":
		rect = Rect2(0, 0, 48, 64)
	var crop: AtlasTexture = AtlasTexture.new()
	crop.atlas = PortraitPainter.texture(visitor.look)
	var height: float = float(visitor.look.get("height", 1.0))
	if height < 0.99 and region != "body":
		var w: float = 48.0 * (0.45 + height * 0.55)
		rect = Rect2((48.0 - w) / 2 + rect.position.x * w / 48.0, 64.0 - 64.0 * height + rect.position.y * height, rect.size.x * w / 48.0, rect.size.y * height)
	crop.region = rect
	var column: VBoxContainer = UIKit.vbox(5)
	column.add_child(UIKit.picture(crop, Vector2(200, 150)))
	var label: Label = UIKit.label(describe(visitor, region), 12, UIKit.INK, true)
	label.name = "Description"
	label.custom_minimum_size.x = 200
	column.add_child(label)
	_paper("inspect", "Magnifier", column, Rect2(160, 70, 226, 250))
	_advance_tutorial("inspect")


func describe(visitor: Encounter, region: String) -> String:
	var look: Dictionary = visitor.look
	var accessory: String = str(look.get("accessory", ""))
	if bool(look.get("hollow", false)):
		if region == "eyes":
			return "Ordinary eyes. Flat black. No shine in them at all."
		if region in ["cheek_left", "cheek_right"]:
			return "The smile reaches further into this cheek than a smile should."
		if region == "body":
			return "About 5'6\". Standing very still."
	match region:
		"hair":
			if bool(look.get("hat", false)):
				return "A cap. The hair underneath is keeping quiet."
			var styles: Dictionary = {"tuft_l": "A cowlick curling to the LEFT.", "tuft_r": "A cowlick curling to the RIGHT.", "parted": "A neat parting.", "flat": "Flat, sensible hair.", "bald": "No hair. Very shiny."}
			return str(styles.get(look.get("hair_style", ""), "Hair."))
		"eyes":
			var eyes: Dictionary = {"dot": "Ordinary, hopeful eyes.", "sly": "Narrow eyes with scheming brows.", "big": "Big, freshly rounded eyes.", "square": "Square green pixels.", "tired": "Very tired eyes."}
			return str(eyes.get(look.get("eyes", "dot"), "Eyes.")) + (" Glasses." if bool(look.get("glasses", false)) else "")
		"cheek_left", "cheek_right":
			var side: String = "l" if region == "cheek_left" else "r"
			if accessory == "bandage_" + side:
				return "A bandage covers this cheek."
			if str(look.get("mole", "")) == side:
				if bool(look.get("smudged", false)):
					return "A mole... smeared sideways. It is INK."
				return "A mole on the %s side (as you see it)." % ("left" if side == "l" else "right")
			return "Smooth cheek. No mole."
		"tie":
			var pattern: String = str(look.get("tie_pattern", "none"))
			if pattern == "none":
				return "No tie at all."
			var colours: Dictionary = {"#2f8f4e": "green", "#b0302c": "red", "#d9822b": "orange", "#6c3fa0": "purple", "#2774d9": "blue", "#5aa9e6": "sky blue", "#c9a227": "gold", "#9a9a9a": "grey", "#00c2a8": "turquoise", "#3b7fb0": "steel blue"}
			var extra: String = " A little gold 'PRO' pin." if accessory == "gold_pin" else ""
			return "A %s tie, %s pattern.%s" % [colours.get(look.get("tie", ""), "mysterious"), pattern, extra]
	var tall: float = float(look.get("height", 1.0))
	var note: String = "About 5'6\"." if tall > 0.9 else "About 0'11\". A ruler was involved."
	var marks: Dictionary = {"watermark": " Faint diagonal 'TRIAL' stripes across the whole person.", "scanlines": " He flickers in horizontal lines.", "headset": " Wears a sales headset."}
	return note + str(marks.get(accessory, ""))


# ---------------------------------------------------------------- stamping

func select_stamp(stamp: String) -> void:
	if stamp == GUN and not stamp_allowed(GUN):
		return
	if not stamp.is_empty() and (busy or session.current() == null):
		return
	selected_stamp = "" if stamp == selected_stamp else stamp
	# The pointer itself becomes the stamp.
	_cursor.visible = false
	_show_pointer()
	visitor_view.aim(selected_stamp == GUN)
	if not selected_stamp.is_empty():
		_form.grab_focus()


func _show_pointer() -> void:
	if selected_stamp.is_empty():
		StampCursor.clear()
		return
	if selected_stamp == GUN:
		StampCursor.apply(GUN, Color("#ff4030"))
		return
	for row: Array in STAMPS:
		if row[0] == selected_stamp:
			StampCursor.apply(selected_stamp, Color(str(row[2])))


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_PAUSED:
			StampCursor.clear()
		NOTIFICATION_UNPAUSED:
			_show_pointer()
		NOTIFICATION_EXIT_TREE:
			StampCursor.clear()


func stamp_form() -> void:
	if selected_stamp == GUN:
		desktop.notify("Desk", "Point it at them, not at the form.", 3.0)
		return
	if selected_stamp.is_empty():
		desktop.notify("Desk", "Pick up a stamp first, then press the form.", 3.0)
		return
	decide(selected_stamp)


## Anything but a bullet on the Hollow One, and it comes through the glass.
static func starts_hunt(visitor: Encounter, stamp: String) -> bool:
	return visitor != null and visitor.character_id == "hollow" and stamp != "shoot"


## The thing at the window stops pretending.
func _lunge_at_glass() -> void:
	var visitor: Encounter = visitor_view.visitor
	if visitor != null:
		visitor.look["revealed"] = true
		visitor_view.refresh_look()
	visitor_view.say("That is not the word.", "angry")
	visitor_view.shake()
	AudioManager.sfx("roar", 0.6, 4.0)
	AudioManager.sfx("slam", 0.8)
	await get_tree().create_timer(1.4 * pace).timeout


func open_hunt(remote: bool) -> HuntView:
	if hunt != null:
		return hunt
	close_modal()
	papers.close_all()
	select_stamp("")
	end_tutorial()
	hunt = HuntView.new()
	hunt.remote = remote
	add_child(hunt)
	return hunt


func close_hunt() -> void:
	if hunt == null:
		return
	remove_child(hunt)
	hunt.queue_free()
	hunt = null


## Solo: the shift waits until you have survived it.
func _run_hunt() -> void:
	await _lunge_at_glass()
	open_hunt(false)
	hunt.died.connect(func() -> void:
		GameManager.add_money(-25)
		session.report["earnings"] = int(session.report["earnings"]) - 25)
	await hunt.closed
	# Called off from MENU, it pays nothing.
	if hunt.screen == "escaped":
		GameManager.add_money(75)
		session.report["earnings"] = int(session.report["earnings"]) + 75
		session.log_incident("Something was in the building. You are not to mention it.")
	close_hunt()


func decide(stamp: String) -> void:
	var visitor: Encounter = session.current()
	if busy or finished or visitor == null or modal != null or _held_back(visitor, stamp):
		return
	busy = true
	select_stamp("")
	papers.close_all()
	var result: Dictionary = session.decide(stamp)
	if stamp == "shoot":
		_bang()
	else:
		AudioManager.sfx("stamp")
	_form_mark.text = "BANG" if stamp == "shoot" else stamp.to_upper()
	for row: Array in STAMPS:
		if row[0] == stamp:
			_form_mark.add_theme_color_override("font_color", Color(str(row[2])))
	_form_mark.move_to_front()
	_form_mark.scale = Vector2(2.2, 2.2)
	create_tween().tween_property(_form_mark, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK)
	visitor_view.say(str(result["line"]), str(result["expression"]))
	_money_popup(int(result["reward"]))
	AudioManager.sfx("correct" if result["correct"] else "wrong")
	if not result["correct"]:
		visitor_view.shake()
		desktop.notify("Consequences", str(result["consequence"]), 8.0)
		session.log_incident(str(result["consequence"]))
	_advance_tutorial("stamp")
	await get_tree().create_timer(1.7 * pace).timeout
	if starts_hunt(visitor, stamp):
		await _run_hunt()
		_depart(false)
		return
	_depart(stamp == "winy" or stamp == "staff")


## A visitor on a security hold cannot be stamped until the checks are done.
func _held_back(visitor: Encounter, stamp: String) -> bool:
	var missing: PackedStringArray = visitor.missing_checks()
	if stamp == "shoot" or missing.is_empty():
		return false
	desktop.notify("SECURITY HOLD", "Not yet. First: %s." % "; ".join(missing), 7.0)
	AudioManager.sfx("wrong", 1.5, -8.0)
	return true


func _bang() -> void:
	_gun_button.visible = false
	AudioManager.sfx("slam", 1.7, 6.0)
	AudioManager.sfx("glitch", 0.7, -4.0)
	visitor_view.shake()
	if SettingsManager.flag("reduced_flashing"):
		return
	var flash: ColorRect = ColorRect.new()
	flash.color = Color(1.0, 0.92, 0.7, 0.85)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.z_index = 55
	UIKit.place(flash, Rect2(0, 0, 960, 540))
	add_child(flash)
	var tween: Tween = flash.create_tween()
	tween.tween_property(flash, "color:a", 0.0, 0.25)
	tween.tween_callback(flash.queue_free)


func _money_popup(amount: int) -> void:
	var label: Label = UIKit.label("%s$%d" % ["+" if amount >= 0 else "-", absi(amount)], 22, UIKit.GOOD if amount >= 0 else UIKit.BAD)
	label.add_theme_constant_override("outline_size", 4)
	label.add_theme_color_override("font_outline_color", Color.WHITE)
	label.position = Vector2(40, 370)
	add_child(label)
	var tween: Tween = create_tween()
	tween.tween_property(label, "position:y", 320.0, 1.0)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 1.0).set_delay(0.5)
	tween.tween_callback(label.queue_free)


func _depart(admitted: bool) -> void:
	visitor_view.leave(admitted)
	await get_tree().create_timer(0.7 * pace).timeout
	session.dismiss()
	session.save_state()
	papers.close_all()
	_form_mark.text = ""
	if session.is_day_complete():
		end_day()
		return
	var event: EventDefinition = session.roll_event() if session.visitors_left() > 0 else null
	if event != null:
		show_event(event)
	else:
		next_visitor()


func next_visitor() -> void:
	session.fill_booths()
	if session.current() == null:
		end_day()
		return
	busy = false
	show_current(true)


func show_event(event: EventDefinition) -> void:
	busy = true
	visitor_view.present(session.current(), false)
	var labels: Array = []
	for choice: Dictionary in event.choices:
		labels.append(choice["label"])
	AudioManager.sfx("notify")
	var box: Modal = show_modal(event.title, event.body, labels, Color("#7a4a1c"))
	box.chosen.connect(func(index: int) -> void:
		var choice: Dictionary = event.choices[index]
		var effects: PackedStringArray = choice["effects"]
		session.apply_effects(effects)
		session.log_incident("%s: %s" % [event.title, choice["result"]])
		if effects.has("db_swap"):
			desktop.notify("Database", "SYNC ERROR: two records need restoring.")
		if effects.has("ui_break"):
			desktop.notify("WinyOS", "Update installed. Something is slightly wrong everywhere.")
		session.save_state()
		var after: Modal = show_modal(event.title, str(choice["result"]), ["OK"], Color("#7a4a1c"))
		after.chosen.connect(func(_i: int) -> void:
			close_modal()
			next_visitor()))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if not selected_stamp.is_empty():
			select_stamp("")
		else:
			pause_menu.open()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT and not selected_stamp.is_empty():
		select_stamp("")
		return
	if event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).keycode == KEY_G and stamp_allowed(GUN):
		select_stamp(GUN)
		get_viewport().set_input_as_handled()
		return
	for row: Array in STAMPS:
		if event.is_action_pressed("stamp_" + str(row[0])) and stamp_allowed(str(row[0])):
			select_stamp(str(row[0]))
			get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- end of day

func end_day() -> void:
	busy = true
	papers.close_all()
	visitor_view.present(null)
	_card_button.visible = false
	select_stamp("")
	end_tutorial()
	if _day.day == GameManager.LAST_DAY:
		if incident == null:
			incident = IncidentController.new()
			incident.office = self
			incident.z_index = 40
			add_child(incident)
			pause_menu.move_to_front()
		return
	finished = true
	show_report()


func show_report() -> void:
	AudioManager.sfx("notify")
	report_panel = Control.new()
	report_panel.name = "Report"
	report_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	report_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	report_panel.z_index = 45
	add_child(report_panel)
	pause_menu.move_to_front()
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0.04, 0.06, 0.14, 0.92)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	report_panel.add_child(shade)
	var frame: PanelContainer = UIKit.panel(UIKit.PAPER, UIKit.INK, 14)
	UIKit.place(frame, Rect2(180, 30, 600, 480))
	report_panel.add_child(frame)
	var column: VBoxContainer = UIKit.vbox(6)
	frame.add_child(column)
	column.add_child(UIKit.label("DAILY PERFORMANCE REPORT - DAY %d" % _day.day, 18, UIKit.BLUE))
	var report: Dictionary = session.report
	var quota: String = Quota.verdict(Quota.settle(int(report["correct"])))
	var total: int = int(report["correct"]) + int(report["wrong"]) + int(report["unprocessed"])
	var percent: float = 100.0 if total == 0 else 100.0 * float(report["correct"]) / total
	column.add_child(UIKit.label("Rating %s    Accuracy %d%%    Correct %d    Mistakes %d    Walked out %d" % [
		session.rating(), roundi(percent), report["correct"], report["wrong"], report["unprocessed"]], 13))
	column.add_child(UIKit.label("Earnings today %s    Balance %s    Reputation %d/100" % [
		Quota.cash(int(report["earnings"])), Quota.cash(GameManager.money()), int(GameManager.campaign["reputation"])], 13))
	if not quota.is_empty():
		var line: Label = UIKit.label(quota, 13, UIKit.BAD if "MISSED" in quota else UIKit.TEAL)
		line.name = "QuotaLine"
		column.add_child(line)
	var area: Array = UIKit.scroll_column(3)
	column.add_child(area[0])
	var list: VBoxContainer = area[1]
	for section: Array in [["Mistakes", "mistakes", "None. Unnerving."], ["Unusual incidents", "incidents", "A normal day. Note that down."]]:
		list.add_child(UIKit.label(section[0], 13, UIKit.TEAL))
		if (report[section[1]] as Array).is_empty():
			list.add_child(UIKit.label(section[2], 12))
		for line: String in report[section[1]]:
			var label: Label = UIKit.label("- " + line, 12, UIKit.INK, true)
			label.custom_minimum_size.x = 540
			list.add_child(label)
	column.add_child(UIKit.label("Company feedback: " + session.feedback(), 12, UIKit.BLUE, true))
	var row: HBoxContainer = UIKit.hbox(10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(row)
	var store: Button = UIKit.button("Corporate Store", open_report_store, Vector2(150, 32))
	store.name = "Store"
	row.add_child(store)
	var next_text: String = "Back to Menu" if GameManager.replay else ("Retry Day" if Quota.bankrupt() else "Next Day")
	var next: Button = UIKit.button(next_text, finish_day, Vector2(150, 32))
	next.name = "NextDay"
	row.add_child(next)
	var menu: Button = UIKit.button("Save & Menu", func() -> void:
		session.save_state()
		GameManager.to_menu(), Vector2(150, 32))
	menu.name = "ReportMenu"
	row.add_child(menu)
	UIKit.focus(next)


func open_report_store() -> void:
	var store: DesktopApp = (load("res://scripts/desktop/apps/store_app.gd") as GDScript).new() as DesktopApp
	store.desktop = desktop
	var holder: PanelContainer = UIKit.panel(UIKit.PAPER, UIKit.INK, 8)
	UIKit.place(holder, Rect2(250, 50, 460, 440))
	var column: VBoxContainer = UIKit.vbox(4)
	holder.add_child(column)
	column.add_child(store)
	store.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var close: Button = UIKit.button("Back to report", func() -> void:
		holder.queue_free()
		session.save_state(), Vector2(140, 28))
	close.name = "CloseStore"
	column.add_child(close)
	report_panel.add_child(holder)


func finish_day() -> void:
	if GameManager.replay:
		GameManager.to_menu()
		return
	var campaign: Dictionary = GameManager.campaign
	if Quota.bankrupt():
		campaign["money"] = 50
		campaign["day_state"] = {}
		campaign["quota"] = {}
		GameManager.persist()
		GameManager.show_ending("bankruptcy", "continue")
		return
	var limit: int = [8, 6, 5][GameManager.difficulty()]
	Quota.charge_interest()
	GameManager.advance_day()
	if int(campaign["riny_admitted"]) >= limit:
		campaign["riny_admitted"] = 2
		GameManager.persist()
		GameManager.show_ending("riny_takeover", "continue")
		return
	SceneManager.goto(GameManager.OFFICE_SCENE)
