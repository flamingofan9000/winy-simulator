extends DesktopApp
## Confidently wrong about its own version.

var clicks: int = 0

var _info: Label
var _extra: Label


func _build() -> void:
	add_child(UIKit.picture(load("res://assets/sprites/logo_winy.png"), Vector2(64, 64)))
	_info = text("")
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_info)
	var version: Button = UIKit.button("Version 10", tap, Vector2(120, 22))
	version.name = "Version"
	add_child(version)
	_extra = text("", 11, UIKit.BAD)
	add_child(_extra)


func refresh() -> void:
	if _info == null:
		return
	# The machine runs WinyOS 11. This window has never accepted that.
	_info.text = "WinyOS 10\nEdition: Corporate Obedience\nRegistered to: %s\nMemory: 4 GB of regrets" % Story.registered_owner(GameManager.day())


func tap() -> void:
	clicks += 1
	if clicks < 4:
		_extra.text = "Yes. 10."
	elif clicks < 8:
		_extra.text = "Stop checking."
	elif clicks < 11:
		_extra.text = "Fine, I have been looking at your screen too."
	else:
		_extra.text = "CHANGE LOG 11.0: Renamed self to 10 so he would not notice the reinstall. Registry moved to the old lab. Users: 1."
		GameManager.add_discovery("about_log")
