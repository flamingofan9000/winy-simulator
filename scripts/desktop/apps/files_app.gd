extends DesktopApp
## A small file system with one folder that should not be there.

var folder: String = ""
var viewing: String = ""

var _path: Label
var _column: VBoxContainer


func _build() -> void:
	_path = text("", 11, UIKit.TEAL)
	add_child(_path)
	var area: Array = UIKit.scroll_column(3)
	add_child(area[0])
	_column = area[1]


func tree() -> Dictionary:
	var day: int = session().day_def.day if session() != null else GameManager.day()
	var folders: Dictionary = {
		"Documents": {"welcome.txt": "Welcome to Winy Company. Your work matters to at least one person.",
			"handbook.txt": "Rule 1: Winy is Winy. Rule 2: Riny is not. Rule 3: see Rule 1."},
		"Pictures": {"team_photo.bmp": "Twelve people in the same tie. Caption: 'Which one?'"},
		"Downloads": {"definitely_not_virus.exe": "It is a picture of a sandwich. It will not run."},
	}
	if day >= 7:
		folders["Documents"]["maintenance.log"] = "Vent cover removed (Server Room). Vent cover replaced, from the inside."
	if day >= 11:
		folders["Pictures"]["floorplan_note.txt"] = "Old lab is still wired. Someone kept the lights on. Calculator people: you know the number."
	if GameManager.story_flag("vault") == 1:
		folders["4343"] = {"payroll_of_one.txt": "PAYROLL, restricted.\nNames on payroll: 1.\nName: Riny (self-added, 43 times).\n\nWhy is there no other name?"}
	return folders


func open_folder(name: String) -> void:
	folder = name
	viewing = ""
	if name == "4343":
		GameManager.add_discovery("hidden_folder")
	refresh()


func open_file(name: String) -> void:
	viewing = name
	refresh()


func refresh() -> void:
	if _column == null:
		return
	UIKit.clear(_column)
	var folders: Dictionary = tree()
	_path.text = "C:\\Winy\\%s" % folder
	if folder.is_empty():
		for name: String in folders:
			var button: Button = UIKit.button("[ ] " + name, open_folder.bind(name), Vector2(200, 22), 12)
			button.name = "Folder_" + name
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			_column.add_child(button)
		return
	_column.add_child(UIKit.button(".. up", open_folder.bind(""), Vector2(80, 20), 11))
	var files: Dictionary = folders.get(folder, {})
	for name: String in files:
		var button: Button = UIKit.button(name, open_file.bind(name), Vector2(200, 20), 12)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_column.add_child(button)
	if files.has(viewing):
		_column.add_child(text(str(files[viewing])))
