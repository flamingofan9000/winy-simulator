extends DesktopApp
## Deleted things, some of them not deleted by anyone here.

var viewing: String = ""
var emptied: bool = false

var _column: VBoxContainer


func _build() -> void:
	var row: HBoxContainer = UIKit.hbox(4)
	add_child(row)
	var empty: Button = UIKit.button("Empty Bin", func() -> void:
		emptied = true
		viewing = ""
		desktop.notify("Recycle Bin", "Emptied the junk. Anything important refused to leave.")
		refresh(), Vector2(90, 22))
	empty.name = "Empty"
	row.add_child(empty)
	var area: Array = UIKit.scroll_column(3)
	add_child(area[0])
	_column = area[1]


func files() -> Dictionary:
	var day: int = session().day_def.day if session() != null else GameManager.day()
	var list: Dictionary = {}
	if not emptied:
		list["draft_resignation.doc"] = "Dear Winy, I quit. Signed, Winy. (Not sent. Neither of them.)"
		list["cat.bmp"] = "A very low resolution cat."
		list["meeting_about_meetings.txt"] = "Outcome: another meeting."
	if day >= 10:
		list["DO_NOT_OPEN.txt"] = "From the desk of the CEO, undated:\n\n'Remove the old registry from the system. If anyone checks their OWN record and finds nothing, tell them it is a database error. It is not a database error.'"
	return list


func open_file(name: String) -> void:
	viewing = name
	if name == "DO_NOT_OPEN.txt":
		GameManager.add_discovery("deleted_memo")
	refresh()


func refresh() -> void:
	if _column == null:
		return
	UIKit.clear(_column)
	var list: Dictionary = files()
	if list.is_empty():
		_column.add_child(text("The bin is empty. For now."))
	for name: String in list:
		var button: Button = UIKit.button(name, open_file.bind(name), Vector2(200, 20), 12)
		button.name = name.validate_node_name()
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_column.add_child(button)
	if list.has(viewing):
		_column.add_child(text(str(list[viewing])))
