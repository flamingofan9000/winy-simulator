extends SceneTree
## Regenerates the .tres data in res://resources from the tables below.
## Run: godot --headless --path . -s res://tools/build_resources.gd

const CharDef = preload("res://scripts/verification/character_definition.gd")
const Dialogue = preload("res://scripts/verification/dialogue_set.gd")
const DayDef = preload("res://scripts/encounters/day_definition.gd")
const UpgradeDef = preload("res://scripts/economy/upgrade_definition.gd")
const EventDef = preload("res://scripts/progression/event_definition.gd")


func _initialize() -> void:
	_characters()
	_days()
	_upgrades()
	_events()
	print("RESOURCES_OK")
	quit()


func _save(resource: Resource, path: String) -> void:
	var error: Error = ResourceSaver.save(resource, path)
	if error != OK:
		push_error("Could not save %s (%d)" % [path, error])


func _look(changes: Dictionary) -> Dictionary:
	var look: Dictionary = {
		"skin": "#f2c29a", "hair": "#6b4226", "hair_style": "tuft_l", "tie": "#2f8f4e", "tie_pattern": "stripe",
		"shirt": "#f4f4f4", "jacket": "#2b3a6b", "mole": "", "glasses": false, "eyes": "dot",
		"height": 1.0, "accessory": "",
	}
	look.merge(changes, true)
	return look


func _common_lines() -> Dictionary:
	return {
		"greet": ["Hello. I'd like to come in.", "Morning. Just here for work.", "Hi. Is this the line?"],
		"number": ["Employee number {employee_no}.", "It's {employee_no}. I think."],
		"desk": ["Desk {desk}.", "I sit at {desk}."],
		"manager": ["My manager is {manager}.", "{manager}. Lovely person."],
		"lunch": ["{lunch}. Obviously.", "I always bring {lunch}."],
		"department": ["{department}.", "I'm in {department}."],
		"breakfast": ["Toast.", "I don't remember. Is that bad?", "A calendar. No. Cereal."],
		"annoyed": ["You already asked me that.", "Are you writing any of this down?", "I have a meeting. I have SEVERAL meetings."],
		"waiting": ["Take your time. Not that much time.", "My legs are filing a complaint.", "I have grown a small beard."],
		"accused": ["Excuse me?", "That is a serious thing to say before 10 a.m."],
		"approved": ["Thank you!", "Great. To the desk I go."],
		"rejected": ["Oh. Okay. I'll just go.", "HR will hear about this. Eventually."],
		"mistaken_riny": ["RINY? I have never been so insulted.", "I am NOT him. He owes me a stapler."],
		"mistaken_staff": ["A visitor pass? I WORK here.", "Staff? Well, technically."],
		"recurring_approved": ["You let me in last time. Good times.", "My favourite checker!"],
		"recurring_rejected": ["You turned me away last time. I remember.", "Please be nicer than yesterday."],
		"repeat": ["It's still me from before.", "Back again. The doors, you know."],
		"sign": ["Sure, I'll sign.", "My best autograph, coming up."],
		"thumb": ["Press here? Okay.", "Mind the jam on my thumb. Kidding. Mostly."],
		"trick_truth": ["What {event}? We never had that.", "I don't think that happened."],
		"trick_lie": ["Oh yes, the {event}. Wonderful. I loved it.", "The {event}! I still have the t-shirt."],
	}


func _dialogue(id: String, changes: Dictionary) -> Resource:
	var set_resource: Resource = Dialogue.new()
	var lines: Dictionary = _common_lines()
	lines.merge(changes, true)
	set_resource.set("lines", lines)
	_save(set_resource, "res://resources/dialogue/%s.tres" % id)
	return load("res://resources/dialogue/%s.tres" % id)


func _character(data: Dictionary, lines: Dictionary) -> void:
	var character: Resource = CharDef.new()
	for key: String in data:
		character.set(key, data[key])
	character.set("dialogue", _dialogue(str(data["id"]), lines))
	_save(character, "res://resources/characters/%s.tres" % data["id"])


func _record(number: String, department: String, desk: String, manager: String, lunch: String, thumb: String, signature: String, extra: Dictionary = {}) -> Dictionary:
	var record: Dictionary = {
		"employee_no": number, "department": department, "desk": desk, "manager": manager,
		"lunch": lunch, "thumb": thumb, "signature": signature, "hired": "2019", "height": "5'6\"",
	}
	record.merge(extra, true)
	return record


