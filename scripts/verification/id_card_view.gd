class_name IdCardView
extends Control
## The physical identification card: photo, number, seal and printed signature.

var visitor: Encounter


func show_card(new_visitor: Encounter) -> void:
	visitor = new_visitor
	UIKit.clear(self)
	custom_minimum_size = Vector2(296, 176)
	if visitor == null or visitor.card.is_empty():
		add_child(UIKit.label("No card was presented.", 13))
		return
	var card: Dictionary = visitor.card
	var header: Label = UIKit.label("WINY COMPANY LTD.  -  IDENTITY", 12, Color.WHITE)
	header.position = Vector2(8, 3)
	add_child(header)
	var photo_id: String = visitor.character_id
	var printed: String = str(visitor.definition().record.get("signature", "loop"))
	if str(card["name"]) == "Riny":
		photo_id = "riny"
		printed = "hook"
	elif visitor.truth == "riny" or visitor.character_id == "unregistered_winy":
		photo_id = "winy" if visitor.truth == "riny" else "unregistered_winy"
		printed = "loop"
	var photo: TextureRect = UIKit.picture(PortraitPainter.texture(Catalog.character(photo_id).look), Vector2(72, 96))
	UIKit.place(photo, Rect2(10, 30, 72, 96))
	add_child(photo)
	var column: VBoxContainer = UIKit.vbox(2)
	column.position = Vector2(92, 28)
	add_child(column)
	column.add_child(UIKit.label("NAME: %s" % card["name"], 14))
	column.add_child(UIKit.label("No. %s" % card["number"], 13))
	if card.has("binary"):
		column.add_child(UIKit.label("BADGE: %s" % card["binary"], 12))
	if card.has("license"):
		column.add_child(UIKit.label("KEY: %s" % card["license"], 12))
	column.add_child(UIKit.label("SEAL:", 11))
	var signature: SignatureView = SignatureView.new()
	UIKit.place(signature, Rect2(92, 130, 130, 34))
	signature.show_signature(printed, false, false)
	add_child(signature)
	queue_redraw()


func _draw() -> void:
	var area: Rect2 = Rect2(0, 0, 296, 176)
	draw_rect(area, Color("#e9eef7"))
	draw_rect(Rect2(0, 0, 296, 22), UIKit.BLUE)
	draw_rect(area, UIKit.INK, false, 2.0)
	if visitor == null or visitor.card.is_empty():
		return
	var points: int = int(visitor.card.get("seal_points", 6))
	var center: Vector2 = Vector2(258, 118)
	var star: PackedVector2Array = []
	for i: int in points * 2:
		var radius: float = 26.0 if i % 2 == 0 else 11.0
		star.append(center + Vector2.from_angle(-PI / 2 + i * PI / points) * radius)
	draw_colored_polygon(star, Color("#d9a92c"))
	star.append(star[0])
	draw_polyline(star, UIKit.INK, 1.5)
	draw_arc(center, 31, 0, TAU, 40, Color("#d9a92c"), 2.0)
	if points != 6 and GameManager.has_upgrade("document_analysis"):
		draw_arc(center, 36, 0, TAU, 40, UIKit.BAD, 2.0)
	if bool(visitor.card.get("screenshot", false)):
		draw_rect(Rect2(0, 0, 296, 176), Color(0.05, 0.05, 0.08, 0.25))
		draw_rect(Rect2(2, 2, 292, 172), Color("#111111"), false, 7.0)
		draw_rect(Rect2(8, 150, 110, 20), Color("#111111"))
		draw_string(get_theme_default_font(), Vector2(14, 165), "SCREENSHOT  9%", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
