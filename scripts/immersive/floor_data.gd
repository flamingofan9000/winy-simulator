class_name FloorData
extends RefCounted
## The seven floors of Winy Industries, on the same grid as the Day 16 map.
## Every floor keeps the elevator car in the same cell, so floors can be
## swapped underneath a closed car without moving anybody.

const ELEVATOR_CELL: Vector2i = Vector2i(11, 20)
## Bottom to top, as printed on the elevator panel.
const ORDER: Array[String] = ["B", "G", "1", "2", "3", "4", "5"]
## Verification booths on floor 1, in the order colleagues are seated.
const BOOTHS: Array[Vector2i] = [Vector2i(5, 20), Vector2i(5, 13), Vector2i(5, 8), Vector2i(5, 3)]

const NAMES: Dictionary = {
	"B": "Corporate Archives", "G": "Reception", "1": "Verification", "2": "Facilities",
	"3": "Servers & Security", "4": "Research & Development", "5": "Executive", "EXT": "Outside",
}


static func floor_data(id: String) -> Dictionary:
	var builders: Dictionary = {"G": _floor_g, "1": _floor_1, "2": _floor_2, "3": _floor_3, "4": _floor_4, "5": _floor_5, "B": _floor_b}
	var data: Dictionary = (builders[id] as Callable).call()
	(data["rooms"] as Dictionary)["Elevator"] = [Rect2i(ELEVATOR_CELL, Vector2i.ONE), "wall_exec", "floor_metal", 0.95]
	for key: String in ["doors", "props", "decor", "spots", "locked", "signs", "plants"]:
		if not data.has(key):
			data[key] = {} if key == "doors" else []
	return data


## Spot rows: [id, cell, offset x, offset z, kind, prompt, data]
## Decor rows: [kind, cell, offset x, offset z, turn]
## Sign rows: [text, cell, offset x, offset z, turn, height]

