extends "res://scripts/verification/office.gd"
## The verification office in a session. Same booth, same desk, same WinyOS:
## only the verdicts, money and clock come from the host.

var link: CoopSession
var mode: String = "campaign"
var booth_state: String = "arriving"

var _awaiting: float = 0.0
var _visit: int = 0
var _note: Label
var _scores: PanelContainer
var _score_label: Label
var _time_left: float = 0.0
var _review: Control
var _review_owner: int = 0
var _report_button: Button


func _ready() -> void:
	mode = str(Net.lobby.get("mode", "campaign"))
	var number: int = 8 if mode == "showdown" else clampi(GameManager.day(), 1, GameManager.LAST_DAY)
	link = CoopSession.new()
	link.setup_mirror(number)
	if mode == "showdown":
		link.day_def.tutorial = PackedStringArray()
		link.day_def.title = "Verification Showdown"
	session = link
	_day = link.day_def
	SceneManager.place_subtitles(420.0, 508.0, 510.0)
	_build_booth()
	_build_desk()
	_build_monitor()
	_build_header()
	papers = WindowManager.new()
	UIKit.place(papers, Rect2(0, 28, 960, 512))
	add_child(papers)
	_build_overlays()
	_build_session_overlays()
	link.database_changed.connect(func() -> void: desktop.windows.refresh("database"))
	desktop.case_review_requested.connect(open_review)
	Net.message.connect(_on_message)
	Net.roster_changed.connect(_on_roster)
	var mood: String = "office" if _day.corruption < 2 else "office_uneasy"
	if _day.corruption >= 5:
		mood = "incident"
	AudioManager.play_music(mood)
	AudioManager.set_tension(clampf((_day.corruption - 2) * 0.3, 0.0, 1.0))
	AudioManager.play_ambience("amb_office")
	if mode == "showdown":
		_enter.call_deferred()
		desktop.notify.call_deferred("Showdown", "+100 per correct verdict, speed and streak bonuses, -75 per mistake.", 8.0)
	else:
		var memo: Modal = show_modal("DAY %d - %s" % [_day.day, _day.title],
			_day.memo + "\n\nEach employee has their own booth. Money, reputation and records are shared.\n" + Quota.memo(), ["Clock in"],
			UIKit.BLUE, load("res://assets/sprites/logo_%s.png" % ("riny" if _day.corruption >= 4 else "winy")))
		memo.chosen.connect(func(_index: int) -> void:
			close_modal()
			_enter())


func _enter() -> void:
	Net.send("scene.ready", {"screen": "office"})
	if not _day.tutorial.is_empty() and not (GameManager.campaign["tutorials"] as Array).has(_day.day):
		tutorial_step = 0
		_show_tip()


func _build_overlays() -> void:
	super()
	for connection: Dictionary in pause_menu.save_requested.get_connections():
		pause_menu.save_requested.disconnect(connection["callable"])
	for connection: Dictionary in pause_menu.quit_requested.get_connections():
		pause_menu.quit_requested.disconnect(connection["callable"])
	pause_menu.save_requested.connect(func() -> void:
		if Net.is_host:
			Net.game.save_now()
			pause_menu.status.text = "Shared campaign saved."
		else:
			pause_menu.status.text = "The host keeps the shared save.")
	pause_menu.quit_requested.connect(leave_session)


func leave_session() -> void:
	Net.leave()
	SceneManager.goto(Net.MENU_SCENE)


func _build_session_overlays() -> void:
	_note = UIKit.label("", 14, Color.WHITE, true)
	_note.name = "Waiting"
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.add_theme_constant_override("outline_size", 4)
	_note.add_theme_color_override("font_outline_color", UIKit.INK)
	UIKit.place(_note, Rect2(30, 130, 330, 80))
	_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_note)
	if mode == "showdown":
		_scores = UIKit.panel(Color(0.05, 0.08, 0.18, 0.92), Color("#ffe27a"), 5)
		_scores.position = Vector2(4, 30)
		_scores.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_scores)
		_score_label = UIKit.label("", 11, Color.WHITE)
		_score_label.name = "Scores"
		_scores.add_child(_score_label)
	pause_menu.move_to_front()


# ---------------------------------------------------------------- flow

