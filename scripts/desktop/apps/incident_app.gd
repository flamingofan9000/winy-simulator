extends DesktopApp
## The building's complaints, filed by day.

var _column: VBoxContainer


func _build() -> void:
	var area: Array = UIKit.scroll_column(6)
	add_child(area[0])
	_column = area[1]


func refresh() -> void:
	if _column == null:
		return
	UIKit.clear(_column)
	var day: int = session().day_def.day if session() != null else GameManager.day()
	if session() != null:
		_column.add_child(text("Today", 13, UIKit.BLUE))
		if (session().report["incidents"] as Array).is_empty():
			_column.add_child(text("Nothing yet. Suspicious."))
		for line: String in session().report["incidents"]:
			_column.add_child(text("- " + line))
	_column.add_child(text("Archive", 13, UIKit.BLUE))
	var reports: Array = Story.incidents(day)
	for i: int in range(reports.size() - 1, -1, -1):
		_column.add_child(text(str(reports[i])))
