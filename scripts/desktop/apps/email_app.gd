extends DesktopApp
## Company mail. Some senders are not who they say.

var opened: int = -1
var headers: bool = false

var _list: VBoxContainer
var _body: VBoxContainer


func _build() -> void:
	var body: HBoxContainer = UIKit.hbox(6)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(body)
	var left: Array = UIKit.scroll_column(2)
	(left[0] as ScrollContainer).custom_minimum_size.x = 160
	(left[0] as ScrollContainer).size_flags_horizontal = Control.SIZE_FILL
	body.add_child(left[0])
	_list = left[1]
	var right: Array = UIKit.scroll_column(5)
	body.add_child(right[0])
	_body = right[1]


func open_mail(index: int) -> void:
	opened = index
	headers = false
	refresh()


func refresh() -> void:
	if _list == null:
		return
	var day: int = session().day_def.day if session() != null else GameManager.day()
	var mails: Array[Dictionary] = Story.emails(day)
	UIKit.clear(_list)
	UIKit.clear(_body)
	for i: int in mails.size():
		var button: Button = UIKit.button(str(mails[i]["subject"]), open_mail.bind(i), Vector2(150, 22), 11)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.clip_text = true
		button.name = "Mail%d" % i
		_list.add_child(button)
	if opened < 0 or opened >= mails.size():
		_body.add_child(text("Select a message."))
		return
	var mail: Dictionary = mails[opened]
	_body.add_child(text(str(mail["subject"]), 14, UIKit.BLUE))
	_body.add_child(text("From: %s" % mail["from"], 11, UIKit.TEAL))
	_body.add_child(text(str(mail["body"])))
	var button: Button = UIKit.button("View headers", func() -> void:
		headers = true
		if bool(mails[opened].get("inside", false)):
			GameManager.add_discovery("email_header")
		refresh(), Vector2(110, 20), 11)
	button.name = "Headers"
	_body.add_child(button)
	if headers:
		var route: String = "Origin: TERMINAL-CEO, Winy HQ (inside the building)\nSigned: hook-shaped" if mail.get("inside", false) else "Origin: mail.winy.company\nSigned: nobody, as usual"
		_body.add_child(text(route, 11, UIKit.BAD if mail.get("inside", false) else UIKit.INK))