static func _floor_g() -> Dictionary:
	return {
		"rooms": {
			"Reception": [Rect2i(1, 15, 8, 9), "wall_office", "floor_tile", 0.95],
			"Lobby": [Rect2i(9, 15, 2, 9), "wall_logo", "floor_tile", 0.9],
			"Security Training": [Rect2i(1, 9, 6, 5), "wall_security", "floor_metal", 0.75],
			"Corporate Museum": [Rect2i(12, 13, 6, 6), "wall_exec", "floor_carpet", 0.9],
		},
		"doors": {"training": Vector2i(3, 14), "museum": Vector2i(11, 16)},
		"decor": [
			["counter", Vector2i(4, 17), 0.0, 0.0, 0.0], ["sofa", Vector2i(2, 23), 0.0, 0.6, 0.0], ["sofa", Vector2i(4, 23), 0.0, 0.6, 0.0],
			["table", Vector2i(3, 22), 0.0, 0.3, 0.0], ["gate", Vector2i(8, 17), 0.3, 0.0, 0.0], ["gate", Vector2i(8, 18), 0.3, 0.0, 0.0],
			["gate", Vector2i(8, 22), 0.3, 0.0, 0.0], ["gate", Vector2i(8, 23), 0.3, 0.0, 0.0],
			["terminal", Vector2i(7, 15), 0.0, -0.9, 0.0], ["terminal", Vector2i(2, 15), 0.0, -0.9, 0.0], ["terminal", Vector2i(1, 16), -0.9, 0.0, 1.57], ["terminal", Vector2i(6, 23), 0.0, 0.9, 3.14],
			["board", Vector2i(5, 15), 0.0, -1.45, 0.0], ["cabinet", Vector2i(13, 13), 0.0, -0.9, 0.0], ["cabinet", Vector2i(15, 13), 0.0, -0.9, 0.0],
			["cabinet", Vector2i(17, 15), 0.9, 0.0, -1.57], ["cabinet", Vector2i(17, 17), 0.9, 0.0, -1.57],
			["bench", Vector2i(14, 17), 0.0, 0.0, 0.0],
		],
		"spots": [
			["front_door", Vector2i(1, 19), -1.3, 0.0, "front_door", "Front entrance", {}],
			["reception_desk", Vector2i(4, 17), 0.0, 0.9, "reception", "Reception desk", {}],
			["clock", Vector2i(7, 15), 0.0, -0.7, "clock", "Clock-in terminal", {}],
			["register", Vector2i(2, 15), 0.0, -0.7, "register", "Employee registration terminal", {}],
			["network", Vector2i(6, 23), 0.0, 0.7, "network", "Corporate networking terminal", {}],
			["settings", Vector2i(1, 16), -1.2, 0.0, "settings", "Settings terminal", {}],
			["directory", Vector2i(5, 15), 0.0, -1.2, "text", "Corporate directory", {"title": "CORPORATE DIRECTORY", "body": "5  Executive\n4  Research & Development\n3  Servers & Security\n2  Facilities: break room, cafeteria, bathrooms, lockers\n1  Verification\nG  Reception\nB  Corporate Archives\n\nThere is no floor 6. Please do not ask which floor management is on."}],
			["scanner_gate", Vector2i(8, 21), 0.3, -0.2, "scanner_gate", "ID scanner", {}],
			["training", Vector2i(3, 12), 0.0, 0.0, "boss_replay", "Security training simulator", {}],
			["training_mat", Vector2i(1, 10), -1.3, 0.0, "text", "Training poster", {"title": "SECURITY TRAINING", "body": "1. If an intruder carries an oversized sword, do not compliment it.\n2. Block when they wind up.\n3. A stamp is a tool of verification, not a weapon. (Legal asked us to print this.)"}],
			["gallery", Vector2i(14, 13), 0.0, 0.2, "gallery", "Corporate museum: Ending Gallery", {}],
			["museum_case", Vector2i(17, 16), 0.6, 0.0, "credits", "Commemorative plaque (credits)", {}],
		],
		"signs": [
			["WINY INDUSTRIES", Vector2i(4, 15), 0.0, -1.42, 0.0, 2.55],
			["RECEPTION", Vector2i(4, 17), 0.0, 0.0, 0.0, 2.2],
			["CLOCK IN", Vector2i(7, 15), 0.0, -1.4, 0.0, 2.0],
			["REGISTRATION", Vector2i(2, 15), 0.0, -1.4, 0.0, 2.0],
			["NETWORKING", Vector2i(6, 23), 0.0, 1.4, 3.14, 2.0],
			["SETTINGS", Vector2i(1, 16), -1.42, 0.0, 1.57, 2.0],
			["SECURITY TRAINING", Vector2i(3, 15), 0.0, -1.42, 0.0, 2.95],
			["CORPORATE MUSEUM", Vector2i(10, 16), 1.42, 0.0, -1.57, 2.95],
			["ELEVATORS >", Vector2i(10, 18), 1.42, 0.0, -1.57, 2.4],
		],
		"plants": [Vector2i(1, 15), Vector2i(8, 23), Vector2i(12, 13), Vector2i(1, 23)],
	}


