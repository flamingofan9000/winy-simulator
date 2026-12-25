extends DesktopApp
## The Winy Incident: rebuild scrambled records from evidence gathered on shift.

signal restored

## Each fragment list survives the scramble and points at exactly one person.
const PROFILES: Array = [
	["winy_11", ["Thumbprint: ROUNDED", "Lunch: salad, centred"]],
	["winy", ["Thumbprint: WHORL", "Lunch: cheese sandwich"]],
	["tiny", ["Height: 0'11\"", "Lunch: one crouton"]],
	["biny", ["Signature: square blocks", "Lunch: two bytes of toast"]],
	["refurbished_winy", ["Thumbprint: PATCHWORK", "Signature: stitched"]],
	["winy_enterprise", ["Thumbprint: GRID SEAL", "Manager: The Board"]],
	["winy_10", ["Thumbprint: CLASSIC", "Department: Legacy Systems"]],
]

var choices: Array[String] = []
var done: bool = false

var _column: VBoxContainer
var _status: Label


func _build() -> void:
	if choices.is_empty():
		for i: int in PROFILES.size():
			choices.append("winy")
	add_child(text("Every record says 'Winy'. Use the EVIDENCE BOARD to give each one its real name.", 12, UIKit.BAD))
	var area: Array = UIKit.scroll_column(4)
	add_child(area[0])
	_column = area[1]
	_status = text("")
	add_child(_status)
	var button: Button = UIKit.button("RESTORE RECORDS", submit, Vector2(180, 28))
	button.name = "Submit"
	add_child(button)


func refresh() -> void:
	if _column == null:
		return
	UIKit.clear(_column)
	for i: int in PROFILES.size():
		var card: PanelContainer = UIKit.panel(Color.WHITE, UIKit.INK, 4)
		_column.add_child(card)
		var row: HBoxContainer = UIKit.hbox(6)
		card.add_child(row)
		var fragments: VBoxContainer = UIKit.vbox(0)
		fragments.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(fragments)
		fragments.add_child(text("RECORD %d - name: WINY" % (i + 1), 11, UIKit.BAD))
		for line: String in PROFILES[i][1]:
			fragments.add_child(text(line, 11))
		var pick: OptionButton = OptionButton.new()
		pick.name = "Pick%d" % i
		for j: int in Story.RESTORE_NAMES.size():
			pick.add_item(Catalog.character(Story.RESTORE_NAMES[j]).display_name, j)
		pick.select(Story.RESTORE_NAMES.find(choices[i]))
		pick.disabled = done
		pick.item_selected.connect(func(index: int) -> void: choices[i] = Story.RESTORE_NAMES[index])
		row.add_child(pick)


func submit() -> void:
	if done:
		return
	var wrong: int = 0
	for i: int in PROFILES.size():
		if choices[i] != str(PROFILES[i][0]):
			wrong += 1
	if wrong == 0:
		done = true
		_status.text = "All records restored."
		AudioManager.sfx("power_up")
		refresh()
		restored.emit()
	else:
		_status.text = "%d record(s) still disagree with the evidence. Check the board and try again." % wrong
		AudioManager.sfx("wrong")
