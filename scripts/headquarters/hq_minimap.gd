class_name HQMinimap
extends Control
## A floor plan. Locked doors are crosses, corrupted terminals are exclamation marks.

var map: HeadquartersMap
var player: FpsPlayer
var boss: RinyBoss
var show_boss: bool = false
var cell_px: float = 4.0

var _redraw: float = 0.0


func _process(delta: float) -> void:
	_redraw -= delta
	if _redraw <= 0.0:
		_redraw = 0.1
		queue_redraw()


func _point(world: Vector3) -> Vector2:
	return Vector2(world.x, world.z) / HeadquartersMap.CELL * cell_px


func _draw() -> void:
	if map == null or player == null:
		return
	draw_rect(Rect2(Vector2.ZERO, Vector2(HeadquartersMap.WIDTH, HeadquartersMap.DEPTH) * cell_px), Color(0, 0, 0, 0.55))
	for cell: Vector2i in map.floor_cells():
		draw_rect(Rect2(Vector2(cell) * cell_px, Vector2.ONE * cell_px), Color(0.45, 0.6, 0.65, 0.8))
	for id: String in map.doors:
		var door: HQDoor = map.doors[id]
		if door.locked:
			var at: Vector2 = _point(door.position)
			draw_line(at - Vector2(3, 3), at + Vector2(3, 3), Color(1, 0.4, 0.3), 2.0)
			draw_line(at + Vector2(-3, 3), at + Vector2(3, -3), Color(1, 0.4, 0.3), 2.0)
	for id: String in map.terminals:
		var terminal: HQTerminal = map.terminals[id]
		if terminal.state == "bad":
			var at: Vector2 = _point(terminal.position)
			draw_rect(Rect2(at + Vector2(-1.5, -6), Vector2(3, 7)), Color(1, 0.9, 0.2))
			draw_rect(Rect2(at + Vector2(-1.5, 3), Vector2(3, 3)), Color(1, 0.9, 0.2))
	var here: Vector2 = _point(player.global_position)
	var ahead: Vector3 = player.forward()
	var direction: Vector2 = Vector2(ahead.x, ahead.z).normalized()
	var side: Vector2 = direction.orthogonal()
	draw_colored_polygon(PackedVector2Array([here + direction * 5.0, here - direction * 3.0 + side * 3.0, here - direction * 3.0 - side * 3.0]), Color.WHITE)
	if show_boss and boss != null and boss.visible:
		var there: Vector2 = _point(boss.global_position)
		draw_colored_polygon(PackedVector2Array([there + Vector2(0, -4), there + Vector2(4, 0), there + Vector2(0, 4), there + Vector2(-4, 0)]), Color(1, 0.2, 0.35))