static func _floor_1() -> Dictionary:
	return {
		"rooms": {
			"Main Hall": [Rect2i(9, 2, 2, 22), "wall_logo", "floor_tile", 0.85],
			"Verification Office": [Rect2i(1, 17, 7, 7), "wall_office", "floor_wood", 0.95],
			"Booth B": [Rect2i(1, 12, 7, 4), "wall_office", "floor_wood", 0.85],
			"Booth C": [Rect2i(1, 7, 7, 4), "wall_office", "floor_wood", 0.85],
			"Booth D": [Rect2i(1, 2, 7, 4), "wall_office", "floor_wood", 0.85],
			"Supervisor's Office": [Rect2i(12, 12, 6, 5), "wall_exec", "floor_carpet", 0.85],
			"Equipment Storage": [Rect2i(12, 5, 6, 6), "wall_maint", "floor_concrete", 0.6],
			"Filing Room": [Rect2i(12, 22, 6, 2), "wall_cubicle", "floor_carpet", 0.75],
		},
		"doors": {"office_hall": Vector2i(8, 20), "booth_b": Vector2i(8, 13), "booth_c": Vector2i(8, 8), "booth_d": Vector2i(8, 3),
			"supervisor": Vector2i(11, 14), "storage": Vector2i(11, 8), "filing": Vector2i(11, 22)},
		"props": [
			["desk", Vector2i(14, 14), 0.0, 0.0, 1.8, 0.8, 1.0, 0.0], ["rack", Vector2i(14, 6), 0.0, 0.0, 1.0, 2.2, 2.4, 0.0],
			["crate", Vector2i(16, 9), 0.0, 0.0, 1.4, 1.2, 1.4, 0.3], ["crate", Vector2i(17, 5), 0.0, 0.0, 1.6, 1.8, 1.6, 0.0],
		],
		"decor": [
			["filing", Vector2i(13, 23), 0.0, 0.9, 3.14], ["filing", Vector2i(14, 23), 0.0, 0.9, 3.14], ["filing", Vector2i(16, 23), 0.0, 0.9, 3.14],
			["filing", Vector2i(1, 23), -0.6, 0.9, 1.57], ["board", Vector2i(10, 17), 1.45, 0.0, -1.57], ["board", Vector2i(9, 11), -1.45, 0.0, 1.57],
			["bench", Vector2i(9, 23), -0.8, 0.9, 0.0],
		],
		"spots": [
			["noticeboard", Vector2i(10, 17), 1.2, 0.0, "notice", "Noticeboard", {}],
			["noticeboard2", Vector2i(9, 11), -1.2, 0.0, "notice", "Noticeboard", {}],
			["filing", Vector2i(14, 23), 0.0, 0.4, "text", "Filing cabinet", {"title": "FILING CABINET", "body": "Drawer W: Winy, Winy, Winy (refurbished), Winy (see Winy).\nDrawer R: empty. A label says it was full yesterday."}],
			["supervisor", Vector2i(14, 14), 0.0, 0.8, "supervisor", "Supervisor's desk", {}],
			["equipment", Vector2i(14, 6), 0.9, 0.0, "text", "Equipment shelf", {"title": "EQUIPMENT", "body": "Spare thumb pads, a box of stamps marked MAYBE, and a second-hand lie detector that only detects second hands."}],
			["queue", Vector2i(9, 22), -0.9, 0.0, "text", "Visitor queue rope", {"title": "VISITOR QUEUE", "body": "PLEASE WAIT HERE TO BE VERIFIED.\nEstimated wait: until recognised."}],
		],
		"signs": [
			["BOOTH A", Vector2i(9, 20), -1.42, 0.0, 1.57, 2.9], ["BOOTH B", Vector2i(9, 13), -1.42, 0.0, 1.57, 2.9],
			["BOOTH C", Vector2i(9, 8), -1.42, 0.0, 1.57, 2.9], ["BOOTH D", Vector2i(9, 3), -1.42, 0.0, 1.57, 2.9],
			["VERIFICATION\nPlease show your face", Vector2i(7, 18), 1.42, 0.0, -1.57, 2.45],
			["SUPERVISOR", Vector2i(10, 14), 1.42, 0.0, -1.57, 2.95],
		],
		"plants": [Vector2i(1, 17), Vector2i(9, 2), Vector2i(12, 12)],
	}


