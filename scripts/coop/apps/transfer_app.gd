extends DesktopApp
## Hand a difficult visitor to a colleague, or borrow their eyes.

var _column: VBoxContainer


func _build() -> void:
	var area: Array = UIKit.scroll_column(4)
	add_child(area[0])
	_column = area[1]


func _colleagues() -> Array:
	return Net.players.keys().filter(func(id: int) -> bool: return id != Net.my_id)


func refresh() -> void:
	if _column == null:
		return
	UIKit.clear(_column)
	var visitor: Encounter = null if session() == null else session().current()
	_column.add_child(text("YOUR VISITOR", 12, UIKit.BLUE))
	if str(Net.lobby.get("mode", "")) == "showdown":
		_column.add_child(text("No transfers and no help during a Showdown."))
		return
	if visitor == null:
		_column.add_child(text("Nobody is at your window."))
	elif _colleagues().is_empty():
		_column.add_child(text("No colleagues connected. This one is yours."))
	else:
		for id: int in _colleagues():
			var move: Button = UIKit.button("Transfer to %s" % Net.players[id]["name"],
				func() -> void: Net.send("desk.transfer", {"uid": visitor.uid, "to": id}), Vector2(0, 22), 11)
			move.name = "Transfer%d" % id
			_column.add_child(move)
		var help: Button = UIKit.button("Request emergency assistance",
			func() -> void: Net.send("help.request", {"uid": visitor.uid}), Vector2(0, 22), 11)
		help.name = "Help"
		_column.add_child(help)
		if session().database.get(visitor.claim_id, {}).has("held_by"):
			var file: Button = UIKit.button("Request department file", func() -> void: session().request_file(visitor.claim_id), Vector2(0, 22), 11)
			file.name = "RequestFile"
			_column.add_child(file)
	_column.add_child(text("COLLEAGUES ASKING FOR HELP", 12, UIKit.BLUE))
	if Net.help_requests.is_empty():
		_column.add_child(text("Nobody, apparently.", 11))
	for owner: int in Net.help_requests:
		var review: Button = UIKit.button("Inspect %s's case" % Net.help_requests[owner]["name"],
			func() -> void: desktop.case_review_requested.emit(owner), Vector2(0, 22), 11)
		review.name = "Review%d" % owner
		_column.add_child(review)
	_column.add_child(text("DEPARTMENT FILE REQUESTS", 12, UIKit.BLUE))
	if Net.file_requests.is_empty():
		_column.add_child(text("None.", 11))
	for owner: int in Net.file_requests:
		var request: Dictionary = Net.file_requests[owner]
		var send: Button = UIKit.button("Send %s's file to %s" % [request["record"], request["name"]], func() -> void:
			Net.send("file.send", {"owner": owner})
			Net.file_requests.erase(owner)
			refresh(), Vector2(0, 22), 11)
		send.name = "SendFile%d" % owner
		_column.add_child(send)