func _process(delta: float) -> void:
	_cursor.position = get_local_mouse_position() + Vector2(10, 8)
	var done: int = int(link.report["correct"]) + int(link.report["wrong"]) + int(link.report["unprocessed"])
	var clock: int = 9 * 60 + int(done * 480.0 / maxf(1.0, done + link.visitors_left()))
	desktop.set_clock("%d:%02d" % [clock / 60, clock % 60])
	if mode == "showdown":
		_time_left = maxf(0.0, _time_left - delta)
		_header.text = "SHOWDOWN   |   %d:%02d left   |   Right %d  Wrong %d" % [int(_time_left) / 60, int(_time_left) % 60,
			int(link.report["correct"]), int(link.report["wrong"])]
	else:
		_header.text = "DAY %d  %s   |   %s   |   %s  Wrong %d   |   Your queue: %d  (department %d)" % [
			_day.day, _day.title, Quota.cash(GameManager.money()),
			"Right %d" % int(link.report["correct"]) if Quota.need() <= 0 else "Team quota %d/%d" % [Quota.got(), Quota.need()],
			int(link.report["wrong"]), link.visitors_left(), link.company_total]
	if _awaiting > 0.0:
		_awaiting -= delta
		if _awaiting <= 0.0:
			# The verdict never came back: ask the host what the desk looks like now.
			Net.send("scene.ready", {"screen": "office"})
	if finished:
		return
	_ambient(delta)
	var visitor: Encounter = link.current()
	if visitor == null or booth_state != "working":
		return
	visitor.time_left = maxf(0.0, visitor.time_left - delta * (0.5 if not _day.tutorial.is_empty() else 1.0))
	_patience.max_value = visitor.patience
	_patience.value = visitor.time_left


func _set_booth(state: String) -> void:
	booth_state = state
	busy = state != "working"
	match state:
		"done":
			_note.text = "Your queue is clear.\nWaiting for your colleagues. They can still send you visitors."
		"arriving":
			_note.text = "Waiting for the host..."
		_:
			_note.text = ""


func _show_desk(data: Dictionary) -> void:
	_awaiting = 0.0
	_visit += 1
	var same: bool = link.current() != null and data["visitor"] != null and link.current().uid == str(data["visitor"]["uid"])
	link.apply_state(data)
	var state: String = str(data["state"])
	# A desk refresh in the middle of a chase must not end it.
	if booth_state == "hunted" and state == "hunted":
		desktop.windows.refresh()
		return
	if link.current() != null:
		_set_booth("working" if state == "working" else "event")
		if not same:
			show_current(bool(data["walk_in"]))
		if str(data["from"]) != "" and not same:
			desktop.notify("Visitor Transfer", "This visitor was sent over by %s." % data["from"])
	else:
		_set_booth("done" if state == "done" else "arriving")
		visitor_view.present(null)
		_card_button.visible = false
		papers.close_all()
	desktop.windows.refresh()


func decide(stamp: String) -> void:
	var visitor: Encounter = link.current()
	if busy or finished or visitor == null or modal != null or _held_back(visitor, stamp):
		return
	select_stamp("")
	busy = true
	booth_state = "stamped"
	papers.close_all()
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
	_awaiting = 6.0
	Net.send("desk.stamp", {"uid": visitor.uid, "stamp": stamp})
	_advance_tutorial("stamp")


func _on_result(result: Dictionary) -> void:
	if link.current() == null or link.current().uid != str(result["uid"]):
		return
	_awaiting = 0.0
	booth_state = "stamped"
	busy = true
	link.report = result["report"]
	visitor_view.say(str(result["line"]), str(result["expression"]))
	_money_popup(int(result["reward"]))
	AudioManager.sfx("correct" if result["correct"] else "wrong")
	if not result["correct"]:
		visitor_view.shake()
		desktop.notify("Consequences", str(result["consequence"]), 8.0)
	if str(result["bonus"]) != "":
		desktop.notify("Teamwork", str(result["bonus"]))
	desktop.windows.refresh("incident")
	if bool(result.get("hunt", false)):
		_visit += 1
		var visit: int = _visit
		await get_tree().create_timer(1.2 * pace).timeout
		if visit == _visit:
			_begin_hunt()
		return
	_finish_visit(str(result["stamp"]) in ["winy", "staff"], 1.7)