static func _floor_2() -> Dictionary:
	return {
		"rooms": {
			"Lobby": [Rect2i(9, 7, 2, 17), "wall_logo", "floor_tile", 0.85],
			"Break Room": [Rect2i(1, 17, 7, 7), "wall_office", "floor_tile", 0.9],
			"Cafeteria": [Rect2i(1, 7, 7, 9), "wall_office", "floor_wood", 0.9],
			"Bathroom": [Rect2i(12, 12, 5, 5), "wall_lab", "floor_tile", 0.95],
			"Locker Room": [Rect2i(12, 6, 5, 5), "wall_maint", "floor_concrete", 0.8],
		},
		"doors": {"break_room": Vector2i(8, 20), "cafeteria": Vector2i(8, 11), "bathroom": Vector2i(11, 14), "lockers": Vector2i(11, 8)},
		"props": [
			["vending", Vector2i(2, 17), 0.0, -0.9, 1.2, 2.2, 0.9, 0.0], ["vending", Vector2i(4, 17), 0.0, -0.9, 1.2, 2.2, 0.9, 0.0],
		],
		"decor": [
			["counter", Vector2i(2, 22), 0.0, 0.0, 1.57], ["sofa", Vector2i(6, 23), 0.0, 0.6, 0.0], ["table", Vector2i(5, 21), 0.0, 0.0, 0.0],
			["table", Vector2i(3, 9), 0.0, 0.0, 0.0], ["table", Vector2i(3, 13), 0.0, 0.0, 0.0], ["table", Vector2i(6, 9), 0.0, 0.0, 0.0], ["table", Vector2i(6, 13), 0.0, 0.0, 0.0],
			["chair", Vector2i(3, 9), 0.0, 1.0, 3.14], ["chair", Vector2i(3, 13), 0.0, 1.0, 3.14], ["chair", Vector2i(6, 9), 0.0, 1.0, 3.14], ["chair", Vector2i(6, 13), 0.0, 1.0, 3.14],
			["window", Vector2i(1, 9), -1.46, 0.0, 1.57], ["window", Vector2i(1, 12), -1.46, 0.0, 1.57], ["window", Vector2i(1, 14), -1.46, 0.0, 1.57],
			["stall", Vector2i(13, 16), 0.0, 0.5, 0.0], ["stall", Vector2i(15, 16), 0.0, 0.5, 0.0], ["sink", Vector2i(16, 13), 1.1, 0.0, -1.57], ["sink", Vector2i(16, 14), 1.1, 0.0, -1.57],
			["locker", Vector2i(13, 6), 0.0, -0.95, 0.0], ["locker", Vector2i(14, 6), 0.0, -0.95, 0.0], ["locker", Vector2i(15, 6), 0.0, -0.95, 0.0],
			["bench", Vector2i(14, 8), 0.0, 0.0, 0.0], ["board", Vector2i(10, 17), 1.45, 0.0, -1.57],
		],
		"spots": [
			["sandwiches", Vector2i(2, 22), 0.9, 0.0, "sandwich", "Sandwich counter: cheese sandwich ($3)", {}],
			["vending_a", Vector2i(2, 17), 0.0, -0.2, "vend", "Vending machine", {}],
			["vending_b", Vector2i(4, 17), 0.0, -0.2, "vend", "Vending machine", {}],
			["sofa", Vector2i(6, 23), 0.0, 0.2, "seat", "Sit on the sofa", {}],
			["chair_a", Vector2i(3, 9), 0.0, 1.0, "seat", "Sit down", {}],
			["chair_b", Vector2i(6, 13), 0.0, 1.0, "seat", "Sit down", {}],
			["window", Vector2i(1, 12), -1.2, 0.0, "window", "Look out of the window", {}],
			["stall", Vector2i(13, 16), 0.0, -0.1, "flush", "Bathroom stall", {}],
			["sink", Vector2i(16, 13), 0.7, 0.0, "text", "Sink", {"title": "SINK", "body": "PLEASE WASH YOUR HANDS AND YOUR THUMBS. Thumbs are company property during office hours."}],
			["locker_yours", Vector2i(14, 6), 0.0, -0.5, "locker", "Your locker", {}],
			["locker_other", Vector2i(15, 6), 0.0, -0.5, "text", "Somebody's locker", {"title": "LOCKER 43", "body": "A name tag has been scraped off and written back on several times."}],
			["noticeboard", Vector2i(10, 17), 1.2, 0.0, "notice", "Noticeboard", {}],
		],
		"signs": [
			["BREAK ROOM", Vector2i(9, 20), -1.42, 0.0, 1.57, 2.9], ["CAFETERIA", Vector2i(9, 11), -1.42, 0.0, 1.57, 2.9],
			["BATHROOM", Vector2i(10, 14), 1.42, 0.0, -1.57, 2.95], ["LOCKERS", Vector2i(10, 8), 1.42, 0.0, -1.57, 2.95],
		],
		"plants": [Vector2i(1, 7), Vector2i(1, 23), Vector2i(9, 7)],
	}


