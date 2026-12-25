extends DesktopApp
## Facts worth remembering when the database stops being one.

var _column: VBoxContainer


func _build() -> void:
	var area: Array = UIKit.scroll_column(4)
	add_child(area[0])
	_column = area[1]


func refresh() -> void:
	if _column == null:
		return
	UIKit.clear(_column)
	var day: int = session().day_def.day if session() != null else GameManager.day()
	_column.add_child(text("Verified facts (collected on shift)", 13, UIKit.BLUE))
	for fact: String in Story.facts(day):
		_column.add_child(text("- " + fact))
	var found: Array = GameManager.campaign.get("discoveries", [])
	_column.add_child(text("Hidden evidence: %d of %d" % [found.size(), GameManager.DISCOVERIES.size()], 13, UIKit.BLUE))
	for id: String in found:
		_column.add_child(text("- " + str(GameManager.DISCOVERIES[id][0]), 12, UIKit.TEAL))
	if day >= 10:
		for id: String in GameManager.DISCOVERIES:
			if not found.has(id) and id != "lab_registry":
				_column.add_child(text("? " + str(GameManager.DISCOVERIES[id][1]), 11, Color(0.4, 0.4, 0.45)))
