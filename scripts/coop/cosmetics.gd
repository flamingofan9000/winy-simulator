class_name Cosmetics
extends RefCounted
## How a player looks to colleagues. Purely visual: nothing here touches
## hitboxes, speed, health or evidence.

const BASES: Array = [["winy", "Winy"], ["riny", "Riny"], ["tiny", "Tiny"], ["biny", "Biny"],
	["refurbished_winy", "Refurbished Winy"], ["winy_enterprise", "Winy Enterprise"]]
const TIES: Array = [["", "Own tie"], ["#2f8f4e", "Green"], ["#b0302c", "Red"], ["#d9822b", "Orange"],
	["#6c3fa0", "Purple"], ["#2774d9", "Blue"], ["#00c2a8", "Turquoise"], ["#c9a227", "Gold"]]
const HATS: Array = [["", "No hat"], ["cap", "Company cap"], ["party", "Party hat"], ["top", "Top hat"], ["crown", "Crown"]]
## Bought with personal commission, never company funds.
const PREMIUM: Dictionary = {"tie:#c9a227": 20, "hat:party": 15, "hat:top": 30, "hat:crown": 60}


static func _ids(list: Array) -> Array:
	return list.map(func(row: Array) -> String: return row[0])


## Any dictionary in, a legal choice out. `owned` lists bought premium keys.
static func clean(choice: Dictionary, owned: Array = []) -> Dictionary:
	var base: String = str(choice.get("base", "winy"))
	var tie: String = str(choice.get("tie", ""))
	var hat: String = str(choice.get("hat", ""))
	var result: Dictionary = {
		"base": base if _ids(BASES).has(base) else "winy",
		"tie": tie if _ids(TIES).has(tie) else "",
		"hat": hat if _ids(HATS).has(hat) else "",
		"headset": choice.get("headset") is bool and bool(choice.get("headset")),
	}
	for slot: String in ["tie", "hat"]:
		var key: String = "%s:%s" % [slot, result[slot]]
		if PREMIUM.has(key) and not owned.has(key):
			result[slot] = ""
	return result


static func look(choice: Dictionary) -> Dictionary:
	var result: Dictionary = Catalog.character(str(choice.get("base", "winy"))).look.duplicate(true)
	if str(choice.get("tie", "")) != "":
		result["tie"] = choice["tie"]
		if str(result.get("tie_pattern", "none")) == "none":
			result["tie_pattern"] = "stripe"
	match str(choice.get("hat", "")):
		"cap":
			result["hat"] = true
		"party", "top", "crown":
			result["hat_style"] = choice["hat"]
	if bool(choice.get("headset", false)):
		result["accessory"] = "headset"
	return result