static func _floor_3() -> Dictionary:
	return {
		"rooms": {
			"Lobby": [Rect2i(9, 8, 2, 16), "wall_security", "floor_metal", 0.75],
			"Security Monitoring": [Rect2i(1, 17, 7, 7), "wall_security", "floor_metal", 0.75],
			"Server Room": [Rect2i(1, 8, 7, 8), "wall_server", "floor_metal", 0.65],
			"Database Terminals": [Rect2i(12, 12, 6, 6), "wall_server", "floor_tile", 0.8],
			"Restricted Equipment": [Rect2i(12, 8, 6, 3), "wall_security", "floor_concrete", 0.55],
			"Backup Power": [Rect2i(12, 22, 6, 2), "wall_maint", "floor_concrete", 0.55],
		},
		"doors": {"monitoring": Vector2i(8, 20), "servers": Vector2i(8, 11), "database": Vector2i(11, 14), "restricted": Vector2i(11, 9), "power": Vector2i(11, 22)},
		"locked": ["restricted"],
		"props": [
			["rack", Vector2i(3, 9), 0.0, 0.0, 1.0, 2.4, 3.0, 0.0], ["rack", Vector2i(3, 13), 0.0, 0.0, 1.0, 2.4, 3.0, 0.0],
			["rack", Vector2i(5, 9), 0.0, 0.0, 1.0, 2.4, 3.0, 0.0], ["rack", Vector2i(5, 13), 0.0, 0.0, 1.0, 2.4, 3.0, 0.0],
			["desk", Vector2i(3, 20), 0.0, 0.0, 1.0, 0.8, 2.8, 0.0], ["crate", Vector2i(16, 23), 0.0, 0.0, 1.4, 1.6, 1.4, 0.0],
		],
		"decor": [
			["screenwall", Vector2i(1, 20), -1.45, 0.0, 1.57],
			["terminal", Vector2i(13, 12), 0.0, -0.9, 0.0], ["terminal", Vector2i(15, 12), 0.0, -0.9, 0.0], ["terminal", Vector2i(17, 12), 0.0, -0.9, 0.0],
			["cabinet", Vector2i(13, 22), 0.0, -0.9, 0.0], ["cabinet", Vector2i(14, 22), 0.0, -0.9, 0.0],
		],
		"spots": [
			["cameras", Vector2i(3, 20), 0.8, 0.0, "cameras", "Camera monitoring station", {}],
			["database", Vector2i(15, 12), 0.0, -0.5, "database", "Employee database terminal", {}],
			["servers", Vector2i(3, 9), 0.9, 0.0, "text", "Server rack", {"title": "RACK 4", "body": "Every drive is labelled WINY. One is labelled WINY (ORIGINAL?) with the question mark pressed very hard."}],
			["power", Vector2i(14, 22), 0.0, -0.4, "text", "Backup power switch", {"title": "BACKUP POWER", "body": "In the event of identity failure, this supplies approximately eleven minutes of who you are."}],
		],
		"signs": [
			["SECURITY", Vector2i(9, 20), -1.42, 0.0, 1.57, 2.9], ["SERVERS", Vector2i(9, 11), -1.42, 0.0, 1.57, 2.9],
			["DATABASE", Vector2i(10, 14), 1.42, 0.0, -1.57, 2.95], ["RESTRICTED", Vector2i(10, 9), 1.42, 0.0, -1.57, 2.95],
		],
	}


