extends DesktopApp
## Short messages between desks, plus whatever management feels like sending.

var _log: VBoxContainer
var _scroll: ScrollContainer
var _to: OptionButton
var _entry: LineEdit


func _build() -> void:
	var area: Array = UIKit.scroll_column(2)
	_scroll = area[0]
	_log = area[1]
	add_child(_scroll)
	var canned: HFlowContainer = HFlowContainer.new()
	add_child(canned)
	for i: int in CoopData.CANNED.size():
		var quick: Button = UIKit.button(CoopData.CANNED[i], post.bind(CoopData.CANNED[i]), Vector2(0, 18), 10)
		quick.name = "Canned%d" % i
		canned.add_child(quick)
	var row: HBoxContainer = UIKit.hbox(3)
	add_child(row)
	_to = OptionButton.new()
	_to.name = "To"
	_to.custom_minimum_size.x = 90
	row.add_child(_to)
	_entry = LineEdit.new()
	_entry.name = "Entry"
	_entry.max_length = NetProtocol.MAX_TEXT
	_entry.placeholder_text = "Corporate message..."
	_entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_entry.text_submitted.connect(func(_text: String) -> void: send_entry())
	row.add_child(_entry)
	var send: Button = UIKit.button("Send", send_entry, Vector2(48, 22), 11)
	send.name = "Send"
	row.add_child(send)


func post(message: String) -> void:
	var target: int = 0 if _to.selected <= 0 else _to.get_item_id(_to.selected)
	Net.send("msg.send", {"to": target, "text": message})


func send_entry() -> void:
	if not _entry.text.strip_edges().is_empty():
		post(_entry.text)
		_entry.clear()


func refresh() -> void:
	if _log == null:
		return
	var chosen: int = 0 if _to.selected <= 0 else _to.get_item_id(_to.selected)
	_to.clear()
	_to.add_item("Everyone", 0)
	for id: int in Net.players:
		if id != Net.my_id:
			_to.add_item(str(Net.players[id]["name"]), id)
			if id == chosen:
				_to.select(_to.item_count - 1)
	UIKit.clear(_log)
	for message: Dictionary in Net.messages:
		var who: String = str(message["name"])
		if bool(message.get("private", false)):
			who += " (to %s)" % message.get("to_name", "you")
		_log.add_child(text("%s: %s" % [who, message["text"]], 11, UIKit.TEAL if int(message["from"]) == 0 else UIKit.INK))
	if Net.messages.is_empty():
		_log.add_child(text("No messages. Enjoy it.", 11))
	_scroll.set_deferred("scroll_vertical", 100000)
