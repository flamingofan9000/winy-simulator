extends DesktopApp
## Whoever is at the window, beside the file for the name they gave, with what
## they have said and what has been checked. It puts things side by side; the
## judging is still the employee's.

const SAID: Array = [["number", "Employee no.", "employee_no"], ["department", "Department", "department"], ["desk", "Desk", "desk"], ["manager", "Manager", "manager"], ["lunch", "Lunch", "lunch"], ["breakfast", "Breakfast", ""], ["phrase", "Pass-phrase", ""]]
const CHECKS: Array = [["card", "ID card"], ["thumb", "Thumb"], ["signature", "Signature"], ["questions", "Intercom"], ["database", "File"]]

var _shown: String = ""
var _body: VBoxContainer


func _build() -> void:
	var area: Array = UIKit.scroll_column(4)
	(area[0] as ScrollContainer).size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(area[0])
	_body = area[1]


## The visitor, the checks and the answers all change behind this window's back.
func _process(_delta: float) -> void:
	if _state() != _shown:
		refresh()


func _state() -> String:
	if session() == null:
		return "closed"
	var visitor: Encounter = session().current()
	if visitor == null:
		return "nobody"
	return "%s|%s|%s|%s" % [visitor.uid, str(visitor.checked.keys()), str(visitor.asked.keys()), str(session().database.get(visitor.claim_id, {}).has("held_by"))]


func refresh() -> void:
	if _body == null:
		return
	_shown = _state()
	UIKit.clear(_body)
	var visitor: Encounter = session().current() if session() != null else null
	if visitor == null:
		_body.add_child(text("Nobody is at the window."))
		return
	var record: Dictionary = session().database.get(visitor.claim_id, {})
	if not visitor.hold.is_empty():
		_show_hold(visitor)
	var head: HBoxContainer = UIKit.hbox(8)
	_body.add_child(head)
	head.add_child(_photo("AT THE WINDOW", visitor.look))
	if not record.is_empty():
		head.add_child(_photo("FILE PHOTO", Catalog.character(visitor.claim_id).look))
	var facts: VBoxContainer = UIKit.vbox(1)
	facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(facts)
	facts.add_child(text("Says they are %s" % visitor.claim_name, 15, UIKit.BLUE))
	if record.is_empty():
		facts.add_child(text("No file under that name.", 12, UIKit.BAD))
	elif record.has("held_by"):
		facts.add_child(text("Part of this file is with %s's department. Ask for it in the Employee Database." % record["held_by"], 12, UIKit.BAD))
	else:
		if session().is_corrupted(visitor.claim_id):
			facts.add_child(text("SYNC ERROR - this record cannot be trusted.", 12, UIKit.BAD))
		for fact: Array in [["No.", "employee_no"], ["Dept", "department"], ["Desk", "desk"], ["Manager", "manager"], ["Lunch", "lunch"], ["Height", "height"], ["Thumbprint", "thumb"]]:
			facts.add_child(text("%s: %s" % [fact[0], record.get(fact[1], "?")]))
	var done: PackedStringArray = []
	for check: Array in CHECKS:
		done.append("%s %s" % ["[x]" if visitor.checked.has(check[0]) else "[ ]", check[1]])
	_body.add_child(text("Checked so far:  " + "   ".join(done), 11, UIKit.TEAL))
	_show_answers(visitor, record)


func _photo(title: String, look: Dictionary) -> VBoxContainer:
	var column: VBoxContainer = UIKit.vbox(1)
	column.add_child(UIKit.label(title, 10, UIKit.TEAL))
	column.add_child(UIKit.picture(PortraitPainter.texture(look), Vector2(96, 128)))
	return column


func _show_answers(visitor: Encounter, record: Dictionary) -> void:
	_body.add_child(text("Said on the intercom:", 13, UIKit.BLUE))
	var any: bool = false
	for row: Array in SAID:
		if not visitor.asked.has(row[0]) or not visitor.answers.has(row[0]):
			continue
		any = true
		var line: String = "%s: %s" % [row[1], visitor.answers[row[0]]]
		if not str(row[2]).is_empty() and record.has(row[2]) and not record.has("held_by"):
			line += "   (file: %s)" % record[row[2]]
		_body.add_child(text(line))
	if not any:
		_body.add_child(text("Nothing yet. Their answers are noted here as you ask."))


func _show_hold(visitor: Encounter) -> void:
	var left: PackedStringArray = visitor.missing_checks()
	_body.add_child(text("SECURITY HOLD - " + ("cleared to stamp." if left.is_empty() else "no stamp until the checks are done."), 13, UIKit.BAD))
	if visitor.checked.has("lookup"):
		_body.add_child(text("PASS-PHRASE TODAY: %s" % visitor.hold["phrase"], 13, UIKit.BAD))
		return
	var reveal: Button = UIKit.button("Reveal today's pass-phrase", func() -> void:
		session().note_check("lookup")
		refresh(), Vector2(0, 24), 12)
	reveal.name = "Reveal"
	_body.add_child(reveal)