static func _floor_4() -> Dictionary:
	return {
		"rooms": {
			"Lobby": [Rect2i(9, 8, 2, 16), "wall_lab", "floor_tile", 0.8],
			"Variant Research Lab": [Rect2i(1, 17, 7, 7), "wall_lab", "floor_tile", 0.85],
			"Refurbishment Bay": [Rect2i(1, 9, 7, 7), "wall_lab", "floor_concrete", 0.75],
			"Prototype ID Lab": [Rect2i(12, 11, 7, 7), "wall_lab", "floor_tile", 0.8],
			"Restricted Documents": [Rect2i(12, 8, 5, 2), "wall_exec", "floor_carpet", 0.6],
		},
		"doors": {"variants": Vector2i(8, 20), "refurb": Vector2i(8, 12), "prototype": Vector2i(11, 14), "documents": Vector2i(11, 8)},
		"props": [
			["desk", Vector2i(3, 19), 0.0, 0.0, 1.8, 0.8, 1.0, 0.0], ["desk", Vector2i(5, 22), 0.0, 0.0, 1.8, 0.8, 1.0, 0.0],
			["crate", Vector2i(2, 10), 0.0, 0.0, 1.6, 1.6, 1.6, 0.2], ["crate", Vector2i(2, 14), 0.0, 0.0, 1.6, 2.0, 1.6, 0.0],
			["desk", Vector2i(15, 14), 0.0, 0.0, 2.4, 0.9, 1.2, 0.0],
		],
		"decor": [
			["pod", Vector2i(1, 18), -0.8, 0.0, 1.57], ["pod", Vector2i(1, 20), -0.8, 0.0, 1.57], ["pod", Vector2i(1, 22), -0.8, 0.0, 1.57],
			["terminal", Vector2i(18, 14), 0.9, 0.0, -1.57], ["filing", Vector2i(14, 8), 0.0, -0.9, 0.0], ["filing", Vector2i(16, 8), 0.0, -0.9, 0.0],
		],
		"spots": [
			["variants", Vector2i(1, 20), -0.3, 0.0, "variants", "Variant specimen pod", {}],
			["refurb", Vector2i(2, 10), 0.9, 0.3, "text", "Refurbishment crate", {"title": "REFURBISHMENT", "body": "CONTENTS: one Winy, previously owned. Certificate attached. Scratches are cosmetic. Memories sold separately."}],
			["prototype", Vector2i(15, 14), -1.5, 0.0, "text", "Prototype ID system", {"title": "PROTOTYPE: ID-9000", "body": "Verifies a person by asking them who they are and believing them.\nStatus: REJECTED (twice). Approved by Riny (once)."}],
			["documents", Vector2i(14, 8), 0.0, -0.4, "text", "Restricted document drawer", {"title": "RESTRICTED", "body": "PROJECT CONTINUITY. If an employee cannot be located, issue a replacement with the same badge. Do not inform the employee. Do not inform the replacement."}],
		],
		"signs": [
			["VARIANT RESEARCH", Vector2i(9, 20), -1.42, 0.0, 1.57, 2.9], ["REFURBISHMENT", Vector2i(9, 12), -1.42, 0.0, 1.57, 2.9],
			["PROTOTYPES", Vector2i(10, 14), 1.42, 0.0, -1.57, 2.95],
		],
		"plants": [Vector2i(9, 8)],
	}


static func _floor_5() -> Dictionary:
	return {
		"rooms": {
			"Lobby": [Rect2i(9, 8, 2, 16), "wall_exec", "floor_wood", 0.9],
			"Conference Room": [Rect2i(1, 17, 7, 7), "wall_exec", "floor_carpet", 0.9],
			"CEO's Office": [Rect2i(1, 8, 7, 7), "wall_exec", "floor_carpet", 0.85],
			"Executive Records": [Rect2i(12, 12, 6, 6), "wall_exec", "floor_wood", 0.8],
			"Management Terminals": [Rect2i(12, 8, 6, 3), "wall_server", "floor_metal", 0.75],
		},
		"doors": {"conference": Vector2i(8, 20), "ceo": Vector2i(8, 11), "records": Vector2i(11, 14), "management": Vector2i(11, 9)},
		"props": [["desk", Vector2i(3, 11), 0.0, 0.0, 1.4, 0.9, 2.8, 0.0]],
		"decor": [
			["longtable", Vector2i(4, 20), 0.0, 0.0, 0.0], ["chair", Vector2i(3, 19), 0.0, -0.2, 0.0], ["chair", Vector2i(5, 19), 0.0, -0.2, 0.0],
			["chair", Vector2i(3, 21), 0.0, 0.2, 3.14], ["chair", Vector2i(5, 21), 0.0, 0.2, 3.14],
			["window", Vector2i(1, 10), -1.46, 0.0, 1.57], ["window", Vector2i(1, 12), -1.46, 0.0, 1.57],
			["filing", Vector2i(13, 12), 0.0, -0.9, 0.0], ["filing", Vector2i(14, 12), 0.0, -0.9, 0.0], ["filing", Vector2i(16, 12), 0.0, -0.9, 0.0],
			["terminal", Vector2i(14, 8), 0.0, -0.9, 0.0], ["terminal", Vector2i(16, 8), 0.0, -0.9, 0.0],
		],
		"spots": [
			["ceo_desk", Vector2i(3, 11), 1.1, 0.0, "text", "CEO's desk", {"title": "THE CEO", "body": "The chair is warm. The nameplate is blank. The calendar says 'BE CEO' every day, with no tick marks."}],
			["conference", Vector2i(4, 19), 0.0, 0.6, "text", "Meeting notes", {"title": "MINUTES", "body": "Item 1: Who is taking minutes?\nItem 2: Who are you?\nItem 3: Deferred until somebody is verified."}],
			["records", Vector2i(14, 12), 0.0, -0.4, "records", "Executive records", {}],
			["management", Vector2i(14, 8), 0.0, -0.4, "text", "Management terminal", {"title": "MANAGEMENT", "body": "Floor allocation:\n5 floors in use.\n1 floor in use by management.\n\n(That is six. The terminal does not mind.)"}],
		],
		"signs": [
			["CONFERENCE", Vector2i(9, 20), -1.42, 0.0, 1.57, 2.9], ["CEO", Vector2i(9, 11), -1.42, 0.0, 1.57, 2.9],
			["RECORDS", Vector2i(10, 14), 1.42, 0.0, -1.57, 2.95],
		],
		"plants": [Vector2i(9, 8), Vector2i(1, 17), Vector2i(7, 8)],
	}


