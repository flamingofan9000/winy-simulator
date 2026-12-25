extends "res://scripts/headquarters/day16.gd"
## The same last shift, fought in the building the player has been walking
## around for fifteen days: management has folded every floor into one, and it
## still has the player's things in it. Phases, combat and endings are unchanged.

## What the departments are now labelled, by the room they were folded into.
const RELOCATED: Array = [
	["Verification Office", "FLOOR 1 - VERIFICATION\nyour desk, where you left it"],
	["Break Room", "FLOOR 2 - BREAK ROOM\ncheese sandwiches (cold)"],
	["Security HQ", "FLOOR 3 - SECURITY\nall cameras show you"],
	["Server Room", "FLOOR 3 - SERVERS\n(relocated by management)"],
	["WinyOS Development Lab", "FLOOR 4 - RESEARCH\n(relocated by management)"],
	["Executive Offices", "FLOOR 5 - EXECUTIVE\n(relocated by management)"],
	["Storage", "BASEMENT - ARCHIVES\n(brought upstairs)"],
	["Main Hall", "RECEPTION\nplease do not clock out"],
]

var relics: Array[Label3D] = []


func _ready() -> void:
	Presentation.choose("immersive")
	if not bool(SceneManager.params.get("boss_replay", false)):
		awaken_line = "...the sixth floor is your office. All of it. The sandwich is still on the desk."
	super()
	_furnish()


func _furnish() -> void:
	for row: Array in RELOCATED:
		var centre: Vector3 = map.room_center(row[0])
		_relic(str(row[1]), centre + Vector3(0, 2.55, 0), 40, Color("#ffd0d0"))
	var record: Dictionary = GameManager.campaign.get("immersive", {})
	var sandwiches: int = int(record.get("sandwiches", 0))
	var desk: Vector3 = map.cell_center(Vector2i(5, 20))
	if sandwiches > 0:
		map.add_box(desk + Vector3(-0.2, 0.96, -1.3), Vector3(0.22, 0.08, 0.22), map._prop_material("", Color("#e8c060")))
		_relic("%d sandwich%s. You paid for %s." % [sandwiches, "" if sandwiches == 1 else "es", "it" if sandwiches == 1 else "them"], desk + Vector3(-0.2, 1.4, -1.3), 22, Color.WHITE)
	# The people you spoke to have left their names on the cubicles.
	var talked: Array = record.get("talked", [])
	var places: Array = [Vector2i(14, 14), Vector2i(14, 17), Vector2i(18, 14), Vector2i(18, 17), Vector2i(18, 20), Vector2i(14, 20),
		Vector2i(26, 7), Vector2i(4, 12), Vector2i(4, 5)]
	for i: int in mini(talked.size(), places.size()):
		_relic("%s\nON BREAK" % str(talked[i]).to_upper(), map.cell_center(places[i]) + Vector3(0, 1.55, 0), 28, Color("#ffe27a"))


func _relic(text: String, at: Vector3, size: int, color: Color) -> void:
	var label: Label3D = Label3D.new()
	label.text = text
	label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	label.font_size = size
	label.pixel_size = 0.006
	label.outline_size = 12
	label.modulate = color
	label.position = at
	world.add_child(label)
	relics.append(label)