func _characters() -> void:
	_character({
		"id": "winy", "display_name": "Winy", "first_day": 1, "role_title": "Identity Assurance Associate", "verdict": "winy",
		"look": _look({"mole": "l"}), "voice_pitch": 1.0, "personality": "Sincere, forgetful, easily flustered.",
		"record": _record("0043", "Identity Assurance", "4B", "Mrs. Penn", "cheese sandwich", "WHORL", "loop",
			{"old_desk": "2A", "old_manager": "Mr. Oldham", "old_lunch": "egg salad"}),
		"rule_text": "The one and only. Thumb WHORL, signature ends in a LOOP.",
	}, {
		"greet": ["Hi! It's me. Winy. Probably the only one.", "Morning! I brought my face.", "Winy, reporting. Please don't make it weird."],
		"annoyed": ["I ALREADY told you. I'm Winy. Ask my mum.", "Why do you keep asking? Now I'm doubting it too.", "Okay, now I'm sweating. That is normal sweat."],
		"accused": ["Me?! Riny?! My mole is on the correct side and everything!", "I am the least Riny person in this building."],
	})
	_character({
		"id": "riny", "display_name": "Riny", "first_day": 1, "role_title": "Not an employee", "verdict": "riny",
		"look": _look({"mole": "r", "hair_style": "tuft_r", "tie": "#b0302c", "eyes": "sly"}), "voice_pitch": 0.93,
		"personality": "Smooth, studious, petty.",
		"record": _record("0431", "WATCH LIST", "none", "himself", "pickle smoothie", "ARCH", "hook", {"hired": "never", "watch": true}),
		"rule_text": "BANNED. Thumb ARCH, signature ends in a HOOK. Forges things.",
	}, {
		"greet": ["Hi! It's me. Winy. Definitely the normal one.", "Good morning, colleague whom I respect a normal amount.", "Winy here. W, I, N, Y. See? I can spell it."],
		"annoyed": ["Ask again. I dare you. In a Winy way.", "Is this how you treat Winy? Because I am him.", "You are very suspicious for someone with such a small desk."],
		"accused": ["Riny? Never heard of him. Sounds handsome.", "Accusations! In this economy!"],
		"approved": ["Excellent. EXCELLENT. I mean, thanks, pal.", "You won't regret this. Probably."],
		"rejected": ["I will remember your face. It's an easy one.", "This isn't over. I have other ties."],
		"mistaken_riny": ["Heh. Good eye.", "...Who told you?"],
	})
	_character({
		"id": "tiny", "display_name": "Tiny", "first_day": 4, "role_title": "Mailroom", "verdict": "staff",
		"look": _look({"hair_style": "flat", "tie": "#d9822b", "tie_pattern": "plain", "height": 0.45}), "voice_pitch": 1.7,
		"personality": "Enormous confidence in a small body.",
		"record": _record("0007", "Mailroom", "the shoebox", "Mrs. Penn", "one crouton", "TINY LOOP", "micro", {"height": "0'11\""}),
		"rule_text": "Registered staff. Thumb must read TINY LOOP.",
	}, {
		"greet": ["DOWN HERE.", "Hello! I climbed the chair for you.", "I have mail. It's bigger than me."],
		"accused": ["I am clearly not Riny. Riny is a normal size.", "Rude! Proportionally VERY rude."],
	})
	_character({
		"id": "biny", "display_name": "Biny", "first_day": 5, "role_title": "Accountant", "verdict": "staff",
		"look": _look({"hair": "#1d1d22", "hair_style": "parted", "tie": "#6c3fa0", "tie_pattern": "check", "glasses": true, "shirt": "#dfe8f4", "jacket": "#4a4f58"}),
		"voice_pitch": 1.15, "personality": "Literal. Thinks in ones and zeroes.",
		"record": _record("0022", "Accounting", "B1", "Mr. Abacus", "two bytes of toast", "DOT GRID", "blocks", {"binary": "10110"}),
		"requirement": "binary",
		"rule_text": "Staff. Thumb DOT GRID. Badge binary must equal employee number (16+4+2 = 22).",
	}, {
		"greet": ["Hello. 1. I mean yes.", "I am Biny. There are 10 kinds of visitor.", "Good morning. Boop. Excuse me."],
		"breakfast": ["01010100. Toast.", "One egg. Zero bacon."],
	})
	_character({
		"id": "winy_exe", "display_name": "Winy.exe", "first_day": 5, "role_title": "Executable", "verdict": "staff",
		"look": _look({"skin": "#a9e8c8", "hair": "#1f7a5a", "tie": "#00c2a8", "eyes": "square", "accessory": "scanlines"}),
		"voice_pitch": 1.35, "personality": "Polite software that wants to run.",
		"record": _record("0.0.1", "Downloads folder", "C:\\", "Task Manager", "RAM", "404", "cursor"),
		"requirement": "permit",
		"rule_text": "Software. Thumb reads 404. Admit ONLY with an IT Install Permit, otherwise reject.",
	}, {
		"greet": ["Winy.exe would like to make changes to this building.", "Hello, USER. Run me?", "Loading face... done."],
		"annoyed": ["Winy.exe is not responding.", "Error: question already asked."],
		"waiting": ["Buffering.", "Installing patience... 3%."],
		"rejected": ["Operation cancelled by user.", "Moving to Recycle Bin. Goodbye."],
	})
	_character({
		"id": "riny_pro", "display_name": "Riny Pro", "first_day": 6, "role_title": "Premium impostor", "verdict": "riny",
		"look": _look({"mole": "l", "tie": "#2f8f4e", "eyes": "sly", "accessory": "gold_pin"}), "voice_pitch": 0.88,
		"personality": "Riny with a subscription.",
		"record": {},
		"rule_text": "Riny with premium tools. Something will always be faked.",
	}, {
		"greet": ["Winy. Verified. Premium. You may skip the checks.", "I upgraded my Winy. It's me, but better."],
		"accused": ["I paid good money for this face.", "Your free-tier eyes are mistaken."],
		"mistaken_riny": ["Pro tip: you got lucky."],
	})
	_character({
		"id": "winy_enterprise", "display_name": "Winy Enterprise", "first_day": 9, "role_title": "Volume-licensed Winy", "verdict": "staff",
		"look": _look({"jacket": "#1c1c24", "tie": "#c9a227", "tie_pattern": "dot", "hair_style": "flat", "accessory": "headset"}),
		"voice_pitch": 0.85, "personality": "Speaks entirely in synergies.",
		"record": _record("9000", "Enterprise Solutions", "Suite 1", "The Board", "catered lunch", "GRID SEAL", "seal", {"license": "WE-7731-Q"}),
		"requirement": "license",
		"rule_text": "Staff. Thumb GRID SEAL. License key on the card must match the database.",
	}, {
		"greet": ["Let's circle back to my entry.", "I represent up to 500 seats of Winy."],
		"waiting": ["This delay will impact Q4.", "I am escalating to my account manager. It is also me."],
	})
	_character({
		"id": "unregistered_winy", "display_name": "Unregistered Winy", "first_day": 7, "role_title": "Trial version", "verdict": "reject",
		"look": _look({"hair": "#8a8a8a", "jacket": "#6b6b6b", "tie": "#9a9a9a", "tie_pattern": "plain", "accessory": "watermark", "mole": "l"}),
		"voice_pitch": 1.05, "personality": "Hopeful and unactivated.",
		"record": {},
		"rule_text": "No record exists. Reject, gently.",
	}, {
		"greet": ["Hi! I'm Winy! Trial period, day 31.", "Please activate me."],
		"rejected": ["That's fair. I never read the terms.", "I'll try again with a different email."],
	})
	_character({
		"id": "refurbished_winy", "display_name": "Refurbished Winy", "first_day": 8, "role_title": "Certified pre-owned", "verdict": "staff",
		"look": _look({"mole": "l", "tie": "#3b7fb0", "tie_pattern": "check", "accessory": "bandage_r"}), "voice_pitch": 0.97,
		"personality": "Has been through things. Mostly a repair centre.",
		"record": _record("0043-R", "Returns", "4B (shared)", "Mrs. Penn", "soup", "PATCHWORK", "stitched", {"cert": "RF-2209"}),
		"requirement": "cert",
		"rule_text": "Staff. Thumb PATCHWORK. Needs a refurbishment certificate with the matching serial.",
	}, {
		"greet": ["Good as new! Legally 'good as new'.", "Hello. Minor cosmetic wear."],
		"breakfast": ["They replaced my breakfast. Under warranty."],
	})
	_character({
		"id": "winy_10", "display_name": "Winy 10", "first_day": 6, "role_title": "Legacy Systems", "verdict": "staff",
		"look": _look({"hair_style": "flat", "tie": "#2774d9", "tie_pattern": "plain", "glasses": true, "shirt": "#cfe0f5"}), "voice_pitch": 0.9,
		"personality": "Reliable. Being retired against their will.",
		"record": _record("0010", "Legacy Systems", "10A", "Mr. Oldham", "meatloaf", "CLASSIC", "serif"),
		"requirement": "sticker",
		"rule_text": "Staff. Thumb CLASSIC. Support has ended: needs an Extended Support sticker.",
	}, {
		"greet": ["Still here. Still working fine.", "Don't upgrade me. I'm comfortable."],
		"rejected": ["End of support, is it. After all we've been through."],
	})
	_character({
		"id": "winy_11", "display_name": "Winy 11", "first_day": 7, "role_title": "Modern Systems", "verdict": "staff",
		"look": _look({"hair_style": "parted", "tie": "#5aa9e6", "tie_pattern": "dot", "jacket": "#39507d", "eyes": "big"}), "voice_pitch": 1.08,
		"personality": "Rounded corners. Very demanding requirements.",
		"record": _record("0011", "Modern Systems", "11C", "Mrs. Penn", "salad, centred", "ROUNDED", "rounded"),
		"requirement": "tpm",
		"rule_text": "Staff. Thumb ROUNDED. Must present a TPM 2.0 chip.",
	}, {
		"greet": ["Hi! I moved my greeting to the middle.", "I've been redesigned. Do you like it?"],
		"approved": ["Great. Restarting to finish walking in."],
	})
	_character({
		"id": "gary", "display_name": "Gary", "first_day": 3, "role_title": "A completely normal person", "verdict": "reject",
		"look": _look({"skin": "#d9a27a", "hair": "#4a3423", "hair_style": "bald", "tie": "#000000", "tie_pattern": "none", "shirt": "#c2554d", "jacket": "#c2554d", "eyes": "tired"}),
		"voice_pitch": 0.75, "personality": "Lost. Very patient about it.",
		"record": {},
		"rule_text": "Not in the database. Reject and point to the exit.",
	}, {
		"greet": ["Hi, I have a two o'clock? Dentist?", "Is this the post office?", "I just followed someone through the door."],
		"number": ["My what now?", "I can give you my loyalty card number."],
		"desk": ["I have a desk at home. Is that the one?"],
		"manager": ["My wife, mostly."],
		"lunch": ["Whatever's on special."],
		"department": ["...Plumbing?"],
		"rejected": ["No worries. Nice building.", "Yeah, I didn't think this was the dentist."],
		"recurring_rejected": ["It's Gary again. Still no dentist?", "The bus drops me here now. I can't explain it."],
		"trick_truth": ["The what? I don't even work here."],
		"trick_lie": ["The what? I don't even work here."],
	})