static func _floor_b() -> Dictionary:
	return {
		"rooms": {
			"Maintenance Corridor": [Rect2i(9, 4, 2, 20), "wall_maint", "floor_concrete", 0.55],
			"Archive Stacks": [Rect2i(1, 13, 7, 11), "wall_maint", "floor_concrete", 0.55],
			"Discontinued Storage": [Rect2i(1, 4, 7, 8), "wall_maint", "floor_concrete", 0.45],
			"Old Equipment": [Rect2i(12, 9, 7, 8), "wall_maint", "floor_concrete", 0.5],
		},
		"doors": {"stacks": Vector2i(8, 20), "discontinued": Vector2i(8, 7), "old_equipment": Vector2i(11, 12)},
		"props": [
			["rack", Vector2i(3, 15), 0.0, 0.0, 1.0, 2.4, 3.0, 0.0], ["rack", Vector2i(3, 19), 0.0, 0.0, 1.0, 2.4, 3.0, 0.0],
			["rack", Vector2i(5, 15), 0.0, 0.0, 1.0, 2.4, 3.0, 0.0], ["rack", Vector2i(5, 19), 0.0, 0.0, 1.0, 2.4, 3.0, 0.0],
			["crate", Vector2i(2, 5), 0.0, 0.0, 1.6, 1.6, 1.6, 0.0], ["crate", Vector2i(2, 9), 0.0, 0.0, 1.6, 2.2, 1.6, 0.0],
			["crate", Vector2i(5, 5), 0.0, 0.0, 1.4, 1.2, 1.4, 0.4], ["desk", Vector2i(15, 13), 0.0, 0.0, 1.8, 0.8, 1.0, -0.9],
			["crate", Vector2i(17, 10), 0.0, 0.0, 1.6, 1.6, 1.6, 0.0],
		],
		"decor": [["pod", Vector2i(1, 7), -0.8, 0.0, 1.57], ["pod", Vector2i(4, 11), 0.0, 0.8, 3.14]],
		"spots": [
			["history", Vector2i(3, 15), 0.9, 0.0, "text", "Historical records", {"title": "ARCHIVE, YEAR 1", "body": "The company was founded to answer one question: is that Winy? Staff of one. Visitors, one per day. Always the same face. Always 'yes'."}],
			["history2", Vector2i(5, 19), -0.9, 0.0, "text", "Archived documents", {"title": "ARCHIVE, YEAR 6", "body": "New policy: verification staff should not look in mirrors during working hours. Reason: 'they start asking follow-up questions'."}],
			["discontinued", Vector2i(2, 9), 0.9, 0.0, "variants", "Discontinued Winy variants", {"discontinued": true}],
			["old", Vector2i(15, 13), 0.0, 0.9, "text", "Old equipment", {"title": "OBSOLETE", "body": "A stamp the size of a suitcase. The handle reads PROPERTY OF THE DESK. The desk reads PROPERTY OF THE HANDLE."}],
		],
		"signs": [
			["ARCHIVES", Vector2i(9, 20), -1.42, 0.0, 1.57, 2.9], ["DISCONTINUED", Vector2i(9, 7), -1.42, 0.0, 1.57, 2.9],
		],
	}
