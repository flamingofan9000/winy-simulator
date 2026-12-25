extends "res://scripts/menus/main_menu.gd"
## The main menu's windows (day selection, gallery, boss replay, settings,
## credits, new game) without the flat menu behind them, for the reception.

signal closed


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	pass


func _focus_menu() -> void:
	pass


func close_overlay() -> void:
	var had: bool = overlay != null
	super()
	if had:
		_report_closed.call_deferred()


func _report_closed() -> void:
	# One window often replaces another; only the last one closing counts.
	if overlay == null:
		closed.emit()