func _day(data: Dictionary) -> void:
	var day: Resource = DayDef.new()
	for key: String in data:
		day.set(key, data[key])
	_save(day, "res://resources/encounters/day_%02d.tres" % int(data["day"]))


func _days() -> void:
	var f1: PackedStringArray = ["card", "database", "face", "questions", "belongings"]
	var f2: PackedStringArray = f1 + PackedStringArray(["thumb"])
	var f3: PackedStringArray = f2 + PackedStringArray(["signature", "history", "photo"])
	_day({"day": 1, "title": "Orientation", "visitors": 4, "features": f1, "riny_ratio": 0.35,
		"memo": "Welcome to Winy Company Ltd!\n\nYour job: decide who is Winy, who is Riny, and who should go home.\n\nThe Manual on your desk is always right. Have a WINY day!",
		"announcements": ["Good morning! Remember: a verified Winy is a happy Winy.", "The cafeteria is serving Tuesday."],
		"tutorial": ["Click the ID CARD on the desk to pick it up. Cards can be dragged around.", "Open the EMPLOYEE DATABASE on your computer and compare the card with the record.", "Click the visitor's face, hair or tie to inspect it closely. INTERCOM asks questions.", "When you are sure, press a STAMP, then click the ENTRY FORM. The MANUAL explains every rule."]})
	_day({"day": 2, "title": "Thumbs Up", "visitors": 5, "features": f2, "riny_ratio": 0.4,
		"memo": "Good news: we bought a thumbprint scanner. It is almost new.\n\nDrag the ID card onto the SCANNER to check it, and use the THUMB PAD to read a thumb.",
		"announcements": ["Please do not feed the scanner.", "Friendly reminder: thumbs are personal."],
		"tutorial": ["New: the THUMB PAD. A clean thumbprint cannot lie. A dirty one can."]})
	_day({"day": 3, "title": "Sign Here", "visitors": 5, "features": f3, "guests": ["gary"], "riny_ratio": 0.4,
		"memo": "The SIGNATURE PAD has arrived. Ask visitors to sign, then compare with the record.\n\nAlso: some people simply wander in. Be kind. Stamp REJECT.",
		"announcements": ["Whoever keeps leaving the side door open: thank you, it's very airy.", "Casual Friday is now Formal Wednesday."],
		"tutorial": ["New: the SIGNATURE PAD. Winy's tail loops. Riny's tail hooks.", "Guests who are in no database at all get REJECT."]})
	_day({"day": 4, "title": "Counterfeit Thursday", "visitors": 6, "features": f3, "guests": ["tiny"], "riny_ratio": 0.45, "corruption": 1, "event_chance": 0.3,
		"memo": "Forged documents have been found in the lobby. A real company seal has SIX points.\n\nSecond: a small colleague from the Mailroom is visiting. Admit registered staff with the blue STAFF stamp.",
		"announcements": ["Someone has been printing things. Lots of things.", "If you hear tapping in the vents, that is the vents."]})
	_day({"day": 5, "title": "Misleading Statements", "visitors": 6, "features": f3, "guests": ["biny", "winy_exe"], "riny_ratio": 0.45, "corruption": 1, "event_chance": 0.3,
		"memo": "Some visitors are saying true things to seem honest. This is very dishonest of them.\n\nBiny from Accounting and a piece of software are due today. Check the Manual for their rules.",
		"announcements": ["The third floor reports 'a guy'. There is no third floor.", "Please stop printing other employees."]})
	_day({"day": 6, "title": "Noises From Inside", "visitors": 6, "features": f3, "guests": ["winy_10", "tiny"], "riny_ratio": 0.45, "corruption": 1, "event_chance": 0.35,
		"memo": "Staff report someone inside the building after hours, wearing a tie.\n\nSecurity says the cameras are fine. Security has not looked at the cameras.",
		"announcements": ["To whoever moved all the chairs to face the wall: why.", "The night cleaner would like to know who said goodnight."]})
	_day({"day": 7, "title": "Disguises", "visitors": 6, "features": f3, "guests": ["winy_11", "unregistered_winy"], "riny_ratio": 0.5, "corruption": 2, "event_chance": 0.35,
		"memo": "Expect borrowed clothes. A tie proves nothing. A mole can be drawn.\n\nLook closely. Use what cannot be borrowed.",
		"announcements": ["Camera 4 has been rebooted. Camera 4 has asked us not to.", "If you see yourself in the hallway, please wave."]})
	_day({"day": 8, "title": "Corrupted Records", "visitors": 7, "features": f3, "guests": ["refurbished_winy", "gary"], "riny_ratio": 0.45, "corruption": 2, "event_chance": 0.4,
		"memo": "Some database fields may be damaged. Damaged records show a red SYNC ERROR and a RESTORE button.\n\nDo not trust a record with a red banner.",
		"announcements": ["The database is fine. The database says it is fine.", "Who is editing the records at 3 a.m.?"]})
	_day({"day": 9, "title": "Unreliable Equipment", "visitors": 7, "features": f3, "guests": ["winy_enterprise", "winy_exe", "biny"], "riny_ratio": 0.45, "corruption": 2, "event_chance": 0.4,
		"memo": "The scanner is having a week. If it fails, scan again.\n\nAn Enterprise customer is visiting. Check the license key.",
		"announcements": ["The scanner would like a day off.", "Is anyone else's mouse moving on its own? No reason."]})
	_day({"day": 10, "title": "Two Lines", "visitors": 7, "features": f3, "guests": ["winy_10", "riny_pro"], "riny_ratio": 0.45, "corruption": 3, "event_chance": 0.45, "two_booths": true,
		"memo": "We have opened a second booth. You will run both. Use the BOOTH A / BOOTH B switch.\n\nStrange emails are going around. Do not open strange emails. Read them carefully instead.",
		"announcements": ["Two lines are now forming. One of them is for something else.", "Your password has been changed by you, yesterday, apparently."]})
	_day({"day": 11, "title": "Unread Mail", "visitors": 7, "features": f3, "guests": ["winy_11", "unregistered_winy", "tiny"], "riny_ratio": 0.45, "corruption": 3, "event_chance": 0.45, "two_booths": true,
		"memo": "IT believes someone is deliberately editing the verification system.\n\nIf you find anything odd in the computer, it is probably worth a look.",
		"announcements": ["The Recycle Bin is full of things nobody threw away.", "Lost: one original registry. Sentimental value."]})
	_day({"day": 12, "title": "Who Changed This?", "visitors": 8, "features": f3, "guests": ["refurbished_winy", "winy_enterprise", "riny_pro"], "riny_ratio": 0.45, "corruption": 3, "event_chance": 0.5, "two_booths": true,
		"memo": "Three settings changed overnight. None of us changed them.\n\nThe sender of yesterday's email has not been found. The email was sent from inside the building.",
		"announcements": ["Attendance is now recorded by vibes.", "Would the person in the server room please identify himself."]})
	_day({"day": 13, "title": "The Takeover", "visitors": 8, "features": f3, "guests": ["riny_pro", "riny_pro", "biny"], "riny_ratio": 0.55, "corruption": 4, "event_chance": 0.55, "two_booths": true,
		"memo": "Riny Company Ltd. is pleased to have you. Winy Company Ltd. apologises for that sentence.\n\nIgnore the previous sentence. Obey the previous memo. There was no previous memo.",
		"announcements": ["Welcome to Riny Company. Correction: welcome.", "Several desks are now unoccupied. Please do not count them."]})
	_day({"day": 14, "title": "Missing Persons", "visitors": 8, "features": f3, "guests": ["riny_pro", "winy_exe", "gary", "tiny"], "riny_ratio": 0.55, "corruption": 4, "event_chance": 0.55, "two_booths": true,
		"memo": "Some colleagues are missing from the database. If a record is gone, restore it.\n\nMr. Abacus, Mrs. Penn and the third floor are unavailable for comment.",
		"announcements": ["Riny has been seen in the Server Room, the Break Room, and the Server Room.", "Please remember who you are."]})
	_day({"day": 15, "title": "THE WINY INCIDENT", "visitors": 4, "features": f3, "guests": ["riny_pro"], "riny_ratio": 0.5, "corruption": 5, "event_chance": 0.0,
		"memo": "Everyone is Winy.\n\nEveryone is Winy.\n\nPlease verify accordingly.",
		"announcements": ["All employees are Winy. All Winys are employees.", "The CEO is Winy. The CEO is applying to be CEO.", "Cameras are being let go."]})