## The host decides how the chase goes; this desk only plays it.
func _begin_hunt() -> void:
	if hunt != null:
		return
	booth_state = "hunted"
	busy = true
	await _lunge_at_glass()
	if booth_state == "hunted":
		_close_review()
		open_hunt(true)


## The visitor walks off, then this desk asks for the next one.
func _finish_visit(admitted: bool, pause: float) -> void:
	_visit += 1
	var visit: int = _visit
	await get_tree().create_timer(pause * pace).timeout
	if visit != _visit:
		return
	visitor_view.leave(admitted)
	await get_tree().create_timer(0.7 * pace).timeout
	if visit != _visit:
		return
	link.clear_visitor()
	papers.close_all()
	_form_mark.text = ""
	Net.send("desk.next", {})


func show_current(walk_in: bool) -> void:
	super(walk_in)
	_close_review()


func show_event(event: EventDefinition) -> void:
	_set_booth("event")
	var labels: Array = []
	for choice: Dictionary in event.choices:
		labels.append(choice["label"])
	AudioManager.sfx("notify")
	var box: Modal = show_modal(event.title, event.body, labels, Color("#7a4a1c"))
	box.chosen.connect(func(index: int) -> void:
		close_modal()
		Net.send("desk.choice", {"index": index}))


func _show_event_result(id: String, index: int) -> void:
	var event: EventDefinition = Catalog.event(id)
	if event == null:
		Net.send("desk.next", {})
		return
	var choice: Dictionary = event.choices[index]
	if (choice["effects"] as PackedStringArray).has("ui_break"):
		link.ui_broken = true
		desktop.notify("WinyOS", "Update installed. Something is slightly wrong everywhere.")
	var box: Modal = show_modal(event.title, str(choice["result"]), ["OK"], Color("#7a4a1c"))
	box.chosen.connect(func(_i: int) -> void:
		close_modal()
		Net.send("desk.next", {}))


func _end_hunt() -> void:
	if booth_state != "hunted":
		return
	booth_state = "stamped"
	# Let the "it left" card be read before the desk returns.
	if hunt != null and hunt.screen == "escaped":
		await get_tree().create_timer(3.0 * pace).timeout
	close_hunt()
	_finish_visit(false, 0.3)


# ---------------------------------------------------------------- messages

func _on_message(kind: String, data: Dictionary) -> void:
	match kind:
		"desk.state":
			_show_desk(data)
		"desk.database":
			link.apply_database(data["database"], data["corrupted"])
		"desk.time":
			if link.current() != null and link.current().uid == str(data["uid"]):
				link.current().time_left = float(data["left"])
		"desk.say":
			visitor_view.say(str(data["text"]), str(data["expression"]))
		"desk.result":
			_on_result(data)
		"hunt.start":
			if data.has("report"):
				link.report = data["report"]
			_awaiting = 0.0
			_visit += 1
			_begin_hunt()
		"hunt.state":
			if hunt != null:
				hunt.apply_state(data)
		"hunt.over":
			_end_hunt()
		"desk.left":
			link.report = data["report"]
			_set_booth("stamped")
			papers.close_all()
			select_stamp("")
			visitor_view.say("That's it. I'm leaving.", "angry")
			_finish_visit(false, 0.6)
		"desk.transferred":
			_set_booth("stamped")
			papers.close_all()
			select_stamp("")
			visitor_view.say("Another desk? Fine.", "angry")
			desktop.notify("Visitor Transfer", "Sent to %s." % data["to"])
			_finish_visit(false, 0.5)
		"desk.event":
			var event: EventDefinition = Catalog.event(str(data["id"]))
			if event != null:
				show_event(event)
		"desk.event_result":
			_show_event_result(str(data["id"]), int(data["index"]))
		"notice":
			AudioManager.sfx("notify")
			desktop.notify(str(data["title"]), str(data["text"]), 6.0)
		"announce":
			AudioManager.announce("PA: " + str(data["text"]), 1.0)
			desktop.notify("Management", str(data["text"]), 6.0)
		"msg":
			if int(data["from"]) != Net.my_id:
				desktop.notify(str(data["name"]), str(data["text"]), 6.0)
			desktop.windows.refresh("messenger")
		"chat":
			if int(data["from"]) == 0:
				desktop.notify("Management", str(data["text"]), 6.0)
		"board":
			desktop.windows.refresh("board")
		"log":
			desktop.windows.refresh("mplog")
		"wallet":
			desktop.windows.refresh("store")
		"shared":
			desktop.windows.refresh("store")
		"help.open":
			desktop.notify("Assistance requested", "%s wants a second opinion. Open Visitor Transfers." % data["name"], 8.0)
			desktop.windows.refresh("transfers")
		"help.closed":
			if int(data["owner"]) == _review_owner:
				_close_review()
			desktop.windows.refresh("transfers")
		"help.suggestion":
			desktop.notify("Second opinion", "%s suggests: %s. The decision is yours." % [data["name"], str(data["stamp"]).to_upper()], 9.0)
		"file.requested":
			desktop.notify("Department files", "%s needs a file you hold. Open Visitor Transfers." % data["name"], 9.0)
			desktop.windows.refresh("transfers")
		"file.received":
			desktop.notify("Department files", "The file arrived. Check the database again.")
			desktop.windows.refresh("database")
		"store.request":
			desktop.notify("Corporate Store", "%s wants to buy %s. Approve it in Shared Store." % [data["name"], CoopData.title(str(data["item"]))], 9.0)
			desktop.windows.refresh("store")
		"day.report":
			_show_coop_report(data)
		"day.ready":
			if _report_button != null and Net.is_host:
				_report_button.text = "Next Day (%s ready)" % ", ".join(PackedStringArray(data["names"]))
		"incident":
			_on_incident(data)
		"incident.wrong":
			desktop.notify("Record Recovery", "Those fragments do not fit that name.")
		"incident.wrong_claimant":
			if incident != null:
				(incident as CoopIncident).wrong_claimant()
		"showdown.score":
			_on_scores(data)
		"showdown.end":
			_show_leaderboard(data["rows"])


