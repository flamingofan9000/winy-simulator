extends DesktopApp
## The Winy Incident, shared: everyone remembers a different part of the truth.

var facts: Array = []
var restored: Dictionary = {}
var choices: Dictionary = {}

var _column: VBoxContainer


func _build() -> void:
	add_child(text("Every record says 'Winy'. Your memories are partial: pin them to Shared Evidence and read your colleagues'.", 11, UIKit.BAD))
	var share: Button = UIKit.button("Pin my memories to Shared Evidence", pin_memories, Vector2(0, 24), 11)
	share.name = "PinMemories"
	add_child(share)
	var area: Array = UIKit.scroll_column(4)
	add_child(area[0])
	_column = area[1]


func pin_memories() -> void:
	for fact: String in facts:
		Net.send("board.add", {"kind": "clue", "text": fact})


func update_state(state: Dictionary) -> void:
	facts = state["facts"]
	restored = state["records"]
	refresh()


func submit(index: int) -> void:
	Net.send("incident.record", {"index": index, "name": str(choices.get(index, "winy"))})


func refresh() -> void:
	if _column == null:
		return
	UIKit.clear(_column)
	_column.add_child(text("YOU REMEMBER", 11, UIKit.BLUE))
	for fact: String in facts:
		_column.add_child(text("- " + fact, 11, UIKit.TEAL))
	var profiles: Array = preload("res://scripts/desktop/apps/recovery_app.gd").PROFILES
	for i: int in profiles.size():
		var card: PanelContainer = UIKit.panel(Color.WHITE, UIKit.INK, 3)
		_column.add_child(card)
		var row: HBoxContainer = UIKit.hbox(4)
		card.add_child(row)
		var fragments: VBoxContainer = UIKit.vbox(0)
		fragments.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(fragments)
		var done: bool = restored.has(str(i))
		fragments.add_child(text("RECORD %d - name: %s" % [i + 1, Catalog.character(restored[str(i)]).display_name.to_upper() if done else "WINY"], 11, UIKit.GOOD if done else UIKit.BAD))
		for line: String in profiles[i][1]:
			fragments.add_child(text(line, 11))
		if done:
			continue
		var pick: OptionButton = OptionButton.new()
		pick.name = "Pick%d" % i
		for j: int in Story.RESTORE_NAMES.size():
			pick.add_item(Catalog.character(Story.RESTORE_NAMES[j]).display_name, j)
		pick.select(maxi(0, Story.RESTORE_NAMES.find(str(choices.get(i, "winy")))))
		pick.item_selected.connect(func(index: int) -> void: choices[i] = Story.RESTORE_NAMES[index])
		row.add_child(pick)
		var file: Button = UIKit.button("File", submit.bind(i), Vector2(36, 22), 11)
		file.name = "File%d" % i
		row.add_child(file)