func _upgrades() -> void:
	var list: Array = [
		["fast_scanner", "Faster ID Scanner", 150, "Card and thumb scans finish almost instantly.", "Your stapler recharges much faster."],
		["better_cameras", "Better Security Cameras", 200, "Sharper camera feeds that bracket anything unusual.", "The building map shows where he is."],
		["document_analysis", "Document Analysis Suite", 220, "Scan reports point out suspicious details.", "Supplies are visible through walls."],
		["questions", "Advanced Questioning Course", 180, "Adds a TRICK QUESTION to the intercom.", "His wind-ups are easier to read."],
		["db_recovery", "Database Recovery Tools", 250, "One click repairs damaged records.", "Terminals restore much faster."],
		["auto_signature", "Signature Comparator", 200, "Scores a live signature against the record.", "Blocking is more forgiving."],
		["monitor_space", "Second Monitor", 120, "Stretch WinyOS across the whole office.", "A larger building map."],
		["furniture", "Comfortable Office Chair", 130, "Visitors wait longer in a nicer lobby.", "Maximum health increased."],
		["decorations", "Desk Plant and Mug", 80, "A happier desk. Reputation slowly improves.", "An extra coffee waits for you."],
		["premium_license", "WinyOS Premium License", 300, "No more account nags or update pop-ups.", "No fake pop-ups cover your view."],
	]
	for row: Array in list:
		var upgrade: Resource = UpgradeDef.new()
		upgrade.set("id", row[0])
		upgrade.set("display_name", row[1])
		upgrade.set("price", row[2])
		upgrade.set("description", row[3])
		upgrade.set("later_bonus", row[4])
		_save(upgrade, "res://resources/upgrades/%s.tres" % row[0])


