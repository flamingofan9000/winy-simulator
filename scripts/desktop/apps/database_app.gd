extends DesktopApp
## Employee records, visit history and photograph comparison.

var selected: String = "winy"
var tab: int = 0

var _list: VBoxContainer
var _detail: VBoxContainer


func _build() -> void:
	var tabs: HBoxContainer = UIKit.hbox(2)
	add_child(tabs)
	var names: Array[String] = ["Record", "Visit History", "Photo Compare"]
	for i: int in names.size():
		var button: Button = UIKit.button(names[i], show_tab.bind(i), Vector2(0, 20), 11)
		button.name = "Tab%d" % i
		tabs.add_child(button)
	var body: HBoxContainer = UIKit.hbox(6)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(body)
	var left: Array = UIKit.scroll_column(2)
	(left[0] as ScrollContainer).custom_minimum_size.x = 116
	(left[0] as ScrollContainer).size_flags_horizontal = Control.SIZE_FILL
	body.add_child(left[0])
	_list = left[1]
	var right: Array = UIKit.scroll_column(3)
	body.add_child(right[0])
	_detail = right[1]


func show_tab(index: int) -> void:
	tab = index
	refresh()


func select(id: String) -> void:
	selected = id
	if session() != null:
		session().note_check("database")
	refresh()


func refresh() -> void:
	if session() == null or _list == null:
		return
	UIKit.clear(_list)
	UIKit.clear(_detail)
	var database: Dictionary = session().database
	for id: String in database:
		var record: Dictionary = database[id]
		var title: String = str(record["name"])
		if session().is_corrupted(id):
			title = "! " + title
		var button: Button = UIKit.button(title, select.bind(id), Vector2(108, 20), 11)
		button.name = "Rec_" + id
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if id == selected:
			button.add_theme_color_override("font_color", UIKit.BLUE)
			button.text = "> " + title
		_list.add_child(button)
	if not database.has(selected):
		selected = "winy"
	var current: Dictionary = database[selected]
	_show_phrase()
	match tab:
		0:
			_show_record(current)
		1:
			_show_history()
		2:
			_show_compare()


## Only for someone on a security hold, and only on the file they claim.
func _show_phrase() -> void:
	var visitor: Encounter = session().current()
	if selected != "winy" or visitor == null or visitor.hold.is_empty():
		return
	if visitor.checked.has("lookup"):
		_detail.add_child(UIKit.label("PASS-PHRASE TODAY: %s" % visitor.hold["phrase"], 13, UIKit.BAD, true))
		return
	var reveal: Button = UIKit.button("Reveal today's pass-phrase", func() -> void:
		session().note_check("lookup")
		refresh(), Vector2(0, 26), 12)
	reveal.name = "Reveal"
	_detail.add_child(reveal)


func _show_record(record: Dictionary) -> void:
	if session().is_corrupted(selected):
		_detail.add_child(text("SYNC ERROR - this record cannot be trusted.", 13, UIKit.BAD))
		var restore: Button = UIKit.button("RESTORE RECORD", func() -> void:
			session().restore_record(selected)
			AudioManager.sfx("power_up", 1.6)
			refresh(), Vector2(160, 24))
		restore.name = "Restore"
		_detail.add_child(restore)
	if record.has("held_by"):
		_detail.add_child(text("Part of this file is with %s's department." % record["held_by"], 12, UIKit.BAD))
		var ask: Button = UIKit.button("REQUEST FILE", func() -> void: session().request_file(selected), Vector2(160, 24))
		ask.name = "RequestFile"
		_detail.add_child(ask)
	var head: HBoxContainer = UIKit.hbox(6)
	_detail.add_child(head)
	var definition: CharacterDefinition = Catalog.character(selected)
	head.add_child(UIKit.picture(PortraitPainter.texture(definition.look), Vector2(72, 96)))
	var column: VBoxContainer = UIKit.vbox(1)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(column)
	column.add_child(text(str(record["name"]), 16, UIKit.BLUE))
	column.add_child(text(str(record.get("title", ""))))
	column.add_child(text("No. %s" % record["employee_no"]))
	column.add_child(text("Dept: %s" % record["department"]))
	column.add_child(text("Height: %s" % record.get("height", "?")))
	var facts: Array = [["Desk", "desk"], ["Manager", "manager"], ["Lunch", "lunch"], ["Hired", "hired"], ["Thumbprint", "thumb"]]
	for fact: Array in facts:
		var line: String = "%s: %s" % [fact[0], record.get(fact[1], "?")]
		if record.has("old_" + str(fact[1])):
			line += "  (previously %s)" % record["old_" + str(fact[1])]
		_detail.add_child(text(line))
	for extra: Array in [["binary", "Badge binary"], ["license", "License key"], ["cert", "Certificate serial"]]:
		if record.has(extra[0]):
			_detail.add_child(text("%s: %s" % [extra[1], record[extra[0]]]))
	_detail.add_child(text("Signature on file:"))
	if record.has("held_by"):
		_detail.add_child(text("(held elsewhere)"))
	else:
		var signature: SignatureView = SignatureView.new()
		signature.custom_minimum_size = Vector2(180, 44)
		signature.show_signature(str(record["signature"]), false, false)
		_detail.add_child(signature)
	_detail.add_child(text("Rule: %s" % record.get("rule", ""), 11, UIKit.TEAL))


func _show_history() -> void:
	var visitor: Encounter = session().current()
	if visitor == null:
		_detail.add_child(text("Nobody is at the window."))
		return
	session().note_check("history")
	_detail.add_child(text("Previous visits for '%s':" % visitor.claim_name, 13, UIKit.BLUE))
	for line: String in visitor.history:
		_detail.add_child(text("- " + line))
	var total: int = 0
	for entry: Dictionary in GameManager.campaign.get("history", []):
		if entry.get("claim", "") == visitor.claim_name:
			total += 1
	_detail.add_child(text("Entries under this name since you started: %d" % total, 11, UIKit.TEAL))


func _show_compare() -> void:
	var visitor: Encounter = session().current()
	if visitor == null:
		_detail.add_child(text("Nobody is at the window."))
		return
	session().note_check("face")
	_detail.add_child(text("File photo  /  ID card photo  /  Live camera", 11))
	var row: HBoxContainer = UIKit.hbox(4)
	_detail.add_child(row)
	var database: Dictionary = session().database
	if database.has(selected):
		row.add_child(UIKit.picture(PortraitPainter.texture(Catalog.character(selected).look), Vector2(84, 112)))
	if visitor.card.is_empty():
		row.add_child(text("no card"))
	else:
		var shown: String = "riny" if str(visitor.card.get("name", "")) == "Riny" else visitor.character_id
		if visitor.truth == "riny" and shown != "riny":
			shown = "winy"
		row.add_child(UIKit.picture(PortraitPainter.texture(Catalog.character(shown).look), Vector2(84, 112)))
	row.add_child(UIKit.picture(PortraitPainter.texture(visitor.look), Vector2(84, 112)))
	_detail.add_child(text("Compare the cowlick, mole side and tie. Clothes can be borrowed; hats hide hair; ink smears.", 11, UIKit.TEAL))
