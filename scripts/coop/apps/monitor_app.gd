extends DesktopApp
## Who is still connected, and how far away they feel.

var _column: VBoxContainer
var _wait: float = 0.0


func _build() -> void:
	var area: Array = UIKit.scroll_column(4)
	add_child(area[0])
	_column = area[1]


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = 1.0
		refresh()


func refresh() -> void:
	if _column == null:
		return
	UIKit.clear(_column)
	_column.add_child(text("Connection: %s" % Net.METHOD_NAMES.get(Net.method, Net.method), 12, UIKit.BLUE))
	for id: int in Net.players:
		var info: Dictionary = Net.players[id]
		var ping: int = int(info.get("ping", 0))
		var quality: String = "host" if id == 1 else ("%d ms %s" % [ping, "(good)" if ping < 90 else ("(fair)" if ping < 220 else "(a rumour)")])
		_column.add_child(text("%s%s  -  %s" % [info["name"], " (you)" if id == Net.my_id else "", quality], 12, UIKit.BAD if ping >= 220 else UIKit.INK))
		if str(info.get("status", "")) != "":
			_column.add_child(text("    " + str(info["status"]), 11, UIKit.TEAL))
