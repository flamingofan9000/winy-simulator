class_name Modal
extends Control
## A blocking pop-up with a title, body text and a row of choices.

signal chosen(index: int)

var buttons: Array[Button] = []
var body_label: Label


func setup(title: String, body: String, choices: Array, accent: Color = UIKit.BLUE, picture: Texture2D = null) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade: ColorRect = ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var frame: PanelContainer = UIKit.panel(UIKit.CHROME, UIKit.INK, 4)
	frame.custom_minimum_size = Vector2(430, 0)
	center.add_child(frame)
	var column: VBoxContainer = UIKit.vbox(8)
	frame.add_child(column)
	var bar: PanelContainer = UIKit.panel(accent, UIKit.INK, 5)
	column.add_child(bar)
	bar.add_child(UIKit.label(title, 15, Color.WHITE))
	if picture != null:
		column.add_child(UIKit.picture(picture, Vector2(64, 64)))
	body_label = UIKit.label(body, 13, UIKit.INK, true)
	body_label.custom_minimum_size.x = 420
	column.add_child(body_label)
	var row: HFlowContainer = HFlowContainer.new()
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	column.add_child(row)
	for i: int in choices.size():
		var button: Button = UIKit.button(str(choices[i]), _pick.bind(i), Vector2(130, 28))
		button.name = "Choice%d" % i
		row.add_child(button)
		buttons.append(button)


func _ready() -> void:
	if not buttons.is_empty():
		UIKit.focus(buttons[0])


func _pick(index: int) -> void:
	chosen.emit(index)