func _on_roster() -> void:
	desktop.windows.refresh("monitor")
	desktop.windows.refresh("transfers")
	desktop.windows.refresh("messenger")


func _on_incident(data: Dictionary) -> void:
	if incident == null:
		_set_booth("event")
		close_modal()
		_close_review()
		papers.close_all()
		select_stamp("")
		end_tutorial()
		visitor_view.present(null)
		_card_button.visible = false
		_note.text = ""
		var coop: CoopIncident = CoopIncident.new()
		coop.office = self
		coop.z_index = 40
		incident = coop
		add_child(coop)
		pause_menu.move_to_front()
	(incident as CoopIncident).apply(data)


# ---------------------------------------------------------------- helping a colleague

## Read-only look at a colleague's visitor. Nothing here can stamp.
func open_review(owner: int) -> void:
	if not Net.help_requests.has(owner):
		return
	_close_review()
	_review_owner = owner
	var request: Dictionary = Net.help_requests[owner]
	var visitor: Encounter = NetProtocol.unpack_visitor(request["visitor"])
	_review = PanelContainer.new()
	_review.name = "CaseReview"
	_review.add_theme_stylebox_override("panel", UIKit.box(UIKit.PAPER, UIKit.BLUE, 3, 8))
	_review.z_index = 46
	UIKit.place(_review, Rect2(20, 40, 440, 450))
	add_child(_review)
	var area: Array = UIKit.scroll_column(4)
	_review.add_child(area[0])
	var column: VBoxContainer = area[1]
	column.add_child(UIKit.label("CASE REVIEW for %s (you cannot decide it)" % request["name"], 13, UIKit.BLUE))
	var top: HBoxContainer = UIKit.hbox(10)
	column.add_child(top)
	top.add_child(UIKit.picture(PortraitPainter.texture(visitor.look), Vector2(96, 128)))
	var facts: VBoxContainer = UIKit.vbox(2)
	top.add_child(facts)
	facts.add_child(UIKit.label("Claims to be: %s" % visitor.claim_name, 12))
	if not visitor.hold.is_empty():
		facts.add_child(UIKit.label("SECURITY HOLD. On file: %s. They said: %s" % [visitor.hold["phrase"],
			visitor.answers["phrase"] if visitor.asked.has("phrase") else "(not asked yet)"], 11, UIKit.BAD, true))
	for line: String in link.card_report(visitor):
		facts.add_child(UIKit.label(line.trim_prefix("!"), 11, UIKit.BAD if line.begins_with("!") else UIKit.INK))
	if visitor.thumb["available"]:
		column.add_child(UIKit.label("Thumb: %s%s" % [visitor.thumb["pattern"], ", residue on the pad" if visitor.thumb["residue"] else ""], 12))
	else:
		column.add_child(UIKit.label("Thumb: not offered", 12))
	if visitor.signature["available"]:
		column.add_child(UIKit.label("Signature%s:" % (" (dashed guide lines underneath)" if visitor.signature["traced"] else ""), 12))
		var signature: SignatureView = SignatureView.new()
		signature.custom_minimum_size = Vector2(300, 56)
		signature.show_signature(str(visitor.signature["style"]), false, bool(visitor.signature["traced"]))
		column.add_child(signature)
	for item: Dictionary in visitor.belongings:
		column.add_child(UIKit.label("- %s: %s" % [item["name"], item["note"]], 11, UIKit.INK, true))
	column.add_child(UIKit.label("Your suggestion:", 12, UIKit.TEAL))
	var row: HBoxContainer = UIKit.hbox(4)
	column.add_child(row)
	for entry: Array in STAMPS:
		if entry[0] == "staff" and _day.day < 3:
			continue
		var button: Button = UIKit.button(str(entry[1]).replace("\n", " "), func() -> void:
			Net.send("help.suggest", {"owner": owner, "stamp": entry[0]})
			_close_review(), Vector2(0, 26), 10)
		button.name = "Suggest_" + str(entry[0])
		row.add_child(button)
	var close: Button = UIKit.button("Close", _close_review, Vector2(90, 24), 11)
	close.name = "CloseReview"
	column.add_child(close)
	pause_menu.move_to_front()


