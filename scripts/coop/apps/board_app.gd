extends DesktopApp
## The evidence board every desk can read and pin to.

var _column: VBoxContainer
var _kind: OptionButton
var _entry: LineEdit


func _build() -> void:
	var area: Array = UIKit.scroll_column(3)
	add_child(area[0])
	_column = area[1]
	var row: HBoxContainer = UIKit.hbox(3)
	add_child(row)
	_kind = OptionButton.new()
	_kind.name = "Kind"
	for label: String in ["Record", "Discrepancy", "Camera", "Document", "Clue"]:
		_kind.add_item(label)
	_kind.select(1)
	row.add_child(_kind)
	_entry = LineEdit.new()
	_entry.name = "Entry"
	_entry.max_length = NetProtocol.MAX_TEXT
	_entry.placeholder_text = "What did you notice?"
	_entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_entry.text_submitted.connect(func(_text: String) -> void: add_entry())
	row.add_child(_entry)
	var add: Button = UIKit.button("Pin", add_entry, Vector2(40, 22), 11)
	add.name = "Add"
	row.add_child(add)
	var quick: Button = UIKit.button("Pin what I can see at my window", pin_visitor, Vector2(0, 22), 11)
	quick.name = "PinVisitor"
	add_child(quick)


func pin(kind: String, note: String) -> void:
	Net.send("board.add", {"kind": kind, "text": note})


func add_entry() -> void:
	if not _entry.text.strip_edges().is_empty():
		pin(["record", "discrepancy", "camera", "document", "clue"][_kind.selected], _entry.text)
		_entry.clear()


## Only what this player has actually looked at.
func pin_visitor() -> void:
	if session() == null or session().current() == null:
		desktop.notify("Shared Evidence", "Nobody is at your window.")
		return
	var visitor: Encounter = session().current()
	var seen: PackedStringArray = ["'%s'" % visitor.claim_name]
	if visitor.checked.has("card") and not visitor.card.is_empty():
		seen.append("card %s, %d-point seal" % [visitor.card.get("number", "?"), int(visitor.card.get("seal_points", 6))])
	if visitor.checked.has("thumb"):
		seen.append("thumb %s%s" % [visitor.thumb["pattern"], " with residue" if visitor.thumb["residue"] else ""])
	if visitor.checked.has("signature"):
		seen.append("signature %s%s" % [visitor.signature["style"], " traced" if visitor.signature["traced"] else ""])
	if seen.size() == 1:
		seen.append("nothing checked yet")
	pin("discrepancy", "%s: %s" % [Net.player_name, ", ".join(seen)])


func refresh() -> void:
	if _column == null:
		return
	UIKit.clear(_column)
	if Net.board.is_empty():
		_column.add_child(text("Nothing pinned yet. Suspicious records, discrepancies, camera sightings and clues go here.", 11))
	for entry: Dictionary in Net.board:
		var card: PanelContainer = UIKit.panel(Color("#fff7c8"), UIKit.INK, 3)
		_column.add_child(card)
		var row: HBoxContainer = UIKit.hbox(4)
		card.add_child(row)
		var note: Label = text("%s - %s  (%s, day %d)" % [str(entry["kind"]).to_upper(), entry["text"], entry["by"], int(entry["day"])], 11)
		note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(note)
		if Net.is_host or str(entry.get("seat", "")) == Net.my_seat():
			var remove: Button = UIKit.button("x", func() -> void: Net.send("board.remove", {"id": int(entry["id"])}), Vector2(20, 18), 10)
			remove.name = "Remove%d" % int(entry["id"])
			row.add_child(remove)
	var facts: Label = text("Facts you have verified: " + "  ".join(Story.facts(GameManager.day())), 10, UIKit.TEAL)
	_column.add_child(facts)
