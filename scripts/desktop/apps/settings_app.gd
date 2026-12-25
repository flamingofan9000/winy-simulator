extends DesktopApp
## Wallpaper, accent colour and icon labels.

var _column: VBoxContainer


func _build() -> void:
	var area: Array = UIKit.scroll_column(3)
	add_child(area[0])
	_column = area[1]


func choose(key: String, value: Variant) -> void:
	SettingsManager.set_value(key, value)
	desktop.refresh_appearance()
	refresh()


func refresh() -> void:
	if _column == null:
		return
	UIKit.clear(_column)
	_column.add_child(text("Wallpaper", 13, UIKit.BLUE))
	for i: int in WinyDesktop.WALLPAPERS.size():
		var mark: String = "> " if int(SettingsManager.value("wallpaper")) == i else ""
		var button: Button = UIKit.button(mark + str(WinyDesktop.WALLPAPERS[i][0]), choose.bind("wallpaper", i), Vector2(180, 20), 11)
		button.name = "Wall%d" % i
		_column.add_child(button)
	_column.add_child(text("Window colour", 13, UIKit.BLUE))
	var row: HBoxContainer = UIKit.hbox(3)
	_column.add_child(row)
	for i: int in WinyDesktop.ACCENTS.size():
		var mark: String = "> " if int(SettingsManager.value("accent")) == i else ""
		var button: Button = UIKit.button(mark + str(WinyDesktop.ACCENTS[i][0]), choose.bind("accent", i), Vector2(60, 20), 11)
		button.name = "Accent%d" % i
		row.add_child(button)
	var labels: bool = SettingsManager.flag("icon_labels")
	var toggle: Button = UIKit.button("Icon labels: %s" % ("On" if labels else "Off"), choose.bind("icon_labels", not labels), Vector2(180, 20), 11)
	toggle.name = "Labels"
	_column.add_child(toggle)
