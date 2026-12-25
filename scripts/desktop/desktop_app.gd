class_name DesktopApp
extends VBoxContainer
## Base class for WinyOS applications. Subclasses fill `_build` and `refresh`.

var desktop: WinyDesktop


func _ready() -> void:
	add_theme_constant_override("separation", 4)
	_build()
	refresh()


func _build() -> void:
	pass


func refresh() -> void:
	pass


func session() -> OfficeSession:
	return desktop.session


func text(value: String, size: int = 12, color: Color = UIKit.INK) -> Label:
	var node: Label = UIKit.label(value, size, color, true)
	node.custom_minimum_size.x = 40
	return node