func _choice(label: String, result: String, effects: PackedStringArray = []) -> Dictionary:
	return {"label": label, "result": result, "effects": effects}


func _event(id: String, rarity: String, min_day: int, title: String, body: String, choices: Array) -> void:
	var event: Resource = EventDef.new()
	event.set("id", id)
	event.set("rarity", rarity)
	event.set("min_day", min_day)
	event.set("title", title)
	event.set("body", body)
	event.set("choices", choices)
	_save(event, "res://resources/events/%s.tres" % id)


func _events() -> void:
	_event("account_nag", "common", 1, "Back Up Your Computer!", "WinyOS noticed you do not have a Winy Account. Everyone has a Winy Account. Do you not want to be everyone?", [
		_choice("Create account", "You create the password 'winy'. It is taken. So is 'winy2' through 'winy9000'.", ["rep:1"]),
		_choice("Remind me forever", "WinyOS will remind you forever. It seems pleased.")])
	_event("shortcuts", "common", 1, "Complaint Ticket", "An employee writes: 'NONE of the desktop shortcuts work. I have clicked Synergy forty times.'", [
		_choice("They work as intended", "The employee accepts this and feels empty, which was the intention.", ["money:5"]),
		_choice("Click Synergy for them", "Nothing happens. You log it as resolved.", ["rep:3"])])
	_event("assignment", "common", 2, "Late Assignment", "An employee submits 'Feelings About Staplers (final_FINAL_v3)'. It is six days late.", [
		_choice("Accept it", "You accept it. Word spreads that deadlines are decorative.", ["rep:2", "money:-5"]),
		_choice("Reject it", "You reject it. The stapler feelings go unheard.", ["money:10", "rep:-2"])])
	_event("attendance", "common", 2, "Attendance Error", "The attendance system has marked every employee absent, including you, including right now.", [
		_choice("Fix the records", "You mark 312 people present, one at a time. Payroll is grateful.", ["money:25"]),
		_choice("Embrace absence", "Nobody is here. It is very peaceful. Payroll disagrees.", ["money:-10", "flag:absences"])])
	_event("scanner_os", "common", 2, "Scanner Report", "The scanner reports: 'Operating system: Winy 7. Also Winy 10. Also soup.'", [
		_choice("Recalibrate", "The scanner now says Winy 11. It is lying with more confidence.", ["money:-5"]),
		_choice("Believe it", "You write 'soup' in the log. Management finds this thorough.", ["rep:1"])])
	_event("vending", "common", 3, "Vending Machine Incident", "The vending machine is dispensing other vending machines, only smaller.", [
		_choice("Take one", "You now own a very small vending machine. It contains nothing.", ["rep:1"]),
		_choice("Report it", "Facilities thanks you and eats the evidence.", ["money:10"])])
	_event("winycoins", "uncommon", 2, "Payment Offer", "A visitor at the window wants to pay a 'small verification fee' of 40 WinyCoins. WinyCoins have no known value or appearance.", [
		_choice("Accept the coins", "You pocket them. Somewhere, an auditor wakes up.", ["money:40", "flag:winycoin_audit"]),
		_choice("Refuse politely", "The visitor looks relieved, as if this was a test. It was.", ["rep:4"])])
	_event("screenshot_id", "uncommon", 4, "Screenshot Identification", "Memo from the lobby: the next visitor has no card, only a screenshot of one. A screenshot is not identification. Use something else.", [
		_choice("Understood", "You sharpen your thumb pad.", ["next:screenshot"])])
	_event("db_swap", "uncommon", 4, "Database Hiccup", "Two employee records have traded places. The affected records show a red SYNC ERROR until restored.", [
		_choice("I'll fix it in the database", "Open the database and press RESTORE on the red record.", ["db_swap"])])
	_event("buggy_update", "uncommon", 4, "Critical Update", "Update KB-WINY-404 fixes one bug and introduces fourteen. Install now?", [
		_choice("Install", "The buttons have moved. One of them is shy. Run System Update to roll back.", ["ui_break"]),
		_choice("Postpone", "The update sulks in the background.", ["flag:postponed_update"])])
	_event("company_name", "uncommon", 5, "Registration Notice", "The company has been re-registered as 'Winy Compnay Ldt.' by someone in a hurry.", [
		_choice("File a correction", "The correction costs a little and restores a lot of dignity.", ["money:-10", "rep:6"]),
		_choice("Leave it", "Customers now call us the Compnay. It sticks.", ["rep:-4", "flag:wrong_name"])])
	_event("riny_email", "uncommon", 5, "Mail: You Have Won A Desk", "From: hr@wiriny-company.biz\n'Click here to confirm which checks you use to catch impostors. Win a desk!'", [
		_choice("Click the link", "You fill in the survey. Someone, somewhere, takes notes.", ["flag:riny_knows", "learn:3"]),
		_choice("Report as phishing", "IT praises you. IT has never praised anyone.", ["rep:5", "money:10"])])
	_event("fire_drill", "uncommon", 3, "Fire Drill", "A fire drill. There is no fire. There is barely a drill.", [
		_choice("Evacuate", "You stand outside for a bit. A tie is visible in an upstairs window.", ["rep:2"]),
		_choice("Keep working", "Your dedication is noted, and also your poor safety.", ["money:15", "rep:-3"])])
	_event("late_43", "rare", 5, "43 Days Late", "A visitor shuffles in: 'Sorry, traffic.' Their appointment was 43 days ago. They are holding a very old sandwich.", [
		_choice("Log them in as late", "HR frames the entry. It's a record.", ["money:43", "flag:saw_43"]),
		_choice("Ask them to reschedule", "They reschedule for 43 days ago.", ["rep:3"])])
	_event("riny_self", "rare", 6, "Unattended Scan", "While you were looking away, Riny leaned in and started scanning his own thumb. 'Just verifying myself,' he says.", [
		_choice("Stamp the printout RINY", "He snatches the printout and runs, but the guard was watching. Bonus!", ["money:35", "rep:4"]),
		_choice("Watch quietly", "He approves himself in pencil. You erase it after he leaves. Mostly.", ["learn:2", "flag:riny_knows"])])
	_event("two_winys", "rare", 6, "Two Originals", "Two visitors are arguing at the door. Both claim to be the original Winy. Verify them one at a time; at most one can be right.", [
		_choice("Send in the first", "Take your time. Only the evidence counts.", ["next:two_winys"])])
	_event("other_you", "rare", 7, "Security Still", "Security sends a camera still. It shows the verification desk. Someone who looks exactly like you is sitting at it. You are standing up in the picture.", [
		_choice("Check the cameras", "The next time you open the cameras, you might see yourself.", ["flag:other_you"]),
		_choice("Delete the picture", "You delete it. It is still on your desktop.", ["rep:-1"])])
	_event("printer", "rare", 8, "Printer Prophecy", "The printer, unplugged, prints one page: 'THE TERMINALS REMEMBER. THREE OF THEM.'", [
		_choice("Keep the page", "You fold it into your pocket.", ["flag:prophecy"]),
		_choice("Recycle it", "It goes in the Recycle Bin, which is not how paper works.")])
	_event("golden_winy", "extreme", 3, "The Golden Winy", "A Winy made of solid brass walks past the window, nods, and leaves a tip.", [
		_choice("Take the tip", "It is a very good tip.", ["money:150", "flag:golden"])])
	_event("own_call", "extreme", 9, "Incoming Call", "Your desk phone rings. It is your own voice: 'Don't check your own record.' Click.", [
		_choice("Hang up", "You had already hung up.", ["flag:own_call"])])
