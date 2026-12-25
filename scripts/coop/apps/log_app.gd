extends DesktopApp
## Everything the department has done, to each other and otherwise.

var _column: VBoxContainer


func _build() -> void:
	var area: Array = UIKit.scroll_column(2)
	add_child(area[0])
	_column = area[1]


func refresh() -> void:
	if _column == null:
		return
	UIKit.clear(_column)
	if Net.team_log.is_empty():
		_column.add_child(text("Nothing yet. Suspicious."))
	for i: int in range(Net.team_log.size() - 1, -1, -1):
		_column.add_child(text("- " + str(Net.team_log[i]), 11))
