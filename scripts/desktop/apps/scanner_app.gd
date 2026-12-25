extends DesktopApp
## Reads identification cards and thumbprints. Progress depends on the hardware.

var _card_box: VBoxContainer
var _thumb_box: VBoxContainer
var _progress: ProgressBar
var _status: Label
var _pending: String = ""
var _time: float = 0.0
var _length: float = 1.0


func _build() -> void:
	var row: HBoxContainer = UIKit.hbox(4)
	add_child(row)
	var card: Button = UIKit.button("Scan ID Card", scan.bind("card"), Vector2(110, 24))
	card.name = "ScanCard"
	row.add_child(card)
	var thumb: Button = UIKit.button("Read Thumb", scan.bind("thumb"), Vector2(110, 24))
	thumb.name = "ScanThumb"
	row.add_child(thumb)
	_status = text("Ready. Drag a card onto the desk scanner, or use the buttons.", 11)
	add_child(_status)
	_progress = ProgressBar.new()
	_progress.show_percentage = false
	_progress.custom_minimum_size.y = 10
	add_child(_progress)
	var area: Array = UIKit.scroll_column(4)
	add_child(area[0])
	var column: VBoxContainer = area[1]
	_card_box = UIKit.vbox(1)
	column.add_child(_card_box)
	_thumb_box = UIKit.vbox(1)
	column.add_child(_thumb_box)


func scan(kind: String) -> void:
	if session() == null or session().current() == null or not _pending.is_empty():
		return
	if kind == "thumb" and not session().day_def.features.has("thumb"):
		_status.text = "No thumb pad has been installed yet."
		return
	var problem: String = session().scan_problem(kind)
	if not problem.is_empty():
		_status.text = problem
		AudioManager.sfx("error")
		return
	_pending = kind
	_length = 0.25 if GameManager.has_upgrade("fast_scanner") else 1.6
	_time = 0.0
	_status.text = "Scanning %s..." % ("card" if kind == "card" else "thumb")
	AudioManager.sfx("scan")


func _process(delta: float) -> void:
	if _pending.is_empty():
		return
	_time += delta
	_progress.value = 100.0 * _time / _length
	if _time >= _length:
		var kind: String = _pending
		_pending = ""
		finish(kind)


func finish(kind: String) -> void:
	session().perform_scan(kind)
	_status.text = "Scan complete."
	refresh()


func refresh() -> void:
	if session() == null or _card_box == null:
		return
	UIKit.clear(_card_box)
	UIKit.clear(_thumb_box)
	var visitor: Encounter = session().current()
	if visitor == null:
		return
	var analysis: bool = GameManager.has_upgrade("document_analysis")
	if visitor.checked.has("card"):
		_card_box.add_child(text("CARD REPORT", 12, UIKit.BLUE))
		for line: String in session().card_report(visitor):
			var odd: bool = line.begins_with("!")
			_card_box.add_child(text(line.trim_prefix("!"), 12, UIKit.BAD if odd and analysis else UIKit.INK))
	if visitor.checked.has("thumb"):
		_thumb_box.add_child(text("THUMBPRINT REPORT", 12, UIKit.BLUE))
		var line: HBoxContainer = UIKit.hbox(6)
		_thumb_box.add_child(line)
		var picture: ThumbView = ThumbView.new()
		picture.custom_minimum_size = Vector2(64, 76)
		picture.pattern = str(visitor.thumb["pattern"])
		picture.residue = bool(visitor.thumb["residue"])
		line.add_child(picture)
		var column: VBoxContainer = UIKit.vbox(1)
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(column)
		column.add_child(text("Pattern: %s" % visitor.thumb["pattern"], 13))
		var surface: String = "Surface: glossy, smells of latex" if visitor.thumb["residue"] else "Surface: ordinary skin"
		column.add_child(text(surface, 12, UIKit.BAD if visitor.thumb["residue"] and analysis else UIKit.INK))
		if visitor.thumb["residue"] and analysis:
			column.add_child(text("ANALYSIS: artificial print.", 12, UIKit.BAD))