func _close_review() -> void:
	_review_owner = 0
	if _review != null:
		_review.queue_free()
		_review = null


# ---------------------------------------------------------------- reports

func _overlay(title: String, node_name: String) -> VBoxContainer:
	close_hunt()
	finished = true
	busy = true
	_awaiting = 0.0
	close_modal()
	_close_review()
	papers.close_all()
	select_stamp("")
	end_tutorial()
	_note.text = ""
	if report_panel != null:
		report_panel.queue_free()
	report_panel = ColorRect.new()
	report_panel.name = node_name
	(report_panel as ColorRect).color = Color(0.04, 0.06, 0.14, 0.93)
	report_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	report_panel.z_index = 45
	add_child(report_panel)
	var frame: PanelContainer = UIKit.panel(UIKit.PAPER, UIKit.INK, 14)
	UIKit.place(frame, Rect2(130, 30, 700, 480))
	report_panel.add_child(frame)
	var column: VBoxContainer = UIKit.vbox(6)
	frame.add_child(column)
	column.add_child(UIKit.label(title, 18, UIKit.BLUE))
	pause_menu.move_to_front()
	AudioManager.sfx("notify")
	return column


func _show_coop_report(data: Dictionary) -> void:
	var column: VBoxContainer = _overlay("DEPARTMENT PERFORMANCE REPORT - DAY %d" % int(data["day"]), "Report")
	var total: Dictionary = data["total"]
	var seen: int = int(total["correct"]) + int(total["wrong"]) + int(total["unprocessed"])
	column.add_child(UIKit.label("Combined accuracy %d%%    Correct %d    Mistakes %d    Walked out %d" % [
		100 if seen == 0 else roundi(100.0 * int(total["correct"]) / seen), total["correct"], total["wrong"], total["unprocessed"]], 13))
	column.add_child(UIKit.label("Earnings today %s    Shared balance %s    Reputation %d/100" % [
		Quota.cash(int(total["earnings"])), Quota.cash(int(data["money"])), int(data["reputation"])], 13))
	if not str(data.get("quota", "")).is_empty():
		var line: Label = UIKit.label(str(data["quota"]), 13, UIKit.BAD if "MISSED" in str(data["quota"]) else UIKit.TEAL)
		line.name = "QuotaLine"
		column.add_child(line)
	var area: Array = UIKit.scroll_column(3)
	column.add_child(area[0])
	var list: VBoxContainer = area[1]
	list.add_child(UIKit.label("Individual performance", 13, UIKit.TEAL))
	for row: Dictionary in data["rows"]:
		list.add_child(UIKit.label("%s:  %d%% accuracy,  %d right,  %d wrong,  %d walked out,  $%d" % [
			row["name"], row["accuracy"], row["correct"], row["wrong"], row["unprocessed"], row["earnings"]], 12))
	for section: Array in [["Mistakes", "mistakes", "None. Unnerving."], ["Unusual incidents", "incidents", "A normal day. Note that down."]]:
		list.add_child(UIKit.label(section[0], 13, UIKit.TEAL))
		if (total[section[1]] as Array).is_empty():
			list.add_child(UIKit.label(section[2], 12))
		for line: String in total[section[1]]:
			var label: Label = UIKit.label("- " + line, 12, UIKit.INK, true)
			label.custom_minimum_size.x = 640
			list.add_child(label)
	if bool(data["bankrupt"]):
		column.add_child(UIKit.label("The company is insolvent. Management would like a word.", 12, UIKit.BAD))
	var row: HBoxContainer = UIKit.hbox(10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(row)
	var store: Button = UIKit.button("Shared Store", open_report_store, Vector2(150, 32))
	store.name = "Store"
	row.add_child(store)
	_report_button = UIKit.button("Next Day" if Net.is_host else "Ready", func() -> void:
		Net.send("report.ready", {})
		if not Net.is_host:
			_report_button.text = "Waiting for the host"
			_report_button.disabled = true, Vector2(220, 32))
	_report_button.name = "NextDay"
	row.add_child(_report_button)
	var menu: Button = UIKit.button("Leave Session", leave_session, Vector2(150, 32))
	menu.name = "ReportMenu"
	row.add_child(menu)


func open_report_store() -> void:
	var store: DesktopApp = (load("res://scripts/coop/apps/coop_store_app.gd") as GDScript).new() as DesktopApp
	store.desktop = desktop
	var holder: PanelContainer = UIKit.panel(UIKit.PAPER, UIKit.INK, 8)
	UIKit.place(holder, Rect2(230, 40, 500, 460))
	var column: VBoxContainer = UIKit.vbox(4)
	holder.add_child(column)
	column.add_child(store)
	store.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var close: Button = UIKit.button("Back to report", holder.queue_free, Vector2(140, 28))
	close.name = "CloseStore"
	column.add_child(close)
	report_panel.add_child(holder)
	store.refresh()
	var update: Callable = func(kind: String, _data: Dictionary) -> void:
		if kind in ["shared", "wallet", "store.request"]:
			store.refresh()
	Net.message.connect(update)
	holder.tree_exiting.connect(func() -> void: Net.message.disconnect(update))


# ---------------------------------------------------------------- showdown

func _on_scores(data: Dictionary) -> void:
	_time_left = float(data["left"])
	if _score_label == null:
		return
	var lines: PackedStringArray = []
	for row: Dictionary in data["rows"]:
		lines.append("%s  %d" % [row["name"], row["score"]])
	_score_label.text = "\n".join(lines)


func _show_leaderboard(rows: Array) -> void:
	if _scores != null:
		_scores.visible = false
	var column: VBoxContainer = _overlay("VERIFICATION DEPARTMENT SHOWDOWN - FINAL", "Leaderboard")
	var place: int = 0
	for row: Dictionary in rows:
		place += 1
		column.add_child(UIKit.label("%d.  %s   -   %d points   (%d right, %d wrong, %d%% accuracy)" % [
			place, row["name"], row["score"], row["correct"], row["wrong"], row["accuracy"]], 15, UIKit.GOOD if place == 1 else UIKit.INK))
	column.add_child(UIKit.label("Accurate matches of five cases or more earned up to 200 bonus points. Your campaign saves were not touched.", 11, UIKit.INK, true))
	var lobby_button: Button = UIKit.button("Return everyone to the lobby" if Net.is_host else "Waiting for the host",
		func() -> void: Net.game.return_to_lobby(), Vector2(260, 34))
	lobby_button.name = "ToLobby"
	lobby_button.disabled = not Net.is_host
	column.add_child(lobby_button)
	var menu: Button = UIKit.button("Leave Session", leave_session, Vector2(180, 30))
	menu.name = "ReportMenu"
	column.add_child(menu)
