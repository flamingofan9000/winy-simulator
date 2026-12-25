class_name Cast
extends RefCounted
## Who works upstairs. Several are familiar faces from the verification queue;
## the later the day, the fewer of them turn up.

const PEOPLE: Array = [
	{"id": "penn", "name": "Mrs. Penn", "floor": "G", "rooms": ["Reception", "Lobby"], "last_day": 8,
		"look": {"hair": "#c8c8c8", "hair_style": "parted", "jacket": "#5a3560", "glasses": true, "eyes": "tired", "tie": "#9a9a9a"},
		"early": ["Morning, Winy. You look like yourself today.", "I keep the visitor book. Everybody signs it Winy. It saves ink.", "If you go to Facilities, the sandwiches are fresh. Fresh-ish."],
		"mid": ["Have you seen the night staff? Neither have I. We never had any.", "The book has a page in it I did not turn."],
		"gone": "A mug reading BEST PENN sits cold beside the visitor book."},
	{"id": "gary", "name": "Gary", "floor": "G", "rooms": ["Lobby", "Reception"], "character": "gary",
		"early": ["I'm Gary. Just Gary. Not even a little bit Winy.", "I do security. Mainly I watch the door be a door."],
		"mid": ["People keep leaving for lunch. Lunch must be very long now.", "I counted everyone twice and got a smaller number the second time."],
		"late": ["Still here. Somebody has to be Gary."]},
	{"id": "biny", "name": "Biny", "floor": "1", "rooms": ["Main Hall", "Supervisor's Office", "Filing Room"], "character": "biny", "last_day": 12, "carry": true,
		"early": ["Filing. Always filing. I filed the filing.", "Booth B is mine on paper. Paper is very generous."],
		"mid": ["I filed a form for a man who was me. I approved it. Fair's fair.", "Records keeps sending folders back. They say the folders are Winy."],
		"gone": "Biny's last folder lies open. Every page inside says ON BREAK."},
	{"id": "supervisor", "name": "Supervisor", "floor": "1", "rooms": ["Supervisor's Office", "Main Hall"], "last_day": 13,
		"look": {"hair": "#2a2a2e", "hair_style": "flat", "jacket": "#1c2340", "tie": "#c9a227", "eyes": "square"},
		"early": ["Verify carefully. Riny only needs you to be tired once.", "Your booth is downstairs from your face. That is a figure of speech.", "Take your breaks. The button on the desk is real."],
		"mid": ["Accuracy matters more than speed. Existing matters more than accuracy.", "If someone in the queue looks like you, treat them like anyone else."],
		"late": ["I have been asked not to have a name today."],
		"gone": "The supervisor's chair still turns, a little, on its own."},
	{"id": "tiny", "name": "Tiny", "floor": "2", "rooms": ["Break Room", "Cafeteria"], "character": "tiny",
		"early": ["The big vending machine only takes exact identity.", "I sit on two phone books. It's called seniority."],
		"mid": ["Somebody keeps eating a sandwich labelled WINY. I assume it's Winy.", "Don't stare in the bathroom mirror. It takes ages."],
		"late": ["I'm small enough that they keep missing me. Keep it that way."]},
	{"id": "dot", "name": "Dot from Accounts", "floor": "2", "rooms": ["Cafeteria", "Locker Room"], "last_day": 11,
		"look": {"hair": "#8a3b1f", "hair_style": "tuft_r", "jacket": "#2f6b45", "tie": "#b0302c", "eyes": "big"},
		"early": ["A cheese sandwich is three dollars. Winy prices.", "I balance the books. The books are not grateful."],
		"mid": ["Payroll has forty-three more Winys than desks.", "My locker opens with your combination. Why is that?"],
		"gone": "A tray with half a sandwich, and a name badge turned face down."},
	{"id": "refurb", "name": "Refurbished Winy", "floor": "4", "rooms": ["Variant Research Lab", "Refurbishment Bay"], "character": "refurbished_winy",
		"early": ["Certified pre-owned. Ask me about my warranty.", "They buffed out most of my childhood."],
		"mid": ["New Winys arrive in crates. Old ones leave in crates. It's very efficient.", "I remember being at your desk. That might be factory memory."],
		"late": ["If they ask, tell them you've never been refurbished. Then check."]},
	{"id": "winy10", "name": "Winy 10", "floor": "3", "rooms": ["Security Monitoring", "Server Room"], "character": "winy_10", "last_day": 12,
		"early": ["Please do not turn me off during updates.", "Camera four shows the break room. Camera five shows you."],
		"mid": ["One camera shows a sixth floor. We do not have a camera there. Or there."],
		"gone": "A headset, still plugged in, playing hold music."},
	{"id": "enterprise", "name": "Winy Enterprise", "floor": "5", "rooms": ["Conference Room", "Lobby"], "character": "winy_enterprise", "last_day": 10,
		"early": ["Per my last existence: synergy.", "Management is one floor up. Metaphorically. Ha. Ha."],
		"mid": ["I have a meeting with management. Nobody has ever come back bored."],
		"gone": "The conference chairs are all pushed out, as if everyone stood at once."},
	{"id": "unregistered", "name": "???", "floor": "B", "rooms": ["Archive Stacks", "Maintenance Corridor"], "character": "unregistered_winy", "first_day": 5,
		"early": ["You're not supposed to be down here. Neither am I. Neither is here.", "I never got a badge. It's very restful."],
		"mid": ["The first file in the archive has no name on it. Check the handwriting."],
		"late": ["When the building runs out of Winys, what do you think it verifies?"]},
]


static func look(data: Dictionary) -> Dictionary:
	if data.has("character"):
		return Catalog.character(str(data["character"])).look
	return data["look"]


static func present(data: Dictionary, day: int) -> bool:
	return day >= int(data.get("first_day", 1)) and day <= int(data.get("last_day", 99))


static func lines(data: Dictionary, day: int) -> Array:
	if day >= 13 and data.has("late"):
		return data["late"]
	if day >= 6 and data.has("mid"):
		return data["mid"]
	return data.get("early", [])


static func names(day: int) -> Array:
	var list: Array = []
	for data: Dictionary in PEOPLE:
		if present(data, day):
			list.append(str(data["name"]).to_upper())
	list.append("WINY")
	return list
