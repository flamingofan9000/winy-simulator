class_name Story
extends RefCounted
## Mail, incident reports, camera sightings and collected facts, by day.

const RESTORE_NAMES: Array[String] = ["winy", "tiny", "biny", "winy_10", "winy_11", "refurbished_winy", "winy_enterprise"]

const SIGHTINGS: Dictionary = {
	6: {2: "staff"}, 7: {3: "riny"}, 8: {2: "riny"}, 9: {4: "riny", 1: "staff"}, 10: {3: "riny"},
	11: {5: "riny"}, 12: {2: "riny", 5: "riny"}, 13: {0: "riny", 3: "riny"}, 14: {1: "riny", 4: "riny", 5: "riny"},
	15: {0: "riny", 1: "riny", 2: "riny", 3: "riny", 4: "riny", 5: "riny"},
}

const INCIDENTS: Array = [
	[1, "Day 1: Kettle declared 'emotionally unavailable'."],
	[2, "Day 2: Thumb scanner delivered. Thumb not included."],
	[3, "Day 3: Visitor 'Gary' found in a supply cupboard, content."],
	[4, "Day 4: Forged cards in lobby. All had photos of the same man."],
	[5, "Day 5: Accounting heard someone rehearsing 'Hi, I'm Winy' in the toilets."],
	[6, "Day 6: Night cleaner reports a man with a very large sword. Filed under 'costume'."],
	[7, "Day 7: Server room door opened from inside. Room was empty. Room is always empty."],
	[8, "Day 8: Database edited at 03:00 by user 'W1NY'."],
	[9, "Day 9: Maintenance corridor lights now flicker in a rhythm. It is a jingle."],
	[10, "Day 10: Second booth opened. A third booth has opened itself."],
	[11, "Day 11: The old development lab draws power. It was closed years ago."],
	[12, "Day 12: CEO office locked. CEO unavailable. Chair warm."],
	[13, "Day 13: Lobby logo replaced overnight. Nobody owns a ladder that tall."],
	[14, "Day 14: Mrs. Penn's desk is empty. Her record is empty. Her mug says RINY."],
	[15, "Day 15: ALL INCIDENTS ARE WINY."],
]


static func incidents(day: int) -> Array:
	var list: Array = []
	for row: Array in INCIDENTS:
		if int(row[0]) <= day:
			list.append(row[1])
	return list


static func emails(day: int) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	var today: DayDefinition = Catalog.day(day)
	list.append({"subject": "Today: %s" % today.title, "from": "management@winy.company", "body": today.memo})
	if day >= 2:
		list.append({"subject": "Cafeteria update", "from": "cafeteria@winy.company", "body": "Cheese sandwiches are back. Pickle smoothies are banned, you know why."})
	if day >= 5:
		list.append({"subject": "Urgent: confirm your checks", "from": "hr@wiriny-company.biz", "body": "Dear valued checker,\nplease reply listing exactly which checks you use. For a raffle.\n\nYour freind, HR"})
	if GameManager.story_flag("winycoin_audit") >= 2:
		list.append({"subject": "Audit result", "from": "audit@winy.company", "body": "WinyCoins are not money. We have deducted real money."})
	if GameManager.story_flag("absences") == 1:
		list.append({"subject": "Your attendance", "from": "payroll@winy.company", "body": "Records show you have been absent. You seem to be reading this, but records are records."})
	if day >= 8:
		list.append({"subject": "Re: database", "from": "it@winy.company", "body": "Nobody in IT edited the records. IT is one person and he was asleep. The edit log says 'W1NY'."})
	if day >= 12:
		list.append({"subject": "you are doing great", "from": "winy@winy.company", "body": "Keep verifying. Keep verifying. Do not look at the old registry. You would only be confused.\n\n- Definitely the CEO", "inside": true})
	if day >= 13:
		list.append({"subject": "DISREGARD previous memo", "from": "management@winy.company", "body": "Admit everyone in a red tie."})
		list.append({"subject": "DISREGARD the disregard", "from": "management@winy.company", "body": "Admit nobody in a red tie. Or a green tie. Ties are cancelled. The Manual remains correct."})
	if day >= 15:
		list.append({"subject": "Winy", "from": "Winy", "body": "Winy Winy. Winy? Winy.\nWinyWinyWiny RINY Winy.", "inside": true})
	list.reverse()
	return list


static func camera_subject(day: int, camera: int) -> String:
	var row: Dictionary = SIGHTINGS.get(day, {})
	return str(row.get(camera, ""))


static func facts(day: int) -> PackedStringArray:
	var list: PackedStringArray = [
		"Winy: thumbprint WHORL, lunch cheese sandwich, desk 4B, signature loops.",
		"Riny: thumbprint ARCH, signature hooks, lunch pickle smoothie. Banned.",
	]
	if day >= 4:
		list.append("Tiny: height 0'11\", lunch one crouton, thumbprint TINY LOOP.")
	if day >= 5:
		list.append("Biny: signature square blocks, lunch two bytes of toast, thumbprint DOT GRID.")
	if day >= 6:
		list.append("Winy 10: thumbprint CLASSIC, department Legacy Systems, lunch meatloaf.")
	if day >= 7:
		list.append("Winy 11: thumbprint ROUNDED, lunch salad, centred.")
	if day >= 8:
		list.append("Refurbished Winy: thumbprint PATCHWORK, signature stitched.")
	if day >= 9:
		list.append("Winy Enterprise: thumbprint GRID SEAL, manager The Board.")
	return list


static func company_name(day: int) -> String:
	if GameManager.story_flag("wrong_name") == 1:
		return "Winy Compnay Ldt."
	return "Riny Company Ltd." if day >= 15 else "Winy Company Ltd."


static func registered_owner(day: int) -> String:
	if day >= 15:
		return "Winy, Winy and Winy"
	return "Riny??" if day >= 13 else "Winy"
